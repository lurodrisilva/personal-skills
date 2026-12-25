#!/usr/bin/env bash
# openhack-selftest.sh — offline self-test of this skill's tools.
#
# Uses synthetic fixtures in a temporary directory. It needs no OpenHack install,
# no network, no Docker and no credentials; it never starts a scan or a pentest.
# Review this script before running it.
#
# Usage: openhack-selftest.sh
# Exit:  0 all checks passed (prints SELFTEST PASSED) · 1 a check failed
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
guard="${here}/openhack_guard.py"
server="${here}/openhack_mcp_server.py"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
export OPENHACK_GUARD_ROOT="${tmp}"
fails=0

check() { # check <name> <expected-exit> <command...>
  local name="$1" want="$2" got=0
  shift 2
  "$@" >"${tmp}/out" 2>"${tmp}/err" || got=$?
  if [[ "${got}" -eq "${want}" ]]; then
    echo "  ok   ${name}"
  else
    echo "  FAIL ${name} (exit ${got}, wanted ${want})"
    fails=$((fails + 1))
  fi
}
expect() { # expect <name> <pattern>   (against the last command's stdout)
  if grep -q -- "$2" "${tmp}/out"; then
    echo "  ok   $1"
  else
    echo "  FAIL $1 (pattern not found: $2)"
    fails=$((fails + 1))
  fi
}
refuse() { # refuse <name> <pattern>   (pattern must NOT appear in stdout or stderr)
  if grep -q -- "$2" "${tmp}/out" "${tmp}/err"; then
    echo "  FAIL $1 (leaked: pattern present)"
    fails=$((fails + 1))
  else
    echo "  ok   $1"
  fi
}

python3 - "${tmp}" <<'PY'
import json, pathlib, sys
d = pathlib.Path(sys.argv[1])
finding = lambda i, sev, val, status="open": {
    "id": i, "key": f"s1:{i}", "scanId": "s1", "severity": sev, "validation": val,
    "status": status, "file": "src/app.ts", "line": 7, "title": f"finding {i}",
    "poc": {"status": "written" if val == "validated" else "none"}}
(d / "report.json").write_text(json.dumps({
    "scan": {"id": "s1", "state": "partial"},
    "findings": [finding("a", "high", "validated"), finding("b", "critical", "uncertain"),
                 finding("c", "critical", "validated", "dismissed"), finding("d", "low", "validated")]}))
done = {"scan": {"id": "s1", "state": "complete"},
        "findings": [finding("a", "high", "validated"), finding("b", "critical", "uncertain")]}
(d / "complete.json").write_text(json.dumps(done))
(d / "empty.json").write_text("{}")
(d / "failed.json").write_text(json.dumps({"state": "failed", "findings": []}))
(d / "bare.json").write_text(json.dumps({"id": "s1", "state": "complete", "findings": [
    {"id": "a", "severity": "high", "validation": "validated"}]}))
(d / "weird.json").write_text(json.dumps({"findings": [
    {"severity": ["high"], "validation": "validated"}]}))
(d / "mcp-list.json").write_text(json.dumps({"mcpServers": {"x": {"args": [
    "--api-key", "sk-ant-selftestListKeyValue0000000"]}}}))
(d / "rpc-surrogate.txt").write_text(
    '{"jsonrpc":"2.0","id":"\\ud800","method":"tools/list"}\n')
ok = {"targetUrl": "https://staging.example.com/app", "scope": ["*.example.com"],
      "authorization": {"confirmed": True, "authorizedBy": "Owner Name", "reference": "TICKET-1"},
      "rules": {"destructive": False, "maxRequestsPerSecond": 10},
      "budget": {"minutes": 60, "usd": 25}, "poc": "required",
      "credentials": [{"username": "tester", "password": "<typed in the dashboard>"}],
      "headers": [{"name": "Authorization", "value": "op://vault/item/token"}]}
(d / "brief-ok.json").write_text(json.dumps(ok))
(d / "brief-port.json").write_text(json.dumps(dict(
    ok, targetUrl="https://staging.example.com/", scope=["staging.example.com:8443"])))
(d / "brief-badurl.json").write_text(json.dumps(dict(ok, targetUrl="https://[::1/", scope=["host:abc"])))
(d / "brief-template.json").write_text(json.dumps(dict(ok, authorization={
    "confirmed": True, "authorizedBy": "<name and role>", "reference": "<ticket>"})))
bad = dict(ok, scope=["other.example.org"],
           authorization={"confirmed": False, "authorizedBy": ""},
           budget={"minutes": 5, "usd": 5000},
           credentials=[{"username": "tester", "password": "S3cretLiteralValue!"}],
           headers=[{"name": "Cookie", "value": "session=LiteralCookieValue123"}])
(d / "brief-bad.json").write_text(json.dumps(bad))
(d / "mcp-bad.json").write_text(json.dumps({"mcpServers": {"x": {"env": {
    "OPENAI_API_KEY": "sk-selftestLiteralKeyValue000000", "SAFE": "op://vault/item/key"}}}}))
(d / "mcp-ok.json").write_text(json.dumps({"mcpServers": {"openhack": {
    "url": "https://mcp.openhack.com/mcp"}}}))
(d / "credentials.json").write_text(json.dumps({"openai": "sk-selftestMustNeverBeRead00000"}))
(d / "rpc.txt").write_text("\n".join(json.dumps(m) for m in [
    {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}},
    {"jsonrpc": "2.0", "method": "notifications/initialized"},
    {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
    {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {
        "name": "openhack_gate", "arguments": {"failOn": "high", "path": str(d / "report.json")}}},
    {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {
        "name": "openhack_findings", "arguments": {"path": str(d / "credentials.json")}}},
    {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {
        "name": "run_command", "arguments": {"cmd": "id"}}},
]) + "\n")
PY

echo "== syntax =="
check "bash -n doctor"   0 bash -n "${here}/openhack-doctor.sh"
check "bash -n verify"   0 bash -n "${here}/openhack-installer-verify.sh"
check "py_compile"       0 python3 -m py_compile "${guard}" "${server}"

echo "== summarize / gate =="
check  "summarize"                    0 python3 "${guard}" summarize "${tmp}/report.json"
expect "partial scan is flagged"        "not proof of a clean codebase"
check  "gate high trips"              2 python3 "${guard}" gate "${tmp}/report.json" --fail-on high
expect "only open+validated blocks"     '"blocking": 1'
check  "partial scan gives no verdict" 1 python3 "${guard}" gate "${tmp}/report.json" --fail-on critical
check  "gate rejects bad severity"    1 python3 "${guard}" gate "${tmp}/report.json" --fail-on urgent
check  "complete scan passes"         0 python3 "${guard}" gate "${tmp}/complete.json" --fail-on critical
check  "complete scan trips"          2 python3 "${guard}" gate "${tmp}/complete.json" --fail-on high
check  "empty report fails closed"    1 python3 "${guard}" gate "${tmp}/empty.json" --fail-on low
check  "failed scan fails closed"     1 python3 "${guard}" gate "${tmp}/failed.json" --fail-on low
check  "bare findings still block"    2 python3 "${guard}" gate "${tmp}/bare.json" --fail-on high --scan-id s1
printf '[{"scanId":"s1","severity":"high","validation":"validated","status":"open"}]' > "${tmp}/flat.json"
check  "flat list, matching id blocks" 2 python3 "${guard}" gate "${tmp}/flat.json" --fail-on high --scan-id s1
check  "flat list, unknown id refused" 1 python3 "${guard}" gate "${tmp}/flat.json" --fail-on high --scan-id nope
check  "unknown id in a report"       1 python3 "${guard}" gate "${tmp}/complete.json" --fail-on high --scan-id nope
printf '[]' > "${tmp}/empty.json"
check  "empty list cannot prove an id" 1 python3 "${guard}" gate "${tmp}/empty.json" --fail-on high --scan-id s1
printf '{"scan":{"id":"s1","state":"complete"},"findings":[]}' > "${tmp}/clean.json"
check  "clean matching scan passes"   0 python3 "${guard}" gate "${tmp}/clean.json" --fail-on high --scan-id s1
check  "odd severity does not crash"  0 python3 "${guard}" summarize "${tmp}/weird.json"

echo "== pentest brief lint =="
check  "good brief passes"            0 python3 "${guard}" lint-pentest "${tmp}/brief-ok.json"
check  "implicit port out of scope"   2 python3 "${guard}" lint-pentest "${tmp}/brief-port.json"
check  "malformed target rejected"    2 python3 "${guard}" lint-pentest "${tmp}/brief-badurl.json"
check  "placeholder approver rejected" 2 python3 "${guard}" lint-pentest "${tmp}/brief-template.json"
check  "shipped template rejected"    2 env OPENHACK_GUARD_ROOT="${here}" python3 "${guard}" lint-pentest "${here}/pentest-brief.example.json"
check  "bad brief fails"              2 python3 "${guard}" lint-pentest "${tmp}/brief-bad.json"
expect "authorization is required"      "authorization.confirmed must be true"
expect "target must be in scope"        "not covered by scope"
expect "literal password rejected"      "credentials\[0\].password holds a literal value"
expect "literal cookie rejected"        "headers\[0\]"
refuse "password value not echoed"      "S3cretLiteralValue"
refuse "cookie value not echoed"        "LiteralCookieValue123"

echo "== config scan =="
check  "plaintext key found"          3 python3 "${guard}" scan-config "${tmp}/mcp-bad.json"
expect "key path reported"              "mcpServers.x.env.OPENAI_API_KEY"
refuse "key value not echoed"           "sk-selftestLiteralKeyValue"
check  "key in an args list found"    3 python3 "${guard}" scan-config "${tmp}/mcp-list.json"
refuse "list key value not echoed"      "sk-ant-selftestListKeyValue"
check  "missing config is an error"   1 python3 "${guard}" scan-config "${tmp}/nope.json"
check  "OAuth config is clean"        0 python3 "${guard}" scan-config "${tmp}/mcp-ok.json"
check  "credentials.json not read"    1 python3 "${guard}" summarize "${tmp}/credentials.json"
refuse "credential value not echoed"    "sk-selftestMustNeverBeRead"
check  "leading-dash path rejected"   1 python3 "${guard}" scan-config -- "-rf"

echo "== path confinement =="
check  "outside root refused"         1 env OPENHACK_GUARD_ROOT="${tmp}/nowhere" \
                                        python3 "${guard}" summarize "${tmp}/report.json"
cp "${tmp}/err" "${tmp}/err-outside"
mkdir -p "${tmp}/cwd"; printf 'not json' > "${tmp}/bad.txt"
check  "missing file refused"         1 python3 "${guard}" summarize "${tmp}/nope.json"
check  "missing reads like outside"   0 cmp "${tmp}/err-outside" <(python3 "${guard}" summarize "${tmp}/nope.json" 2>&1)
check  "non-JSON reads like outside"  0 cmp "${tmp}/err-outside" <(python3 "${guard}" summarize "${tmp}/bad.txt" 2>&1)
cd "${tmp}/cwd"
check  "default: outside cwd refused" 1 env -u OPENHACK_GUARD_ROOT OPENHACK_HOME="${tmp}/none" \
                                        python3 "${guard}" summarize "${tmp}/report.json"
check  "default: home is readable"    0 env -u OPENHACK_GUARD_ROOT OPENHACK_HOME="${tmp}" \
                                        python3 "${guard}" summarize "${tmp}/report.json"
cd "${tmp}"
check  "default: cwd is readable"     0 env -u OPENHACK_GUARD_ROOT OPENHACK_HOME="${tmp}/none" \
                                        python3 "${guard}" summarize report.json
cd /
check  "default: cwd / does not count" 1 env -u OPENHACK_GUARD_ROOT OPENHACK_HOME="${tmp}/none" \
                                        python3 "${guard}" summarize "${tmp}/report.json"
check  "explicit opt-out"             0 env OPENHACK_GUARD_ROOT=/ \
                                        python3 "${guard}" summarize "${tmp}/report.json"

echo "== MCP server =="
check  "stdio round trip"             0 python3 "${server}" < "${tmp}/rpc.txt"
expect "initialize answers"             '"name": "openhack-guard"'
expect "tools are listed"               '"openhack_lint_pentest"'
expect "gate tool works"                'tripped'
expect "unknown tool is an error"       'unknown tool: run_command'
refuse "server never reads credentials" "sk-selftestMustNeverBeRead"
refuse "no scan-starting tool"          '"name": "openhack_scan"[,}]'
refuse "no triage-changing tool"        'openhack_set_status'
check  "surrogate id does not crash"  0 python3 "${server}" < "${tmp}/rpc-surrogate.txt"
expect "surrogate request answered"     '"tools"'

echo
if [[ "${fails}" -eq 0 ]]; then
  echo "SELFTEST PASSED"
  exit 0
fi
echo "SELFTEST FAILED (${fails})"
exit 1
