#!/usr/bin/env bash
# k3s-selftest.sh — offline self-test for the k3s skill tools.
#
# Exercises k3s_guard.py (every subcommand, both YAML backends, exit codes), the k3s-guard
# MCP server (initialize, tools/list, tools/call, error paths, K3S_GUARD_ROOT confinement),
# k3s-preflight.sh (argument handling; non-Linux degradation) and k3s-doctor.sh against a
# stub kubectl. No cluster, network or k3s binary needed; nothing outside a temp dir is touched.
#
# Usage: tools/k3s-selftest.sh            exit 0 = all checks passed, 1 = a check failed
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="$HERE/k3s_guard.py"
MCP="$HERE/k3s_mcp_server.py"
PY="${PYTHON:-python3}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/k3s-selftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n' "$1"; }
expect_rc() { # name expected_rc actual_rc
  if [[ "$2" == "$3" ]]; then ok "$1 (rc=$3)"; else bad "$1 (want rc=$2, got $3)"; fi
}
expect_in() { # name needle haystack
  if [[ "$3" == *"$2"* ]]; then ok "$1"; else bad "$1 (missing: $2)"; fi
}
run() { set +e; out="$("$@" 2>&1)"; rc=$?; set -e; }

# ---------------------------------------------------------------- fixtures
cat > "$TMP/good.yaml" <<'EOF'
# /etc/rancher/k3s/config.yaml (first server)
write-kubeconfig-mode: "0600"
token-file: /etc/rancher/k3s/token
cluster-init: true
tls-san:
  - k3s.example.internal
node-label:
  - "env=prod"
disable:
  - traefik
  - servicelb
cluster-cidr: 10.42.0.0/16
secrets-encryption: true
EOF
cat > "$TMP/dropin.yaml" <<'EOF'
node-taint+:
  - "dedicated=k6:NoSchedule"
EOF
cat > "$TMP/bad.yaml" <<'EOF'
write-kubeconfig-mode: "0644"
token: "SUPERSECRETTOKENVALUE"
cluster-init: true
server: https://10.0.0.1:6443
disable: [traefik, local-path]
flannel-backend: wireguard
tls-sans: [x]
EOF
cat > "$TMP/srv-a.yaml" <<'EOF'
cluster-init: true
cluster-cidr: 10.42.0.0/16
disable:
  - servicelb
agent-token: "AGENTSECRET-A"
secrets-encryption: true
EOF
cat > "$TMP/srv-b.yaml" <<'EOF'
server: https://10.0.0.1:6443
cluster-cidr: 10.200.0.0/16
agent-token: "AGENTSECRET-B"
secrets-encryption: true
EOF
cat > "$TMP/srv-c.yaml" <<'EOF'
server: https://10.0.0.1:6443
cluster-cidr: "10.42.0.0/16"
disable: servicelb
agent-token: "AGENTSECRET-A"
secrets-encryption: true
EOF
cat > "$TMP/reg-good.yaml" <<'EOF'
mirrors:
  docker.io:
    endpoint:
      - "https://registry.example.com:5000"
    rewrite:
      "^rancher/(.*)": "mirrorproject/rancher-images/$1"
configs:
  "registry.example.com:5000":
    tls:
      ca_file: /etc/ssl/certs/registry-ca.pem
EOF
cat > "$TMP/reg-bad.yaml" <<'EOF'
mirrors:
  docker.io:
    endpoint: ["registry.example.com"]
configs:
  "registry.example.com:5000":
    auth:
      username: puller
      password: REGISTRYPASSWORD
    tls:
      insecure_skip_verify: true
EOF
printf 'key: [unclosed\n  - x\n bad' > "$TMP/broken.yaml"
printf 'write-kubeconfig-mode: "0600"\ntoken: LEAKME123: oops\n' > "$TMP/broken-secret1.yaml"
printf 'write-kubeconfig-mode: "0600"\ntoken: "LEAKME123\n' > "$TMP/broken-secret2.yaml"
printf 'a: b: c\n' > "$TMP/nested-plain.yaml"
printf "a: 'unclosed\n" > "$TMP/unclosed.yaml"
cat > "$TMP/reg-creds.yaml" <<'EOF'
mirrors:
  docker.io:
    endpoint:
      - "https://mirroruser:URLPASSWORD@mirror.example.internal:5000/v2"
EOF
printf 'token-file: /etc/rancher/k3s/token\n' > "$TMP/srv-tf.yaml"
printf 'token: TOKENONE\n' > "$TMP/srv-t1.yaml"
printf 'token: TOKENTWO\n' > "$TMP/srv-t2.yaml"

echo "== static checks =="
for f in "$HERE/k3s-preflight.sh" "$HERE/k3s-doctor.sh" "$HERE/k3s-selftest.sh"; do
  if "$BASH" -n "$f"; then ok "bash -n $(basename "$f")"; else bad "bash -n $(basename "$f")"; fi
done
for f in "$GUARD" "$MCP"; do
  if "$PY" -c 'import py_compile, sys; py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)' "$f" "$TMP/$(basename "$f")c" 2>/dev/null; then
    ok "py_compile $(basename "$f")"
  else bad "py_compile $(basename "$f")"; fi
done

for backend in pyyaml builtin; do
  if [[ "$backend" == builtin ]]; then export K3S_GUARD_NO_PYYAML=1; else unset K3S_GUARD_NO_PYYAML; fi
  if [[ "$backend" == pyyaml ]] && ! "$PY" -c 'import yaml' 2>/dev/null; then
    echo "== k3s_guard.py (pyyaml) — skipped, PyYAML not installed =="; continue
  fi
  echo "== k3s_guard.py ($backend YAML) =="
  run "$PY" "$GUARD" lint-config "$TMP/good.yaml" "$TMP/dropin.yaml"; expect_rc "lint-config good + drop-in" 0 "$rc"
  expect_in "lint-config notes key+: append" "appends to \`node-taint\`" "$out"
  run "$PY" "$GUARD" --json lint-config "$TMP/bad.yaml"; expect_rc "lint-config bad" 1 "$rc"
  for needle in "cluster-init" "world-readable" "did you mean \`local-storage\`" "wireguard-native" \
                "literal \`token\`" "unknown-looking key" "\"errors\": 3"; do
    expect_in "lint-config bad reports: $needle" "$needle" "$out"
  done
  if [[ "$out" == *SUPERSECRETTOKENVALUE* ]]; then bad "lint-config leaks token value"; else ok "lint-config never prints token value"; fi
  run "$PY" "$GUARD" lint-config "$TMP/missing.yaml"; expect_rc "lint-config missing file" 2 "$rc"
  run "$PY" "$GUARD" lint-config "$TMP/broken.yaml"; expect_rc "lint-config unparsable file" 2 "$rc"
  for f in broken-secret1 broken-secret2; do
    run "$PY" "$GUARD" lint-config "$TMP/$f.yaml"; expect_rc "lint-config $f unparsable" 2 "$rc"
    expect_in "$f error reports a position" "YAML parse error at line" "$out"
    if [[ "$out" == *LEAKME123* ]]; then bad "$f parse error leaks line text"; else ok "$f parse error hides line text"; fi
  done
  run "$PY" "$GUARD" lint-config "$TMP/nested-plain.yaml"; expect_rc "rejects 'a: b: c'" 2 "$rc"
  run "$PY" "$GUARD" lint-config "$TMP/unclosed.yaml"; expect_rc "rejects unterminated quote" 2 "$rc"
  run "$PY" "$GUARD" lint-registries "$TMP/reg-creds.yaml"
  expect_in "lint-registries flags URL credentials" "endpoint embeds credentials (value not shown)" "$out"
  expect_in "lint-registries prints sanitized URL" "https://mirror.example.internal:5000/v2" "$out"
  if [[ "$out" == *URLPASSWORD* || "$out" == *mirroruser* ]]; then bad "lint-registries leaks URL userinfo"; else ok "lint-registries hides URL userinfo"; fi

  run "$PY" "$GUARD" lint-registries "$TMP/reg-good.yaml"; expect_rc "lint-registries good" 0 "$rc"
  run "$PY" "$GUARD" --json lint-registries "$TMP/reg-bad.yaml"; expect_rc "lint-registries bad" 1 "$rc"
  for needle in "not an http(s) URL" "plaintext registry password" "TLS verification disabled"; do
    expect_in "lint-registries bad reports: $needle" "$needle" "$out"
  done
  if [[ "$out" == *REGISTRYPASSWORD* ]]; then bad "lint-registries leaks password"; else ok "lint-registries never prints password"; fi

  run "$PY" "$GUARD" diff-server-flags "$TMP/srv-a.yaml" "$TMP/srv-c.yaml"; expect_rc "diff-server-flags matching servers" 0 "$rc"
  run "$PY" "$GUARD" --json diff-server-flags "$TMP/srv-a.yaml" "$TMP/srv-b.yaml"; expect_rc "diff-server-flags mismatched servers" 1 "$rc"
  for needle in '"key": "cluster-cidr"' '"key": "disable=servicelb"' '"key": "agent-token"' '<redacted>'; do
    expect_in "diff-server-flags reports: $needle" "$needle" "$out"
  done
  if [[ "$out" == *AGENTSECRET* ]]; then bad "diff-server-flags leaks agent-token"; else ok "diff-server-flags redacts agent-token"; fi
  run "$PY" "$GUARD" diff-server-flags "$TMP/srv-a.yaml"; expect_rc "diff-server-flags one file" 2 "$rc"
  run "$PY" "$GUARD" diff-server-flags "$TMP/srv-t1.yaml" "$TMP/srv-t2.yaml"; expect_rc "diff-server-flags token mismatch" 1 "$rc"
  if [[ "$out" == *TOKENONE* || "$out" == *TOKENTWO* ]]; then bad "diff-server-flags leaks token"; else ok "diff-server-flags redacts token"; fi
  run "$PY" "$GUARD" diff-server-flags "$TMP/srv-t1.yaml" "$TMP/srv-tf.yaml"; expect_rc "diff-server-flags token-file is not an error" 0 "$rc"
  expect_in "diff-server-flags token-file -> INFO" "cannot compare (file reference" "$out"
done
unset K3S_GUARD_NO_PYYAML

echo "== renderers / ports =="
yaml_check() { # name file
  if command -v yq >/dev/null 2>&1; then
    if yq eval-all '.' "$2" >/dev/null 2>&1; then ok "$1 parses (yq)"; else bad "$1 parses (yq)"; fi
  elif "$PY" -c 'import yaml' 2>/dev/null; then
    if "$PY" -c 'import sys, yaml; list(yaml.safe_load_all(open(sys.argv[1])))' "$2"; then ok "$1 parses (PyYAML)"; else bad "$1 parses (PyYAML)"; fi
  else
    ok "$1 YAML parse skipped (no yq / PyYAML)"
  fi
}
run "$PY" "$GUARD" render-k6-helmchart; expect_rc "render-k6-helmchart" 0 "$rc"
printf '%s\n' "$out" > "$TMP/hc.yaml"; yaml_check "HelmChart" "$TMP/hc.yaml"
expect_in "HelmChart kind + chart version" "version: 4.8.0" "$out"
expect_in "HelmChart apiVersion" "apiVersion: helm.cattle.io/v1" "$out"
run "$PY" "$GUARD" render-k6-helmchart --namespace Bad_NS; expect_rc "render-k6-helmchart bad namespace" 2 "$rc"
run "$PY" "$GUARD" render-upgrade-plans --version v1.37.3+k3s1 --concurrency 2; expect_rc "render-upgrade-plans" 0 "$rc"
printf '%s\n' "$out" > "$TMP/plans.yaml"; yaml_check "upgrade Plans" "$TMP/plans.yaml"
expect_in "Plans pin version" "version: v1.37.3+k3s1" "$out"
expect_in "agent plan waits for server-plan" "args: [prepare, server-plan]" "$out"
if "$PY" -c 'import yaml' 2>/dev/null; then
  n="$("$PY" -c 'import sys, yaml; print(len([d for d in yaml.safe_load_all(open(sys.argv[1])) if d]))' "$TMP/plans.yaml")"
  expect_rc "two Plan documents" 2 "$n"
fi
run "$PY" "$GUARD" render-upgrade-plans --version 1.37.3; expect_rc "render-upgrade-plans bad version" 2 "$rc"
run "$PY" "$GUARD" render-upgrade-plans; expect_rc "render-upgrade-plans missing --version" 64 "$rc"
run "$PY" "$GUARD" --json ports --role server --ha etcd --flannel wireguard-native; expect_rc "ports server/etcd/wireguard" 0 "$rc"
for needle in '"6443"' '"2379-2380"' '"51820"' '"10250"'; do expect_in "ports lists $needle" "$needle" "$out"; done
if [[ "$out" == *'"8472"'* ]]; then bad "ports must not list 8472 for wireguard-native"; else ok "ports omits 8472 for wireguard-native"; fi
run "$PY" "$GUARD" ports --role agent; expect_rc "ports agent" 0 "$rc"
if [[ "$out" == *" 6443 "* ]]; then bad "agent ports must not list 6443"; else ok "agent ports omit 6443"; fi
run "$PY" "$GUARD" ports --role master; expect_rc "ports bad role" 64 "$rc"
run "$PY" "$GUARD" nonsense; expect_rc "unknown subcommand" 64 "$rc"

echo "== k3s-guard MCP server =="
"$PY" -c 'import sys; open(sys.argv[1], "w").write("a: " + "x" * (1 << 20) + "\n")' "$TMP/big.yaml"
echo "a: b" > "$TMP/notes.txt"
run env K3S_GUARD_ROOT="$TMP/does-not-exist" "$PY" "$MCP" </dev/null; expect_rc "MCP exits 2 when K3S_GUARD_ROOT is not a dir" 2 "$rc"
mcp_out="$(cd "$TMP" && K3S_GUARD_ROOT="$TMP" "$PY" "$MCP" <<EOF
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"selftest","version":"0"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/list"}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"k3s_lint_config","arguments":{"paths":["bad.yaml"]}}}
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"k3s_diff_server_flags","arguments":{"paths":["srv-a.yaml","srv-b.yaml"]}}}
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"k3s_lint_registries","arguments":{"path":"/etc/hosts"}}}
{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"k3s_render_upgrade_plans","arguments":{"version":"latest"}}}
{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"k3s_ports","arguments":{"role":"server","ha":"etcd"}}}
{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"kubectl_apply","arguments":{}}}
{"jsonrpc":"2.0","id":9,"method":"nope"}
{"jsonrpc":"2.0","id":10,"method":"ping"}
not json
[1]
{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"k3s_lint_config","arguments":{"paths":["broken-secret1.yaml"]}}}
{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"k3s_lint_config","arguments":{"paths":["big.yaml"]}}}
{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"k3s_lint_config","arguments":{"paths":["notes.txt"]}}}
EOF
)"
printf '%s\n' "$mcp_out" > "$TMP/mcp.jsonl"
run "$PY" - "$TMP/mcp.jsonl" "$(cd "$TMP" && pwd -P)" <<'PYEOF'
import json, sys
lines = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
root = sys.argv[2]
by = {m.get("id"): m for m in lines}
def check(cond, msg):
    print(("ok   " if cond else "FAIL ") + msg)
    return cond
good = True
good &= check(len(lines) == 15, f"15 responses (notification gets none), got {len(lines)}")
init = by[1]["result"]
good &= check(init["serverInfo"]["name"] == "k3s-guard" and init["protocolVersion"] == "2025-06-18", "initialize: name + protocolVersion")
names = sorted(t["name"] for t in by[2]["result"]["tools"])
want = sorted(["k3s_lint_config", "k3s_lint_registries", "k3s_diff_server_flags",
               "k3s_render_k6_helmchart", "k3s_render_upgrade_plans", "k3s_ports"])
good &= check(names == want, f"tools/list: {names}")
good &= check(all(t["annotations"]["readOnlyHint"] for t in by[2]["result"]["tools"]), "all tools readOnlyHint")
r3 = by[3]["result"]; p3 = json.loads(r3["content"][0]["text"])
good &= check(not r3["isError"] and p3["summary"]["errors"] == 3, "tools/call k3s_lint_config: 3 errors")
good &= check("SUPERSECRETTOKENVALUE" not in r3["content"][0]["text"], "tools/call does not leak token")
p4 = json.loads(by[4]["result"]["content"][0]["text"])
good &= check(not p4["ok"] and "AGENTSECRET" not in by[4]["result"]["content"][0]["text"], "tools/call diff: mismatch + redaction")
good &= check(by[5]["result"]["isError"] and "outside K3S_GUARD_ROOT" in by[5]["result"]["content"][0]["text"], "path outside root rejected")
good &= check(by[6]["result"]["isError"], "invalid version -> isError")
p7 = json.loads(by[7]["result"]["content"][0]["text"])
good &= check(any(r["port"] == "2379-2380" for r in p7["inbound"]), "k3s_ports etcd rows")
good &= check(by[8]["error"]["code"] == -32602, "unknown tool -> -32602")
good &= check(by[9]["error"]["code"] == -32601, "unknown method -> -32601")
good &= check(by[10]["result"] == {}, "ping -> {}")
nulls = [m["error"] for m in lines if m.get("id") is None]
good &= check(any(e["code"] == -32700 for e in nulls), "parse error -> -32700")
good &= check(any(e["code"] == -32600 and e["message"] == "invalid request" for e in nulls), "non-object request -> invalid request")
t11 = by[11]["result"]["content"][0]["text"]
good &= check(by[11]["result"]["isError"] and "LEAKME123" not in t11 and root not in t11, "MCP parse error hides line text + root")
good &= check(by[12]["result"]["isError"] and "larger than" in by[12]["result"]["content"][0]["text"], "MCP rejects files over 1 MiB")
good &= check(by[13]["result"]["isError"] and ".yaml/.yml" in by[13]["result"]["content"][0]["text"], "MCP rejects non-YAML suffix")
errs = [json.dumps(m["error"]) if "error" in m else m["result"]["content"][0]["text"]
        for m in lines if "error" in m or m["result"].get("isError")]
good &= check(all(root not in e for e in errs), "MCP errors never show the root path")
sys.exit(0 if good else 1)
PYEOF
while IFS= read -r line; do
  case "$line" in "ok   "*) ok "${line#ok   }" ;; "FAIL "*) bad "${line#FAIL }" ;; *) [[ -n "$line" ]] && bad "mcp: $line" ;; esac
done <<< "$out"
expect_rc "MCP assertions" 0 "$rc"

echo "== k3s-preflight.sh =="
run "$BASH" "$HERE/k3s-preflight.sh" --role bogus; expect_rc "preflight bad role" 64 "$rc"
run "$BASH" "$HERE/k3s-preflight.sh" --role server --ha etcd
if [[ "$(uname -s)" != Linux ]]; then
  expect_rc "preflight on non-Linux host fails cleanly" 1 "$rc"
  expect_in "preflight reports non-Linux host" "not a Linux host" "$out"
else
  if [[ "$rc" == 0 || "$rc" == 1 ]]; then ok "preflight ran on Linux (rc=$rc)"; else bad "preflight rc=$rc"; fi
  expect_in "preflight prints summary" "summary:" "$out"
fi

echo "== k3s-doctor.sh (stub kubectl) =="
mkdir -p "$TMP/bin"
cat > "$TMP/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
# Stub kubectl for k3s-selftest: canned read-only answers, STUB_MODE selects the scenario.
args=" $* "
case "$args" in
  *" apply "*|*" delete "*|*" patch "*|*" create "*|*" drain "*|*" cordon "*|*" exec "*) echo "mutating verb called: $*" >&2; exit 99 ;;
esac
[[ "${STUB_MODE:-}" == unreachable && "$args" == *" version "* ]] && exit 1
if [[ "${STUB_MODE:-}" == forbidden && "$args" == *" get "* ]]; then
  echo 'Error from server (Forbidden): resource is forbidden: User "stub" cannot list it' >&2; exit 1
fi
case "$args" in
  *" config current-context "*) echo stub-k3s ;;
  *" version -o json "*) printf '{"clientVersion":{"gitVersion":"v1.37.3"},\n"serverVersion":{"gitVersion":"v1.37.3+k3s1"}}\n' ;;
  *" version "*) exit 0 ;;
  *" get nodes "*)
    agent_ver="v1.37.3+k3s1"; ready=True
    [[ "${STUB_MODE:-}" == skew ]] && agent_ver="v1.38.0+k3s1"
    [[ "${STUB_MODE:-}" == notready ]] && ready=False
    printf 'srv1\tTrue\ttrue\tv1.37.3+k3s1\t\nagent1\t%s\t\t%s\t\n' "$ready" "$agent_ver"
    # etcd-only server (disable-apiserver): newer than srv1 but a server, so no skew
    [[ "${STUB_MODE:-}" == etcdonly ]] && printf 'etcd1\tTrue\t\tv1.38.0+k3s1\ttrue\n'
    true ;;
  *" get deploy -n kube-system "*) printf 'coredns\t1\t1\nlocal-path-provisioner\t1\t1\nmetrics-server\t1\t1\n' ;;
  *" get ds -A "*) printf 'kube-system\tsvclb-web-1a2b3c\t2\t2\n' ;;
  *" get crd helmcharts.helm.cattle.io "*) exit 0 ;;
  *" get helmcharts.helm.cattle.io -A "*) printf 'kube-system\tk6-operator\tk6-operator\t4.8.0\n' ;;
  *" get jobs -A "*)
    case "${STUB_MODE:-}" in
      helmfail) printf 'kube-system\thelm-install-k6-operator\tTrue\t3\n' ;;
      backoff)  printf 'kube-system\thelm-install-k6-operator\t\t2\n' ;;  # still retrying
      *)        printf 'kube-system\thelm-install-k6-operator\t\t\n' ;;
    esac ;;
  *" get crd etcdsnapshotfiles.k3s.cattle.io "*) exit 0 ;;
  *" get etcdsnapshotfiles.k3s.cattle.io "*) printf 'etcdsnapshotfile.k3s.cattle.io/a\netcdsnapshotfile.k3s.cattle.io/b\n' ;;
  *" get namespace k6-operator-system "*) exit 0 ;;
  *" get crd testruns.k6.io "*) exit 0 ;;
  *" get secret"*) echo "secrets must never be read" >&2; exit 98 ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$TMP/bin/kubectl"
run env PATH="$TMP/bin:$PATH" "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor healthy cluster" 0 "$rc"
for needle in "traefik                  disabled or missing" "ETCDSnapshotFile objects: 2" "CRD testruns.k6.io present" "svclb-web-1a2b3c"; do
  expect_in "doctor reports: $needle" "$needle" "$out"
done
run env PATH="$TMP/bin:$PATH" STUB_MODE=notready "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor NotReady node" 4 "$rc"
run env PATH="$TMP/bin:$PATH" STUB_MODE=skew "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor agent newer than server" 5 "$rc"
expect_in "doctor reports skew" "SKEW agent1" "$out"
run env PATH="$TMP/bin:$PATH" STUB_MODE=helmfail "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor failed helm-install job" 5 "$rc"
run env PATH="$TMP/bin:$PATH" STUB_MODE=backoff "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor helm job in backoff is not failed" 0 "$rc"
run env PATH="$TMP/bin:$PATH" STUB_MODE=etcdonly "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor etcd-only server is not an agent" 0 "$rc"
expect_in "doctor shows etcd role" "etcd1" "$out"
run env PATH="$TMP/bin:$PATH" STUB_MODE=forbidden "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor Forbidden -> incomplete" 6 "$rc"
expect_in "doctor reports UNKNOWN on Forbidden" "UNKNOWN (check failed: Error from server (Forbidden)" "$out"
if [[ "$out" == *"VERDICT: healthy"* || "$out" == *"disabled or missing"* || "$out" == *" absent "* ]]; then
  bad "doctor Forbidden must not report healthy/absent"
else ok "doctor Forbidden never reports healthy/absent"; fi
run env PATH="$TMP/bin:$PATH" STUB_MODE=unreachable "$BASH" "$HERE/k3s-doctor.sh"; expect_rc "doctor API unreachable" 3 "$rc"
run env PATH="$TMP/bin:$PATH" "$BASH" "$HERE/k3s-doctor.sh" --context; expect_rc "doctor --context without value" 64 "$rc"
mkdir -p "$TMP/nokubectl"; ln -s "$BASH" "$TMP/nokubectl/bash"
for b in awk sed cut grep tr wc tail head; do p="$(command -v "$b" || true)"; [[ -n "$p" ]] && ln -sf "$p" "$TMP/nokubectl/$b"; done
run env PATH="$TMP/nokubectl" "$TMP/nokubectl/bash" "$HERE/k3s-doctor.sh"; expect_rc "doctor without kubectl" 2 "$rc"

echo
echo "passed: $pass  failed: $fail"
[[ $fail -eq 0 ]]
