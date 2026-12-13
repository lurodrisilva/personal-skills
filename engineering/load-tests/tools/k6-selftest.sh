#!/usr/bin/env bash
# k6-selftest.sh — offline self-test for the load-tests skill tools.
#
# Exercises k6_guard.py (lint / summary / compare / render-testrun / usage errors)
# and the k6-guard MCP server (initialize, tools/list, tools/call, error paths)
# against throw-away fixtures. No cluster, no network, no k6 binary needed.
#
# Usage: tools/k6-selftest.sh            exit 0 = all checks passed, 1 = a check failed
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="$HERE/k6_guard.py"
MCP="$HERE/k6_mcp_server.py"
PY="${PYTHON:-python3}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/k6-selftest.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n' "$1"; }
expect_rc() { # name expected_rc actual_rc
  if [[ "$2" == "$3" ]]; then ok "$1 (rc=$3)"; else bad "$1 (want rc=$2, got $3)"; fi
}

# ---------------------------------------------------------------- fixtures
"$PY" - "$TMP" <<'PYEOF'
import json, sys
t = sys.argv[1]
open(f"{t}/good.js", "w").write(
    "import http from 'k6/http';\nimport { check, sleep } from 'k6';\n"
    "export const options = { vus: 2, duration: '10s', thresholds: "
    "{ http_req_failed: ['rate<0.01'], http_req_duration: ['p(95)<500'] } };\n"
    "export default function () {\n"
    "  const res = http.get(`${__ENV.BASE_URL}/items/${1}`, { tags: { name: 'items/:id' } });\n"
    "  check(res, { 'is 200': (r) => r.status === 200 });\n  sleep(1);\n}\n")
open(f"{t}/bad.js", "w").write(
    "import http from 'k6/http';\nconst password = \"hunter22secret\";\n"
    "export const options = { scenarios: { x: { executor: 'externally-controlled' } } };\n"
    "export default function () {\n  const d = open('./data.json');\n"
    "  http.get(`https://x/items/${__VU}`);\n}\n")
base = {"metrics": {
    "http_req_duration": {"type": "trend", "contains": "time",
        "values": {"avg": 100, "med": 90, "p(90)": 150, "p(95)": 200, "p(99)": 300},
        "thresholds": {"p(95)<500": {"ok": True}}},
    "http_req_failed": {"type": "rate", "contains": "default",
        "values": {"rate": 0.001, "passes": 1, "fails": 999},
        "thresholds": {"rate<0.01": {"ok": True}}},
    "http_reqs": {"type": "counter", "contains": "default", "values": {"count": 1000, "rate": 50}},
    "checks": {"type": "rate", "contains": "default", "values": {"rate": 1}}}}
json.dump(base, open(f"{t}/base.json", "w"))
base["metrics"]["http_req_duration"]["values"]["p(95)"] = 600
base["metrics"]["http_req_duration"]["thresholds"]["p(95)<500"]["ok"] = False
base["metrics"]["dropped_iterations"] = {"type": "counter", "values": {"count": 12, "rate": 0.1}}
json.dump(base, open(f"{t}/cand.json", "w"))
open(f"{t}/notsummary.json", "w").write('{"hello": 1}')
PYEOF

run() { set +e; "$PY" "$GUARD" "$@" >"$TMP/out" 2>"$TMP/err"; local rc=$?; set -e; echo "$rc"; }

echo "k6_guard.py"
expect_rc "lint good script"            0  "$(run lint "$TMP/good.js")"
expect_rc "lint bad script"             1  "$(run lint "$TMP/bad.js")"
for rule in hardcoded-secret v2-removed-executor no-thresholds open-outside-init dynamic-url-untagged; do
  if grep -q "\"$rule\"" "$TMP/out"; then ok "lint flags $rule"; else bad "lint flags $rule"; fi
done
# Regression cases from the PR #66 review: open() in setup(), async arrow default export,
# mixed closed/open executors, and a trailing comment that mentions a password.
python3 - "$TMP" <<'JS'
import sys
t = sys.argv[1]
th = "export const options={thresholds:{http_req_failed:['rate<0.01']}};\n"
open(f"{t}/setup_open.js", "w").write("import http from 'k6/http';\nimport { sleep } from 'k6';\n" + th +
    "export function setup(){ return open('./u.json') }\nexport default function(){ http.get('https://x'); sleep(1); }\n")
open(f"{t}/arrow.js", "w").write("import http from 'k6/http';\n" + th + "export default async () => { http.get('https://x'); }\n")
open(f"{t}/mixed.js", "w").write("import http from 'k6/http';\nexport const options={thresholds:{http_req_failed:['rate<0.01']},"
    "scenarios:{a:{executor:'constant-vus',vus:5,duration:'1m'},b:{executor:'constant-arrival-rate',rate:5,"
    "duration:'1m',preAllocatedVUs:5}}};\nexport default function(){ http.get('https://x'); }\n")
open(f"{t}/comment.js", "w").write("import http from 'k6/http';\nimport { sleep } from 'k6';\n" + th +
    "const url = 'https://x/a//b'; // password: 'hunter22'\nexport default function(){ http.get(url); sleep(1); }\n")
JS
lint_has() { # name file rule
  run lint "$2" >/dev/null; if grep -q "\"$3\"" "$TMP/out"; then ok "$1"; else bad "$1"; fi
}
lint_has "lint: open() in setup()"          "$TMP/setup_open.js" open-outside-init
lint_has "lint: async arrow default body"   "$TMP/arrow.js"      no-think-time
lint_has "lint: mixed executors think time" "$TMP/mixed.js"      no-think-time
expect_rc "lint: trailing comment not a secret" 0 "$(run lint "$TMP/comment.js")"
expect_rc "summary passing"             0  "$(run summary "$TMP/base.json")"
expect_rc "summary failing threshold"   1  "$(run summary "$TMP/cand.json")"
if grep -q dropped_iterations "$TMP/out"; then ok "summary warns on dropped_iterations"; else bad "summary warns on dropped_iterations"; fi
expect_rc "summary rejects non-summary" 66 "$(run summary "$TMP/notsummary.json")"
expect_rc "compare identical"           0  "$(run compare "$TMP/base.json" "$TMP/base.json")"
expect_rc "compare regression"          1  "$(run compare "$TMP/base.json" "$TMP/cand.json")"
expect_rc "render-testrun"              0  "$(run render-testrun --name smoke --configmap smoke-js --file test.js --parallelism 2)"
if grep -q '^kind: TestRun' "$TMP/out" && grep -q 'apiVersion: k6.io/v1alpha1' "$TMP/out"; then
  ok "render-testrun emits k6.io/v1alpha1 TestRun"; else bad "render-testrun emits k6.io/v1alpha1 TestRun"; fi
expect_rc "render-testrun bad name"     64 "$(run render-testrun --name Bad_Name --configmap x --file t.js)"
expect_rc "unknown subcommand"          64 "$(run bogus)"
expect_rc "missing input file"          66 "$(run lint "$TMP/nope.js")"

echo "k6_mcp_server.py"
"$PY" - "$MCP" "$TMP" >"$TMP/mcp.out" 2>&1 <<'PYEOF' && ok "MCP protocol round-trip" || { bad "MCP protocol round-trip"; cat "$TMP/mcp.out"; }
import json, subprocess, sys
mcp, t = sys.argv[1], sys.argv[2]
reqs = [
    {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-03-26"}},
    {"jsonrpc": "2.0", "method": "notifications/initialized"},
    {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
    {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "k6_lint_script", "arguments": {"path": f"{t}/bad.js"}}},
    {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "k6_compare_summaries", "arguments": {"baseline": f"{t}/base.json", "candidate": f"{t}/cand.json"}}},
    {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "k6_render_testrun", "arguments": {"name": "smoke", "configmap": "cm", "file": "test.js", "arguments": "--tag testid=smoke"}}},
    {"jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": {"name": "k6_summarize", "arguments": {"path": "--evil"}}},
    {"jsonrpc": "2.0", "id": 7, "method": "tools/call", "params": {"name": "nope", "arguments": {}}},
    {"jsonrpc": "2.0", "id": 8, "method": "bogus/method"},
]
payload = "\n".join(json.dumps(r) for r in reqs) + "\nnot json\n"
out = subprocess.run([sys.executable, mcp], input=payload, capture_output=True, text=True, timeout=30).stdout
resp = {}
for line in out.splitlines():
    m = json.loads(line); resp[m.get("id")] = m
assert resp[1]["result"]["protocolVersion"] == "2025-03-26", resp[1]
assert resp[1]["result"]["serverInfo"]["name"] == "k6-guard"
names = {x["name"] for x in resp[2]["result"]["tools"]}
assert names == {"k6_lint_script", "k6_summarize", "k6_compare_summaries", "k6_render_testrun",
                 "k6_testrun_status", "k6_operator_doctor"}, names
assert all(x["annotations"]["readOnlyHint"] for x in resp[2]["result"]["tools"])
assert json.loads(resp[3]["result"]["content"][0]["text"])["verdict"] == "fail"
assert json.loads(resp[4]["result"]["content"][0]["text"])["verdict"] == "regression"
assert "kind: TestRun" in json.loads(resp[5]["result"]["content"][0]["text"])["yaml"]
assert resp[5]["result"]["isError"] is False and "testid=smoke" in json.loads(resp[5]["result"]["content"][0]["text"])["yaml"]
assert resp[6]["result"]["isError"] is True
assert resp[7]["error"]["code"] == -32602
assert resp[8]["error"]["code"] == -32601
assert resp[None]["error"]["code"] == -32700
print("mcp ok")
PYEOF

echo "k6-operator-doctor.sh"
if bash -n "$HERE/k6-operator-doctor.sh"; then ok "doctor parses (bash -n)"; else bad "doctor parses (bash -n)"; fi
set +e; bash "$HERE/k6-operator-doctor.sh" --bogus >/dev/null 2>&1; rc=$?; set -e
expect_rc "doctor rejects unknown flag" 64 "$rc"

echo
echo "passed: $pass  failed: $fail"
[[ $fail -eq 0 ]]
