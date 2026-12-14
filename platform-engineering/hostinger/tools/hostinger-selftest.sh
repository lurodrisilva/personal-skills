#!/usr/bin/env bash
# hostinger-selftest.sh — READ-ONLY offline self-test for the hostinger skill tools.
#
# Exercises: bash -n on every .sh, py_compile on every .py, hostinger_guard.py (classify fixtures
# for every class, scan-config with a fake token that must never be echoed, dns-diff, mcp-allowlist,
# usage exits), the hostinger-guard MCP server (initialize, tools/list, tools/call, root
# confinement), hostinger-api-probe.sh fail-fast paths, and hostinger-doctor.sh (CLI missing,
# no credentials, and a hanging stub CLI that must be cut off by the timeout), plus regression
# cases for every bypass / redaction finding of the security and critic reviews (H1-H2, M1-M5,
# L1-L8, C-MAJ4, m1, m5).
# No network, no Hostinger account and no real token are needed; nothing outside a temp dir
# is written. Works with macOS /bin/bash 3.2 and bash 5.
#
# Usage: hostinger-selftest.sh            exit 0 = all checks passed, 1 = a check failed
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="$HERE/hostinger_guard.py"
MCP="$HERE/hostinger_mcp_server.py"
DOCTOR="$HERE/hostinger-doctor.sh"
PROBE="$HERE/hostinger-api-probe.sh"
PY="${PYTHON:-python3}"
export PYTHONDONTWRITEBYTECODE=1  # keep tools/ free of __pycache__
BASH_BIN="${BASH:-bash}"
FAKE="hst_FAKE_SELFTEST_0123456789"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/hostinger-selftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n' "$1"; }
expect_rc() { # name expected actual
  if [[ "$2" == "$3" ]]; then ok "$1 (rc=$3)"; else bad "$1 (want rc=$2, got $3)"; fi
}
expect_in() { # name needle haystack
  if [[ "$3" == *"$2"* ]]; then ok "$1"; else bad "$1 (missing: $2)"; fi
}
expect_not_in() { # name needle haystack
  if [[ "$3" == *"$2"* ]]; then bad "$1 (found forbidden text)"; else ok "$1"; fi
}
run() { set +e; out="$("$@" 2>&1)"; rc=$?; set -e; }

echo "== syntax"
for f in "$HERE"/*.sh; do
  if "$BASH_BIN" -n "$f"; then ok "bash -n $(basename "$f")"; else bad "bash -n $(basename "$f")"; fi
done
for f in "$HERE"/*.py; do
  if "$PY" -c 'import py_compile,sys; py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)' \
      "$f" "$TMP/$(basename "$f")c" 2>/dev/null; then ok "py_compile $(basename "$f")"
  else bad "py_compile $(basename "$f")"; fi
done

echo "== classify"
cls() { # expected_rc expected_class args...
  local want="$1" wcls="$2"; shift 2
  run "$PY" "$GUARD" classify -- "$@"
  if [[ "$rc" == "$want" && "$out" == "$wcls:"* ]]; then ok "classify $* -> $wcls (rc=$rc)"
  else bad "classify $* (want $wcls/rc=$want, got rc=$rc: ${out%%$'\n'*})"; fi
}
cls 0  read-only      vps virtual-machines list
cls 0  read-only      domains portfolio get example.com
cls 0  read-only      auth status
cls 0  read-only      version
cls 0  read-only      dns records validate example.com
cls 10 mutating       vps virtual-machines start 123
cls 13 returns-secret ai-router api-keys reveal 5
cls 13 returns-secret ai-router api-keys create
run python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import hostinger_guard as g; g.BOOL_FLAGS = set(g.BOOL_FLAGS) | {"--show-password"}; sys.exit(g.classify(["vps", "virtual-machines", "--show-password", "recreate", "1"])["exit_code"])' "$HERE"
expect_rc "classify: boolean flag with a secret-like name does not swallow the next command word" 11 "$rc"
cls 13 returns-secret mail api-tokens create
cls 11 destructive    ai-router api-keys delete 3
cls 0  read-only      mail api-tokens list
cls 10 mutating       VPS virtual-machines recreate 1
cls 11 destructive    dns records update example.com --overwrite false --zone @zone.json
cls 10 mutating       dns records update example.com --overwrite=false --zone @zone.json
cls 10 mutating       some-new-group frobnicate
cls 11 destructive    dns records update example.com --zone @zone.json
cls 11 destructive    vps virtual-machines recreate 123
cls 11 destructive    vps firewall replace-all-rules-in-group 7
cls 11 destructive    dns snapshots restore example.com 9 --yes
cls 11 destructive    up
cls 12 spends-money   billing orders create-purchase --items x
cls 12 spends-money   billing subscriptions renew 1
cls 12 spends-money   domains portfolio purchase --domain example.com
cls 12 spends-money   vps virtual-machines purchase --item-id x --dry-run
cls 13 returns-secret domains portfolio authorization-code example.com
cls 13 returns-secret gpu instances credentials 1
cls 13 returns-secret wordpress installations jwt-token user wp
run "$PY" "$GUARD" --json classify -- hostinger vps virtual-machines recreate 1 --dry-run
expect_rc "classify --json dry-run keeps underlying class" 11 "$rc"
expect_in "classify --json notes dry-run" "dry-run: no request sent" "$out"
run "$PY" "$GUARD" classify --
expect_rc "classify with no command is usage" 64 "$rc"
run "$PY" "$GUARD" bogus
expect_rc "unknown subcommand is usage" 64 "$rc"

echo "== scan-config"
mkdir -p "$TMP/cfg"
printf 'api_token: %s\nformat: json\n' "$FAKE" > "$TMP/cfg/hostinger.yaml"
chmod 644 "$TMP/cfg/hostinger.yaml"
cat > "$TMP/cfg/mcp.json" <<EOF
{"mcpServers": {"hostinger-mcp": {"command": "npx", "args": ["-y", "@hostinger/mcp"],
  "env": {"API_TOKEN": "$FAKE"}}}}
EOF
printf 'export HOSTINGER_API_TOKEN="%s"\nOTHER=1\n' "$FAKE" > "$TMP/cfg/.env"
cat > "$TMP/cfg/safe.json" <<'EOF'
{"mcpServers": {"hostinger": {"env": {"API_TOKEN": "${HOSTINGER_API_TOKEN}"}}}}
EOF
printf '{"API_TOKEN": "%s", broken' "$FAKE" > "$TMP/cfg/broken.json"
run "$PY" "$GUARD" scan-config "$TMP/cfg/hostinger.yaml" "$TMP/cfg/mcp.json" "$TMP/cfg/.env" "$TMP/cfg/broken.json"
expect_rc "scan-config finds plaintext tokens" 1 "$rc"
expect_in "scan-config reports yaml key" "key=api_token" "$out"
expect_in "scan-config reports json path" '$.mcpServers.hostinger-mcp.env.API_TOKEN' "$out"
expect_in "scan-config reports .env line" "key=HOSTINGER_API_TOKEN  at line 1" "$out"
expect_in "scan-config flags loose mode" "group/other readable" "$out"
expect_in "scan-config parse error has no content" "JSON parse error at line 1" "$out"
expect_not_in "scan-config text never echoes the token" "$FAKE" "$out"
expect_not_in "scan-config text never echoes a token fragment" "FAKE_SELFTEST" "$out"
run "$PY" "$GUARD" --json scan-config "$TMP/cfg/hostinger.yaml" "$TMP/cfg/mcp.json" "$TMP/cfg/.env" "$TMP/cfg/broken.json"
expect_rc "scan-config --json rc" 1 "$rc"
expect_not_in "scan-config --json never echoes the token" "FAKE_SELFTEST" "$out"
run "$PY" "$GUARD" scan-config "$TMP/cfg/safe.json"
expect_rc "scan-config ignores \${VAR} references" 0 "$rc"
run "$PY" "$GUARD" scan-config "$TMP/cfg/missing.yaml"
expect_rc "scan-config missing explicit file" 2 "$rc"

echo "== dns-diff"
cat > "$TMP/cfg/current.json" <<'EOF'
[{"name": "@", "type": "A", "ttl": 300, "records": [{"content": "192.0.2.1"}, {"content": "192.0.2.2"}]},
 {"name": "@", "type": "TXT", "ttl": 300, "records": [{"content": "v=spf1 -all"}]},
 {"name": "mail", "type": "MX", "ttl": 3600, "records": [{"content": "10 mx.example.net"}]}]
EOF
cat > "$TMP/cfg/desired.json" <<'EOF'
{"zone": [{"name": "@", "type": "A", "ttl": 300, "records": [{"content": "192.0.2.1"}]},
          {"name": "www", "type": "CNAME", "ttl": 300, "records": [{"content": "example.com"}]},
          {"name": "mail", "type": "MX", "ttl": 3600, "records": [{"content": "10 mx.example.net"}]}]}
EOF
run "$PY" "$GUARD" dns-diff --current "$TMP/cfg/current.json" --desired "$TMP/cfg/desired.json"
expect_rc "dns-diff differences" 1 "$rc"
expect_in "dns-diff add" "+ ADD     www CNAME" "$out"
expect_in "dns-diff change drops content" "drop=['192.0.2.2']" "$out"
expect_in "dns-diff removal" "- REMOVE  @ TXT" "$out"
expect_in "dns-diff overwrite warning" "--overwrite=true" "$out"
run "$PY" "$GUARD" dns-diff --current "$TMP/cfg/current.json" --desired "$TMP/cfg/current.json"
expect_rc "dns-diff identical zones" 0 "$rc"
run "$PY" "$GUARD" dns-diff --current "$TMP/cfg/broken.json" --desired "$TMP/cfg/current.json"
expect_rc "dns-diff bad JSON" 2 "$rc"
expect_not_in "dns-diff bad JSON never echoes content" "FAKE_SELFTEST" "$out"
run "$PY" "$GUARD" dns-diff --current "$TMP/cfg/current.json"
expect_rc "dns-diff missing --desired is usage" 64 "$rc"

echo "== mcp-allowlist"
run "$PY" "$GUARD" mcp-allowlist
expect_rc "mcp-allowlist rc" 0 "$rc"
expect_in "mcp-allowlist allows execute-read" "mcp__hostinger__execute-read" "$out"
expect_in "mcp-allowlist allows multi-execute-read" "mcp__hostinger__multi-execute-read" "$out"
run "$PY" "$GUARD" --json mcp-allowlist --format json --server hst
expect_in "mcp-allowlist --server" "mcp__hst__search" "$out"

echo "== MCP server"
mcp_in="$TMP/mcp.in"
{
  echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"selftest","version":"0"}}}'
  echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'
  echo '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
  echo '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"classify_command","arguments":{"args":["billing","subscriptions","renew","1"]}}}'
  echo '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"scan_config","arguments":{"paths":["cfg/hostinger.yaml","cfg/mcp.json"]}}}'
  echo '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"dns_diff","arguments":{"current":"cfg/current.json","desired":"../etc/passwd"}}}'
  echo '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"nope","arguments":{}}}'
  echo '{"jsonrpc":"2.0","id":7,"method":"bogus/method"}'
  echo 'not json'
  echo '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"mcp_allowlist","arguments":{}}}'
} > "$mcp_in"
set +e
mcp_out="$(cd "$TMP" && HOSTINGER_GUARD_ROOT="$TMP" "$PY" "$MCP" < "$mcp_in" 2>&1)"; mrc=$?
set -e
expect_rc "MCP server exits cleanly on EOF" 0 "$mrc"
nlines="$(printf '%s\n' "$mcp_out" | grep -c '"jsonrpc"' || true)"
expect_rc "MCP answers 8 requests + 1 parse error, ignores the notification" 9 "$nlines"
mcp_line() { printf '%s\n' "$mcp_out" | grep "\"id\": $1[,}]" || true; }
expect_in "MCP initialize serverInfo" '"name": "hostinger-guard"' "$(mcp_line 1)"
tl="$(mcp_line 2)"
for t in classify_command scan_config dns_diff mcp_allowlist doctor; do
  expect_in "MCP tools/list has $t" "\"name\": \"$t\"" "$tl"
done
expect_in "MCP classify via tools/call" 'spends-money' "$(mcp_line 3)"
expect_in "MCP scan_config finds token" 'api_token' "$(mcp_line 4)"
expect_not_in "MCP scan_config never echoes the token" "FAKE_SELFTEST" "$mcp_out"
expect_not_in "MCP hides the absolute root" "$TMP" "$(mcp_line 4)"
expect_in "MCP rejects path escaping root" 'outside HOSTINGER_GUARD_ROOT' "$(mcp_line 5)"
expect_in "MCP unknown tool is -32602" '-32602' "$(mcp_line 6)"
expect_in "MCP unknown method is -32601" '-32601' "$(mcp_line 7)"
expect_in "MCP parse error is -32700" '-32700' "$mcp_out"
expect_in "MCP mcp_allowlist via tools/call" 'execute-read' "$(mcp_line 8)"
set +e
HOSTINGER_GUARD_ROOT="$TMP/does-not-exist" "$PY" "$MCP" </dev/null >/dev/null 2>&1; mrc=$?
set -e
expect_rc "MCP bad HOSTINGER_GUARD_ROOT exits 2" 2 "$mrc"

echo "== api probe (offline)"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE"
expect_rc "probe without HOSTINGER_API_TOKEN fails fast" 3 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --method POST
expect_rc "probe refuses POST" 64 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /api/domains/v1/portfolio/example.com/auth-code
expect_rc "probe refuses secret-returning path" 64 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /etc/passwd
expect_rc "probe refuses non-/api path" 64 "$rc"
run env HOSTINGER_API_URL=http://developers.hostinger.com HOSTINGER_API_TOKEN="$FAKE" "$BASH_BIN" "$PROBE"
expect_rc "probe refuses non-https base URL" 64 "$rc"
run env HOSTINGER_API_URL=https://127.0.0.1:9 HOSTINGER_API_TOKEN="$FAKE" "$BASH_BIN" "$PROBE" --endpoint domains --max-time 5
expect_rc "probe reports curl error on unreachable host" 1 "$rc"
expect_not_in "probe never echoes the token" "FAKE_SELFTEST" "$out"

echo "== doctor"
mkdir -p "$TMP/home" "$TMP/stub"
run env -u HOSTINGER_API_TOKEN -u HAPI_API_TOKEN HOME="$TMP/home" PATH="/usr/bin:/bin" "$BASH_BIN" "$DOCTOR"
expect_rc "doctor without hostinger on PATH" 2 "$rc"
printf '#!/bin/sh\nexec sleep 30\n' > "$TMP/stub/hostinger"
chmod +x "$TMP/stub/hostinger"
start=$(date +%s)
run env -u HOSTINGER_API_TOKEN -u HAPI_API_TOKEN HOME="$TMP/home" PATH="$TMP/stub:/usr/bin:/bin" \
  HOSTINGER_DOCTOR_TIMEOUT=2 "$BASH_BIN" "$DOCTOR"
expect_rc "doctor with no credentials (never calls the CLI API)" 3 "$rc"
expect_in "doctor says no credential" "no credential detected" "$out"
run env -u HAPI_API_TOKEN HOSTINGER_API_TOKEN="$FAKE" HOME="$TMP/home" PATH="$TMP/stub:/usr/bin:/bin" \
  HOSTINGER_DOCTOR_TIMEOUT=2 "$BASH_BIN" "$DOCTOR"
elapsed=$(( $(date +%s) - start ))
expect_rc "doctor with a hanging CLI warns instead of hanging" 4 "$rc"
expect_in "doctor reports the auth-status timeout" "timed out" "$out"
expect_not_in "doctor never echoes the token" "FAKE_SELFTEST" "$out"
if [[ $elapsed -lt 25 ]]; then ok "doctor timeouts bounded (${elapsed}s)"; else bad "doctor took ${elapsed}s"; fi
run "$BASH_BIN" "$DOCTOR" --bogus
expect_rc "doctor bad flag is usage" 64 "$rc"

echo "== regressions: classify bypasses (review H1/H2/L5)"
cls 12 spends-money   billing orders create-purchase --item-id help
cls 11 destructive    vps virtual-machines recreate 1 --template help
cls 10 mutating       vps firewall create --name help
cls 11 destructive    vps virtual-machines recreate 1 -- --help
cls 11 destructive    --format json dns records update example.com
cls 11 destructive    --format json vps virtual-machines set-root-password 1
cls 12 spends-money   --format json --profile x billing orders create-purchase
cls 10 mutating       hosting websites create --name list
cls 11 destructive    vps virtual-machines recreate --data help 1
run "$PY" "$GUARD" classify -- vps virtual-machines recreate --data help 1
expect_in "classify shows only the matched command words" "destructive: vps virtual-machines recreate"$'\n' "$out"
cls 11 destructive    -o json --jq .data --config /tmp/h.yaml --domain example.com --order-id 9 --username u dns records reset example.com
cls 11 destructive    --config=/tmp/h.yaml -ojson dns records delete example.com
cls 11 destructive    dns records update example.com --overwrite false --zone @z.json
cls 11 destructive    vps firewall delete 1 --foo --help
cls 11 destructive    vps firewall delete 1 --help=false
cls 11 destructive    vps virtual-machines recreate 1 --help
cls 10 mutating       vps get-thing frobnicate
run "$PY" "$GUARD" classify -- --format json
expect_rc "classify: only global flags + value is usage (no command)" 64 "$rc"
cls 0  read-only      help vps
cls 0  read-only      vps virtual-machines list --help
cls 0  read-only      --help
cls 0  read-only      -o json vps virtual-machines list
cls 0  read-only      --jq '.data[].id' --format=json vps virtual-machines list
cls 11 destructive    vps firewall bulk-delete-rules 1
cls 11 destructive    vps vm recreate 1
cls 10 mutating       hosting websites start-setup

echo "== regressions: new classify rules (review m5)"
cls 10 mutating       vps recovery start 1 --root-password x
cls 10 mutating       vps recovery stop 1
cls 10 mutating       vps ssh-keys add-virtual-machine 1 --keys "ssh-ed25519 AAAAC3Nz selftest"
cls 10 mutating       dns records add example.com --zone @z.json
cls 11 destructive    dns records delete example.com --filters @f.json

echo "== regressions: classify never echoes argument values (review C-MAJ4)"
LOWFAKE="hsk_fake_selftest_lowercase_value"
for argv in "config set api_token $FAKE" "config set token $LOWFAKE" \
    "vps recovery start 1 --root-password $FAKE" "vps virtual-machines set-root-password 1 --password=$FAKE" \
    "--api-token $FAKE vps virtual-machines list" "some-group token $LOWFAKE" "foo bar --secret-key $LOWFAKE"; do
  # shellcheck disable=SC2086
  run "$PY" "$GUARD" classify -- $argv
  expect_not_in "classify text hides values: ${argv%% *} ..." "FAKE_SELFTEST" "$out"
  expect_not_in "classify text hides lowercase values: ${argv%% *} ..." "fake_selftest" "$out"
  # shellcheck disable=SC2086
  run "$PY" "$GUARD" --json classify -- $argv
  expect_not_in "classify --json hides values: ${argv%% *} ..." "FAKE_SELFTEST" "$out"
  expect_not_in "classify --json hides lowercase values: ${argv%% *} ..." "fake_selftest" "$out"
done
run "$PY" "$GUARD" classify -- config set api_token "$FAKE"
expect_in "classify config set api_token shows the command only" "mutating: config set"$'\n' "$out"

echo "== regressions: scan-config detection (review L8)"
mkdir -p "$TMP/cfg2"
printf 'hostinger_api_token=%s\n' "$FAKE" > "$TMP/cfg2/lower.env"
printf 'hostinger:\n  api_token: Ab3dE9xY\n' > "$TMP/cfg2/nested.yaml"
printf 'hostinger.api_token: %s\n' "$FAKE" > "$TMP/cfg2/dotted.yaml"
printf '{"tools": {"hostinger": {"auth": {"Api_Token": "%s"}}}}\n' "$FAKE" > "$TMP/cfg2/nested.json"
printf 'api_token: changeme\nHOSTINGER_API_TOKEN=${HOSTINGER_API_TOKEN}\napi_token: "abc"\n' > "$TMP/cfg2/placeholders.yaml"
for f in lower.env nested.yaml dotted.yaml nested.json; do
  run "$PY" "$GUARD" scan-config "$TMP/cfg2/$f"
  expect_rc "scan-config finds token in $f" 1 "$rc"
  expect_not_in "scan-config $f never echoes the value" "FAKE_SELFTEST" "$out"
  expect_not_in "scan-config $f never echoes the short value" "Ab3dE9xY" "$out"
done
run "$PY" "$GUARD" scan-config "$TMP/cfg2/placeholders.yaml"
expect_rc "scan-config ignores placeholders / \${VAR} / tiny values" 0 "$rc"
head -c 9000000 /dev/zero | tr '\0' 'a' > "$TMP/cfg2/huge.env"
run "$PY" "$GUARD" scan-config "$TMP/cfg2/huge.env"
expect_rc "scan-config refuses a file over the read cap" 2 "$rc"
ln -s "$TMP/cfg/.env" "$TMP/cfg2/link.env"
run "$PY" "$GUARD" scan-config "$TMP/cfg2/link.env"
expect_rc "scan-config follows a CLI-given symlink once (resolved, O_NOFOLLOW)" 1 "$rc"

echo "== regressions: dns-diff disabled records (review L8)"
cat > "$TMP/cfg2/cur-dis.json" <<'EOF'
[{"name": "@", "type": "A", "ttl": 300, "records": [{"content": "192.0.2.1"}, {"content": "192.0.2.9", "is_disabled": true}]}]
EOF
cat > "$TMP/cfg2/des-dis.json" <<'EOF'
[{"name": "@", "type": "A", "ttl": 300, "records": [{"content": "192.0.2.1"}]}]
EOF
run "$PY" "$GUARD" dns-diff --current "$TMP/cfg2/cur-dis.json" --desired "$TMP/cfg2/des-dis.json"
expect_rc "dns-diff reports a disabled record the overwrite would delete" 1 "$rc"
expect_in "dns-diff flags the disabled record under drop" "drop=['192.0.2.9 [disabled]']" "$out"
expect_in "dns-diff warns about disabled records" "disabled record(s)" "$out"
run "$PY" "$GUARD" dns-diff --current "$TMP/cfg2/cur-dis.json" --desired "$TMP/cfg2/cur-dis.json"
expect_rc "dns-diff identical zones with disabled records" 0 "$rc"

echo "== regressions: mcp-allowlist --server (review L7)"
for bad in 'a*' 'x y' '' 'mcp__evil*' "$(printf 'a%.0s' $(seq 1 65))"; do
  run "$PY" "$GUARD" mcp-allowlist --server "$bad"
  expect_rc "mcp-allowlist rejects --server '${bad:0:12}'" 64 "$rc"
done
run "$PY" "$GUARD" mcp-allowlist --server my_hostinger-2
expect_rc "mcp-allowlist accepts a sane --server" 0 "$rc"

echo "== regressions: MCP server (review M5/L6/L7/L8)"
set +e
env -u HOSTINGER_GUARD_ROOT "$PY" "$MCP" </dev/null >/dev/null 2>&1; mrc=$?
set -e
expect_rc "MCP without HOSTINGER_GUARD_ROOT exits 2" 2 "$mrc"
set +e
HOSTINGER_GUARD_ROOT=/ "$PY" "$MCP" </dev/null >/dev/null 2>&1; mrc=$?
set -e
expect_rc "MCP refuses HOSTINGER_GUARD_ROOT=/" 2 "$mrc"
set +e
HOSTINGER_GUARD_ROOT="$HOME" "$PY" "$MCP" </dev/null >/dev/null 2>&1; mrc=$?
set -e
expect_rc "MCP refuses HOSTINGER_GUARD_ROOT=\$HOME" 2 "$mrc"
mkdir -p "$TMP/root/sub" "$TMP/rootx"
cp "$TMP/cfg/hostinger.yaml" "$TMP/root/sub/h.yaml"
cp "$TMP/cfg/hostinger.yaml" "$TMP/rootx/h.yaml"
ln -s "$TMP/rootx/h.yaml" "$TMP/root/escape.yaml"
head -c 1100000 /dev/zero | tr '\0' 'a' > "$TMP/root/big.yaml"
mcp_in2="$TMP/mcp2.in"
{
  echo '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"scan_config","arguments":{"paths":["escape.yaml"]}}}'
  echo '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"scan_config","arguments":{"paths":["../rootx/h.yaml"]}}}'
  echo '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"scan_config","arguments":{"paths":["big.yaml"]}}}'
  echo '{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"mcp_allowlist","arguments":{"server":"a*"}}}'
  echo '{"jsonrpc":"2.0","id":15,"method":"tools/call","params":{"name":"scan_config","arguments":{"paths":["sub/h.yaml"]}}}'
  echo '{"jsonrpc":"2.0","id":16,"method":"tools/call","params":{"name":"classify_command","arguments":{"args":["config","set","api_token","hst_FAKE_SELFTEST_0123456789"]}}}'
  head -c 1100000 /dev/zero | tr '\0' 'a'; echo
  echo '{"jsonrpc":"2.0","id":17,"method":"ping"}'
} > "$mcp_in2"
set +e
mcp_out2="$(cd "$TMP" && HOSTINGER_GUARD_ROOT="$TMP/root" "$PY" "$MCP" < "$mcp_in2" 2>&1)"; mrc=$?
set -e
mcp_out="$mcp_out2"
expect_rc "MCP regression run exits cleanly" 0 "$mrc"
expect_in "MCP rejects a symlink escaping the root" 'outside HOSTINGER_GUARD_ROOT' "$(mcp_line 11)"
expect_in "MCP rejects ../ into a sibling dir sharing the root prefix" 'outside HOSTINGER_GUARD_ROOT' "$(mcp_line 12)"
expect_in "MCP enforces the 1 MiB file cap" 'larger than 1048576 bytes' "$(mcp_line 13)"
expect_in "MCP mcp_allowlist rejects a bad server name" '"isError": true' "$(mcp_line 14)"
expect_in "MCP shows root-relative paths" 'sub/h.yaml' "$(mcp_line 15)"
expect_not_in "MCP hides the absolute root" "$TMP/root" "$(mcp_line 15)"
expect_not_in "MCP classify never echoes the token" "FAKE_SELFTEST" "$(mcp_line 16)"
expect_in "MCP rejects a >1 MiB request line with -32700" '-32700' "$mcp_out2"
expect_in "MCP keeps serving after an over-long line" '"id": 17, "result"' "$mcp_out2"
run env HOSTINGER_GUARD_ROOT="$TMP/root" "$PY" -c 'import sys; sys.path.insert(0, sys.argv[1]); import hostinger_mcp_server as M, os
r = str(M._root())
assert M._hide_root(r + "x/y") == r + "x/y", "sibling prefix mangled"
assert M._hide_root(r + os.sep + "a") == "a"
assert M._hide_root(r) == "."
print("prefix-ok")' "$HERE"
expect_in "MCP _hide_root is prefix-based (sibling dir untouched)" "prefix-ok" "$out"

echo "== regressions: api probe (review M1/M2/L3/L4)"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --max-time 0
expect_rc "probe refuses --max-time 0" 64 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --max-time 301
expect_rc "probe refuses --max-time 301" 64 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /api/domains/v1/whois
expect_rc "probe refuses a --path outside the prefix allow-list" 64 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /api/domains/v1/whois --allow-custom-path
expect_rc "probe --allow-custom-path reaches the token check" 3 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /api/domains/v1/portfolio/x/auth-code --allow-custom-path
expect_rc "probe still refuses secret paths with --allow-custom-path" 64 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /api/dns/v1/zones/example.com
expect_rc "probe allows a DNS zone path" 3 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path /api/vps/v1/virtual-machines
expect_rc "probe allows a listed endpoint path" 3 "$rc"
run env -u HOSTINGER_API_TOKEN "$BASH_BIN" "$PROBE" --path '/api/vps/v1/virtual-machines/{id}'
expect_rc "probe refuses an unfilled {placeholder}" 64 "$rc"
mkdir -p "$TMP/curlhome"
printf 'verbose\ntrace-ascii = "%s"\n' "$TMP/curlhome/trace.txt" > "$TMP/curlhome/.curlrc"
run env HOME="$TMP/curlhome" CURL_HOME="$TMP/curlhome" HOSTINGER_API_URL=https://127.0.0.1:9 HOSTINGER_API_TOKEN="$FAKE" \
  "$BASH_BIN" "$PROBE" --endpoint domains --max-time 5
expect_rc "probe curl error with a hostile ~/.curlrc" 1 "$rc"
if [[ -e "$TMP/curlhome/trace.txt" ]]; then bad "probe ignores ~/.curlrc (curl -q): trace file was written"
else ok "probe ignores ~/.curlrc (curl -q)"; fi
expect_not_in "probe hostile curlrc never echoes the token" "FAKE_SELFTEST" "$out"
expect_not_in "probe never echoes curl stderr" "Failed to connect" "$out"
expect_not_in "probe never echoes curl verbose output" "Trying 127.0.0.1" "$out"
if command -v jq >/dev/null 2>&1; then
  eval "$(sed -n '/^err_message() {/,/^}/p' "$PROBE")"
  printf '{"message":"bad\\u001b[31mred\\u0007\\nline2 %s","correlation_id":"c1"}' "$(printf 'x%.0s' $(seq 1 300))" > "$TMP/errbody.json"
  em="$(err_message "$TMP/errbody.json")"
  if [[ "$em" == *$'\033'* || "$em" == *$'\a'* || "$em" == *$'\n'* ]]; then bad "probe error message strips control characters"
  else ok "probe error message strips control characters"; fi
  if [[ ${#em} -le 200 ]]; then ok "probe error message capped at 200 bytes (${#em})"; else bad "probe error message is ${#em} bytes"; fi
else
  ok "probe error-message escape test skipped (jq not installed; the probe then prints no message)"
fi

echo "== regressions: doctor (review M2/M3/L1/L2)"
run env HOSTINGER_DOCTOR_TIMEOUT=0 "$BASH_BIN" "$DOCTOR"
expect_rc "doctor refuses HOSTINGER_DOCTOR_TIMEOUT=0" 64 "$rc"
run env HOSTINGER_DOCTOR_TIMEOUT=301 "$BASH_BIN" "$DOCTOR"
expect_rc "doctor refuses HOSTINGER_DOCTOR_TIMEOUT=301" 64 "$rc"
mkdir -p "$TMP/stub2" "$TMP/home2"
cat > "$TMP/stub2/hostinger" <<EOF
#!/bin/sh
sleep 40 &
echo \$! > "$TMP/grandchild.pid"
wait
EOF
chmod +x "$TMP/stub2/hostinger"
run env -u HAPI_API_TOKEN HOSTINGER_API_TOKEN="$FAKE" HOME="$TMP/home2" PATH="$TMP/stub2:/usr/bin:/bin" \
  HOSTINGER_DOCTOR_TIMEOUT=1 "$BASH_BIN" "$DOCTOR"
expect_rc "doctor with a CLI that forks a grandchild" 4 "$rc"
gpid="$(cat "$TMP/grandchild.pid" 2>/dev/null || echo)"
sleep 1
if [[ -n "$gpid" ]] && kill -0 "$gpid" 2>/dev/null; then bad "doctor timeout kills the whole process group (grandchild $gpid alive)"; kill "$gpid" 2>/dev/null || true
else ok "doctor timeout kills the whole process group"; fi
mkdir -p "$TMP/stub3" "$TMP/home3"
cat > "$TMP/stub3/hostinger" <<EOF
#!/bin/sh
case "\$1" in
  version) echo "hostinger version 9.5.1" ;;
  auth) touch "$TMP/auth-called"
    echo "API token: ****abcd (from HOSTINGER_API_TOKEN, used for all requests)"
    echo "OAuth sign-in: signed in (user@example.com)"
    echo "Logged in as selftest-account-9876" ;;
esac
EOF
chmod +x "$TMP/stub3/hostinger"
run env -u HAPI_API_TOKEN HOSTINGER_API_TOKEN="$FAKE" HOME="$TMP/home3" PATH="$TMP/stub3:/usr/bin:/bin" "$BASH_BIN" "$DOCTOR"
expect_rc "doctor with a working stub CLI" 0 "$rc"
expect_in "doctor keeps auth-status labels" "API token: [redacted]" "$out"
expect_not_in "doctor redacts short masked token suffix" "abcd" "$out"
expect_not_in "doctor redacts account e-mail" "user@example.com" "$out"
expect_not_in "doctor redacts account name" "selftest-account-9876" "$out"
rm -f "$TMP/auth-called"
run env -u HOSTINGER_API_TOKEN -u HAPI_API_TOKEN API_TOKEN="$FAKE" HOME="$TMP/home3" PATH="$TMP/stub3:/usr/bin:/bin" "$BASH_BIN" "$DOCTOR"
expect_rc "doctor: MCP-only API_TOKEN is not a CLI credential" 3 "$rc"
expect_in "doctor warns about API_TOKEN" "API_TOKEN is set" "$out"
if [[ -e "$TMP/auth-called" ]]; then bad "doctor: no auth status call with API_TOKEN only"; else ok "doctor: no auth status call with API_TOKEN only"; fi
mkdir -p "$TMP/home3/.config/hostinger/api-cli"
printf '{"access_token":"x","expiry":"2001-01-01T00:00:00Z"}' > "$TMP/home3/.config/hostinger/api-cli/credentials.json"
chmod 600 "$TMP/home3/.config/hostinger/api-cli/credentials.json"
run env -u HOSTINGER_API_TOKEN -u HAPI_API_TOKEN -u API_TOKEN HOME="$TMP/home3" PATH="$TMP/stub3:/usr/bin:/bin" "$BASH_BIN" "$DOCTOR"
expect_rc "doctor: expired OAuth file is not a credential" 3 "$rc"
if [[ -e "$TMP/auth-called" ]]; then bad "doctor: no auth status call with an expired OAuth file"; else ok "doctor: no auth status call with an expired OAuth file"; fi
printf '{"access_token":"x","expiry":"2999-01-01T00:00:00Z"}' > "$TMP/home3/.config/hostinger/api-cli/credentials.json"
run env -u HOSTINGER_API_TOKEN -u HAPI_API_TOKEN -u API_TOKEN HOME="$TMP/home3" PATH="$TMP/stub3:/usr/bin:/bin" "$BASH_BIN" "$DOCTOR"
expect_rc "doctor: unexpired OAuth file counts" 0 "$rc"
if [[ -e "$TMP/auth-called" ]]; then ok "doctor: auth status called with an unexpired OAuth file"; else bad "doctor: auth status not called with an unexpired OAuth file"; fi

echo
echo "PASS: $pass  FAIL: $fail"
[[ $fail -eq 0 ]]
