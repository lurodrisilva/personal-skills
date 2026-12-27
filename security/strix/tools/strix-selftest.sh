#!/usr/bin/env bash
# strix-selftest.sh — offline self-test for the tools in this directory.
#
# Uses fixtures in a temporary directory. It needs no Strix, Docker, network or
# API key, and writes nothing outside that directory.
#
# Usage:  strix-selftest.sh
# Exit:   0 all checks passed · 1 at least one failed
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
guard="${here}/strix_guard.py"
server="${here}/strix_mcp_server.py"
export PYTHONDONTWRITEBYTECODE=1
tmp="$(mktemp -d)"
export STRIX_GUARD_ROOT="${tmp}"
trap 'rm -rf "${tmp}"' EXIT
fails=0

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { # name, wanted exit, command…
  local name="$1" want="$2" got=0
  shift 2
  "$@" >"${tmp}/out" 2>"${tmp}/err" || got=$?
  if [[ "${got}" -eq "${want}" ]]; then pass "${name}"; else fail "${name} (exit ${got}, wanted ${want})"; fi
}
expect() { if grep -q -- "$2" "${tmp}/out"; then pass "$1"; else fail "$1"; fi; }
refuse() { if grep -q -- "$2" "${tmp}/out" "${tmp}/err"; then fail "$1"; else pass "$1"; fi; }
g() { python3 "${guard}" "$@"; }

python3 - "${tmp}" <<'PY'
import copy, datetime as dt, json, sys
from pathlib import Path

tmp = Path(sys.argv[1])

def put(rel, data):
    p = tmp / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(data if isinstance(data, str) else json.dumps(data))

def run(name, status="completed", cost=1.0, coverage=True, vulns=None, entries=1):
    put(f"runs/{name}/run.json", {"run_id": name, "run_name": name, "status": status,
        "targets_info": [], "llm_usage": {"cost": cost}})
    if coverage is not None:
        put(f"runs/{name}/coverage.json", {"schema_version": 1,
            "completeness": {"complete": coverage, "scan_status": status, "caveats": []},
            "summary": {"gaps": 0}, "gaps": [],
            "entries": [{"surface": "/login", "risk_area": "auth", "outcome": "no_issue_found"}] * entries})
    if vulns is not None:
        put(f"runs/{name}/vulnerabilities.json", vulns)

def vuln(i, sev):
    return {"id": f"vuln-{i}", "title": f"Finding {i}", "severity": sev, "target": "https://t.example",
            "endpoint": "/x", "method": "GET", "evidence": "EVIDENCE_BODY",
            "poc_script_code": "POC_BODY", "code_locations": []}

run("clean")
run("low", vulns=[vuln(1, "low")])
run("mixed", vulns=[vuln(1, "low"), vuln(2, "critical")])
run("stopped", status="stopped")
run("nocov", coverage=None)
run("partial", coverage=False)
run("empty", entries=0)
run("nearbudget", cost=9.0)
run("lostjson")
put("runs/lostjson/vulnerabilities/vuln-1.md", "# x")
run("stoppedcrit", status="stopped", vulns=[vuln(1, "critical")])
put("runs/broken/run.json", "{not json SECRET_MARKER")

today = dt.date.today()
brief = {"authorization": {"owner": "Example Ltd", "authorizedBy": "A. Signer", "reference": "SOW-1",
            "validFrom": str(today - dt.timedelta(days=1)), "validUntil": str(today + dt.timedelta(days=1)),
            "productionApproved": False},
         "environment": "staging", "inScopeHosts": ["staging.example.com"], "outOfScopeHosts": ["www.example.com"],
         "targets": [{"type": "url", "value": "https://staging.example.com"}],
         "scanMode": "quick", "maxBudgetUsd": 5,
         "rules": {"destructiveAllowed": False, "outOfBandAllowed": False}}

def variant(name, edit):
    b = copy.deepcopy(brief); edit(b); put(f"brief/{name}.json", b)

variant("good", lambda b: None)
variant("noauth", lambda b: b["authorization"].update(reference="<ticket>"))
variant("expired", lambda b: b["authorization"].update(validFrom="2020-01-01", validUntil="2020-01-02"))
variant("outside", lambda b: b.update(targets=[{"type": "url", "value": "https://other.example.org"}]))
variant("excluded", lambda b: b.update(inScopeHosts=["*.example.com"], targets=[{"type": "url", "value": "https://www.example.com"}]))
variant("dirty", lambda b: b.update(targets=[{"type": "local", "value": "./app"}]))
variant("prod", lambda b: b.update(environment="production"))
variant("nobudget", lambda b: b.pop("maxBudgetUsd"))
variant("tld", lambda b: b.update(inScopeHosts=["*.com"]))
variant("creds", lambda b: b.update(targets=[{"type": "url", "value": "https://u:HUNTER2@staging.example.com"}]))

ok = {"name": "docs", "url": "https://mcp.example.com/mcp", "allowed_tools": ["search"]}
put("mcp/good.json", [ok])
put("mcp/notlist.json", {"mcpServers": {}})
put("mcp/dup.json", [ok, ok])
put("mcp/unknown.json", [dict(ok, headers={})])
put("mcp/open.json", [{"name": "docs", "url": "https://mcp.example.com/mcp"}])
put("mcp/http.json", [dict(ok, url="http://mcp.example.com/mcp")])
put("mcp/secret.json", [dict(ok, auth={"kind": "bearer", "token": "SECRET_MARKER_abcdef123456"})])
put("mcp/writes.json", [dict(ok, allowed_tools=["delete_repo"])])

put("cfg/plain.json", {"env": {"STRIX_LLM": "openai/x", "LLM_API_KEY": "SECRET_MARKER_abcdef123456"}})
put("cfg/ref.json", {"env": {"STRIX_LLM": "openai/x", "LLM_API_KEY": "op://vault/item/field"}})

def rpc(i, method, params=None):
    m = {"jsonrpc": "2.0", "method": method}
    if i is not None: m["id"] = i
    if params is not None: m["params"] = params
    return json.dumps(m)

def call(i, name, args):
    return rpc(i, "tools/call", {"name": name, "arguments": args})

R = str(tmp / "runs")
put("rpc.txt", "\n".join([
    rpc(1, "initialize", {"protocolVersion": "2025-06-18"}),
    rpc(None, "notifications/initialized"),
    rpc(2, "tools/list"),
    call(3, "strix_status", {}),
    call(4, "strix_runs", {"root": R}),
    call(5, "strix_findings", {"path": R + "/mixed"}),
    call(6, "strix_gate", {"path": R + "/clean"}),
    call(7, "strix_lint_scope", {"path": str(tmp / "brief/good.json")}),
    call(8, "strix_mcp_lint", {"path": str(tmp / "mcp/open.json")}),
    call(9, "strix_scan_config", {"paths": [str(tmp / "cfg/plain.json")]}),
    call(10, "run_command", {}),
    call(11, "strix_gate", {"path": "--help"}),
    call(12, "strix_gate", {"path": R + "/clean", "maxBudgetUsd": True}),
    '{"jsonrpc":"2.0","id":"\\ud800","method":"ping"}',
    "not json",
]) + "\n")

PY

echo "== syntax"
check "guard compiles" 0 python3 -c 'import ast,sys; [ast.parse(open(p).read()) for p in sys.argv[1:]]' "${guard}" "${server}"
for script in "${here}"/*.sh; do check "$(basename "${script}") parses" 0 bash -n "${script}"; done

echo "== gate"
check "clean run passes" 0 g gate "${tmp}/runs/clean"
check "any finding fails without a threshold" 2 g gate "${tmp}/runs/low"
check "finding below threshold passes" 0 g gate "${tmp}/runs/low" --fail-on high
check "critical trips high" 2 g gate "${tmp}/runs/mixed" --fail-on high
for bad in stopped nocov partial empty lostjson; do
  check "${bad} run is incomplete, not clean" 1 g gate "${tmp}/runs/${bad}"
  expect "${bad} says incomplete" incomplete
done
check "run close to the budget is incomplete" 1 g gate "${tmp}/runs/nearbudget" --max-budget 10
check "same run is fine with a larger budget" 0 g gate "${tmp}/runs/nearbudget" --max-budget 100
check "findings win over incomplete" 2 g gate "${tmp}/runs/stoppedcrit" --fail-on high
check "corrupt run is an error" 1 g gate "${tmp}/runs/broken"
refuse "corrupt input is not echoed" SECRET_MARKER

echo "== runs and summarize"
check "runs lists the directory" 0 g runs "${tmp}/runs"
expect "runs shows a run" stoppedcrit
check "summarize" 0 g summarize "${tmp}/runs/mixed" --severity high
expect "summarize shows the critical one" vuln-2
expect "summarize marks output untrusted" untrusted
refuse "no evidence body" EVIDENCE_BODY
refuse "no PoC body" POC_BODY

echo "== lint-scope"
check "good brief" 0 g lint-scope "${tmp}/brief/good.json"
for bad in noauth expired outside excluded dirty prod nobudget tld creds; do
  check "${bad} brief is refused" 2 g lint-scope "${tmp}/brief/${bad}.json"
done
refuse "URL credential is not echoed" HUNTER2
check "shipped example is refused until filled in" 2 env STRIX_GUARD_ROOT="${here}" python3 "${guard}" lint-scope "${here}/engagement-brief.example.json"

echo "== mcp-lint"
check "good MCP list" 0 g mcp-lint "${tmp}/mcp/good.json"
check "shipped MCP example" 0 env STRIX_GUARD_ROOT="${here}" python3 "${guard}" mcp-lint "${here}/mcp-servers.example.json"
check "a file that is not a list is an error" 1 g mcp-lint "${tmp}/mcp/notlist.json"
for bad in dup unknown open http secret; do
  check "${bad} MCP list is refused" 2 g mcp-lint "${tmp}/mcp/${bad}.json"
done
refuse "MCP token is not echoed" SECRET_MARKER
check "write-like tool is a warning" 0 g mcp-lint "${tmp}/mcp/writes.json"
expect "warning names the problem" "look like writes"

echo "== scan-config"
check "plaintext key found" 3 g scan-config "${tmp}/cfg/plain.json"
expect "key name shown" LLM_API_KEY
refuse "key value never shown" SECRET_MARKER
check "secret reference accepted" 0 g scan-config "${tmp}/cfg/ref.json"

echo "== path confinement"
mkdir "${tmp}/jail"
check "path outside the root is refused" 1 env STRIX_GUARD_ROOT="${tmp}/jail" python3 "${guard}" gate "${tmp}/runs/clean"
check "path inside the root is accepted" 0 env STRIX_GUARD_ROOT="${tmp}/runs" python3 "${guard}" gate "${tmp}/runs/clean"
ln -s "${tmp}/runs/clean" "${tmp}/jail/link"
check "symlink out of the root is refused" 1 env STRIX_GUARD_ROOT="${tmp}/jail" python3 "${guard}" gate "${tmp}/jail/link"
mkdir -p "${tmp}/home/.strix"
cp -R "${tmp}/runs/clean" "${tmp}/home/.strix/clean"
unrooted() { (cd "$1" && shift && env -u STRIX_GUARD_ROOT HOME="${tmp}/home" python3 "${guard}" "$@"); }
check "default: outside the current directory is refused" 1 unrooted "${tmp}/jail" gate "${tmp}/runs/clean"
check "default: the current directory is readable" 0 unrooted "${tmp}/runs" gate clean
check "default: ~/.strix is readable" 0 unrooted "${tmp}/jail" gate "${tmp}/home/.strix/clean"
check "default: a current directory of / does not count" 1 unrooted / gate "${tmp}/runs/clean"
check "explicit opt-out" 0 env STRIX_GUARD_ROOT=/ python3 "${guard}" gate "${tmp}/runs/clean"

echo "== MCP server"
check "server answers and exits" 0 bash -c 'python3 "$1" <"$2"' _ "${server}" "${tmp}/rpc.txt"
refuse "server leaks no secret" SECRET_MARKER
refuse "server leaks no evidence" EVIDENCE_BODY
refuse "server leaks no PoC" POC_BODY
cp "${tmp}/out" "${tmp}/replies"
check "replies are what we expect" 0 python3 - "${tmp}/replies" <<'PY'
import json, sys
msgs = [json.loads(line) for line in open(sys.argv[1])]
by = {m["id"]: m for m in msgs if isinstance(m.get("id"), int)}
assert set(by) == set(range(1, 13)), sorted(by)
tools = {t["name"]: t for t in by[2]["result"]["tools"]}
assert set(tools) == {"strix_status", "strix_runs", "strix_findings", "strix_gate",
                      "strix_lint_scope", "strix_mcp_lint", "strix_scan_config"}
assert all(t["annotations"]["readOnlyHint"] is True for t in tools.values())
for i in range(3, 10):
    assert not by[i]["result"].get("isError"), by[i]
for i in (10, 11, 12):
    assert by[i]["result"].get("isError") is True, by[i]
assert "incomplete" in json.dumps(by[6]) and "pass" in json.dumps(by[6])
assert any(m.get("error", {}).get("code") == -32700 for m in msgs)
PY

echo "== review regressions: fixtures"
python3 - "${tmp}" <<'PY'
import datetime as dt
import json
import sys
from pathlib import Path

tmp = Path(sys.argv[1])
runs, briefs, mcp = tmp / "rx-runs", tmp / "rx-briefs", tmp / "rx-mcp"
for folder in (runs, briefs, mcp):
    folder.mkdir()

ENTRY = [{"surface": "/login", "risk_area": "auth", "outcome": "no_issue_found"}]


def run(name, findings=None, cost=1.0, entries=ENTRY, md=0):
    path = runs / name
    path.mkdir()
    (path / "run.json").write_text(json.dumps({
        "run_id": name, "run_name": name, "status": "completed",
        "targets_info": [], "llm_usage": {"cost": cost}}))
    (path / "coverage.json").write_text(json.dumps({
        "schema_version": 1, "completeness": {"complete": True, "scan_status": "completed", "caveats": []},
        "summary": {"gaps": 0}, "gaps": [], "entries": entries}))
    if findings is not None:
        (path / "vulnerabilities.json").write_text(json.dumps(findings))
    if md:
        (path / "vulnerabilities").mkdir()
        for i in range(md):
            (path / "vulnerabilities" / f"v{i}.md").write_text("finding")
    return path


run("ok", [])
run("absent")
run("lostmd", [], md=1)
(run("dirjson") / "vulnerabilities.json").mkdir()
(run("deadlink") / "vulnerabilities.json").symlink_to("nowhere.json")
run("negcost", [], cost=-5)
run("strentries", [], entries="x")
run("oddsev", [{"id": "v1", "title": "t", "severity": "\u001b[31mRAWSEV\u202e"}])
run("leaky", [{"id": "v1", "title": "see https://user:hunter2@h.example.com/", "severity": "low",
               "target": "https://user:hunter2@h.example.com/?token=SECRETVAL",
               "endpoint": "/x?api_key=SECRETVAL"}])
(run("bigint") / "run.json").write_text('{"status": "completed", "llm_usage": {"cost": ' + "9" * 6000 + "}}")

day = dt.timedelta(days=1)
today = dt.datetime.now(dt.timezone.utc).date()


def brief(name, targets=None, **over):
    data = {
        "authorization": {"owner": "Example", "authorizedBy": "A. Person", "reference": "SEC-1",
                          "validFrom": str(today - day), "validUntil": str(today + day),
                          "productionApproved": False},
        "environment": "staging", "inScopeHosts": ["staging.example.com"],
        "outOfScopeHosts": ["www.example.com"],
        "targets": targets or [{"type": "url", "value": "https://staging.example.com"}],
        "scanMode": "quick", "maxBudgetUsd": 5,
        "rules": {"destructiveAllowed": False, "outOfBandAllowed": False}}
    data.update(over)
    (briefs / f"{name}.json").write_text(json.dumps(data))


def one(kind, value, **extra):
    return [{"type": kind, "value": value, **extra}]


WIDE = ["*.example.com"]
API = ["https://staging.example.com/v1"]
brief("ok-url")
brief("ok-repo", one("repo", "https://github.com/example/app.git"))
brief("ok-githost", one("repo", "git@git.example.com:team/app.git"), gitHosts=["git.example.com"])
brief("ok-spec", one("api-spec", "./openapi.yaml", baseUrls=API))
brief("ok-budget", maxBudgetUsd=1e9)
brief("bad-repohost", one("repo", "https://victim.example.org/app"))
brief("bad-repoexcluded", one("repo", "https://www.example.com/app"), gitHosts=["www.example.com"])
brief("bad-spechost", one("api-spec", "https://victim.example.org/openapi.json", baseUrls=API))
brief("bad-specnobase", one("api-spec", "./openapi.yaml"))
brief("bad-specbase", one("api-spec", "./openapi.yaml", baseUrls=["https://victim.example.org"]))
brief("bad-exclurl", inScopeHosts=WIDE, outOfScopeHosts=["https://admin.example.com"])
brief("bad-exclspace", inScopeHosts=WIDE, outOfScopeHosts=[" admin.example.com"])
brief("bad-exclport", one("host", "admin.example.com"), inScopeHosts=WIDE,
      outOfScopeHosts=["admin.example.com:443"])
brief("bad-suffix", one("url", "https://a.co.uk"), inScopeHosts=["*.co.uk"])
brief("bad-token", one("url", "https://staging.example.com/?token=abcdef123456"))
brief("bad-gittoken", one("repo", "ghp_abcdefghijklmnopqrstuvwxyz0123456789@github.com:team/app.git"))
brief("bad-typelist", one(["url"], "https://staging.example.com"))
brief("bad-envlist", environment=["staging"])
for n, v in enumerate(["https://evil.com", "https://www.example.com", "evil.com", "10.0.0.5", "evil.com/x", " evil.com"]):
    brief(f"bad-local{n}", [{"type": "local", "value": v, "committed": True}])
for n, v in enumerate(["evil.com", "www.example.com", "10.0.0.5", " evil.com/x"]):
    brief(f"bad-repo{n}", [{"type": "repo", "value": v}])
brief("bad-specbare", [{"type": "api-spec", "value": "evil.com", "baseUrls": API}])
for n, v in enumerate(["admin.example.com\n", "admin.example.com:99999", "admin.example.com:0"]):
    brief(f"bad-exclusion{n}", outOfScopeHosts=[v])
brief("bad-longkey", [{"type": "url", "value": "https://staging.example.com/?key=abcdefghij0123456789"}])
brief("ok-paths", [{"type": "local", "value": "./my.app", "committed": True}, {"type": "repo", "value": "./repo.v2"}])
brief("ok-azure", [{"type": "repo", "value": "https://org@dev.azure.com/org/p/_git/r"}])
brief("ok-code", [{"type": "url", "value": "https://staging.example.com/?code=US&key=name"}])
brief("ok-underscore", outOfScopeHosts=["my_host.example.com:8443"])
for n, v in enumerate(["https://github.com", "https://github.com/o", "https://github.com/o/r?tab=x", "https://github.com/o/r",
                       "https://github.com/o/r.git#x", "github.com/o/r",
                       "https://github.com/o/r;x.git", "https://abcDEF123456ghiJKL78@gitlab.com/o/r.git",
                       "https://0123456789abcdef0123456789abcdef01234567@github.com/o/r.git"]):
    brief(f"bad-clone{n}", [{"type": "repo", "value": v}])
for n, v in enumerate(["https://github.com/o/r.git", "git@github.com:o/r.git", "https://org@git.example.com/o/r.git",
                       "https://contoso-engineering-2024@dev.azure.com/org/p/_git/r",
                       "https://github.com/o/r.git/", "org-1@github.com:o/r.git"]):
    brief(f"ok-clone{n}", [{"type": "repo", "value": v}], gitHosts=["git.example.com"])


def server(name, **entry):
    (mcp / f"{name}.json").write_text(json.dumps([{"name": "docs", **entry}]))


WEB = {"transport": "http", "url": "https://m.example.com/mcp"}
server("ok-ref", **WEB, auth={"kind": "bearer", "token": "${DOCS_TOKEN}"}, allowed_tools=["search"])
server("bad-header", transport="stdio", command="npx",
       args=["--header", "Authorization: Bearer abcdefghijkl123"], allowed_tools=["search"])
server("bad-query", transport="http", url="https://m.example.com/mcp?api_key=abcdef123456",
       allowed_tools=["search"])
server("bad-userinfo", transport="http", url="https://ghp_abcdefghijklmnop@m.example.com",
       allowed_tools=["search"])
server("bad-lowerref", **WEB, auth={"kind": "bearer", "token": "$ecretpass"}, allowed_tools=["search"])
server("warn-empty", **WEB, allowed_tools=[])
server("warn-star", **WEB, allowed_tools=["*"])
for n, a in enumerate([["-e", "GITHUB_TOKEN=plainvalue123"], ["API_KEY=plainvalue123"], ["DB_PASSWORD=plainvalue123"],
                       ["--env=GITHUB_TOKEN=plainvalue123"], ["-u", "user:plainvalue123"]]):
    server(f"bad-arg{n}", transport="stdio", command="docker", args=a, allowed_tools=["read"])
server("bad-notes", **WEB, allowed_tools=["read"], notes="send Authorization: Bearer plainvalue123")
server("ok-args", transport="stdio", command="docker", allowed_tools=["read"],
       args=["run", "-u", "1000:1000", "-e", "GITHUB_TOKEN=${GITHUB_TOKEN}", "MODE=fast"])
server("ok-notes", **WEB, allowed_tools=["read"], notes="uses basic authentication")
server("ok-notes2", **WEB, allowed_tools=["read"], notes="Token: rotated by owner after test")
for n, a in enumerate([["--user=user:plainvalue123"], ["-c", "export GITHUB_TOKEN=plainvalue123; npx x"],
                       ["-u", "admin:admin"], ["--user=admin:admin"],
                       ["-c", 'GITHUB_TOKEN="$GITHUB_TOKEN" npx x --api-key=plainvalue123']]):
    server(f"bad-shell{n}", transport="stdio", command="sh", args=a, allowed_tools=["read"])
server("bad-tokenizers", transport="stdio", command="npx", args=["x"], allowed_tools=["read"],
       env={"TOKENIZERS_API_KEY": "hunter2"})
server("ok-quoted", transport="stdio", command="sh", args=["-c", 'GITHUB_TOKEN="$GITHUB_TOKEN" npx x'], allowed_tools=["read"])
server("bad-notes2", **WEB, allowed_tools=["read"], notes="send Authorization: Bearer abcdefghijklmnopqrs")
server("ok-args2", transport="stdio", command="docker", allowed_tools=["read"],
       args=["-e", "GITHUB_TOKEN_FILE=/run/secrets/t", "-e", "TOKENIZERS_PARALLELISM=false", "-u", "node:node",
             "--token-file", "/run/secrets/t", "-c", "export GITHUB_TOKEN=$GITHUB_TOKEN; npx x"])

call = lambda i, name, args: json.dumps(
    {"jsonrpc": "2.0", "id": i, "method": "tools/call", "params": {"name": name, "arguments": args}})
(tmp / "rx-rpc").write_text("\n".join([
    "[" * 200000,
    '{"jsonrpc": "2.0", "id": ' + "9" * 6000 + ', "method": "ping"}',
    json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": ["x"]}}),
    call(2, "strix_gate", {"run": str(runs / "ok"), "surprise": 1}),
    call(3, "strix_gate", ["x"]),
    json.dumps({"jsonrpc": "2.0", "id": 4, "method": "tools/list"}),
]) + "\n")
PY

echo "== review regressions: gate and summarize"
check "clean run with an empty list passes" 0 g gate "${tmp}/rx-runs/ok" --fail-on high --max-budget 5
check "clean run without a findings file passes" 0 g gate "${tmp}/rx-runs/absent" --fail-on high --max-budget 5
for bad in lostmd dirjson deadlink negcost strentries bigint; do
  check "gate refuses run: ${bad}" 1 g gate "${tmp}/rx-runs/${bad}" --fail-on high --max-budget 5
done
for bad in inf nan -1; do
  check "gate refuses budget ${bad}" 1 g gate "${tmp}/rx-runs/ok" "--max-budget=${bad}"
done
check "unknown severity still blocks" 2 g gate "${tmp}/rx-runs/oddsev" --fail-on critical --max-budget 5
refuse "raw severity is not echoed" "RAWSEV"
check "summarize reads a leaky run" 0 g summarize "${tmp}/rx-runs/leaky"
refuse "URL password is redacted" "hunter2"
refuse "query secret is redacted" "SECRETVAL"

cp -R "${tmp}/rx-runs/lostmd" "${tmp}/rx-runs/locked"
chmod 000 "${tmp}/rx-runs/locked/vulnerabilities"
if [ "$(id -u)" -ne 0 ]; then
  check "unreadable findings folder is incomplete" 1 g gate "${tmp}/rx-runs/locked"
fi
chmod 700 "${tmp}/rx-runs/locked/vulnerabilities"
check "secret shapes are redacted" 0 python3 - "$(dirname "${server}")" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import strix_guard as g
for text in ("password=SECRETVAL accepted", "Cookie: session=SECRETVAL", "X-Api-Key: SECRETVAL",
             '{"api_key":"SECRETVAL"}', "admin:SECRETVAL@host", "Authorization: Digest SECRETVAL",
             "jwt eyJhbGciOiJI.SECRETVAL.abc", "ghp_abcdefghij\u200bklmnopqrstSECRETVAL"):
    assert "SECRETVAL" not in g._safe(text), text
assert g._safe("SQL injection in /login") == "SQL injection in /login"
url = "https://admin:SECRETVAL@h.example.com"
for pad in (" ", "\u200b", "x"):
    for size in (2000, 20000):
        for back in range(8, 30):
            assert "SECRETVAL" not in g._safe(pad * (size - back) + url, 30000), (pad, size, back)
assert g._safe("open http://localhost:8080") == "open http://localhost:8080"
import time
start = time.monotonic()
for text in ("a" * 200000, "?" * 200000, "a:" * 100000, "a://" * 50000, "token" * 40000,
             "--" + "token" * 40000 + "!", "token=" * 30000, "bearer " * 30000):
    g._safe(text)
    g._walk({"title": text}, "", [])
    g._doubtful({"title": text})
took = time.monotonic() - start
assert took < 10, f"long strings took {took:.1f}s"
PY

echo "== review regressions: lint-scope"
for good in "${tmp}"/rx-briefs/ok-*.json; do
  check "brief accepted: $(basename "${good}" .json)" 0 g lint-scope "${good}"
done
for bad in "${tmp}"/rx-briefs/bad-*.json; do
  check "brief refused: $(basename "${bad}" .json)" 2 g lint-scope "${bad}"
done
check "huge budget is accepted with a warning" 0 g lint-scope "${tmp}/rx-briefs/ok-budget.json"
expect "huge budget warning" "confirm the amount"

echo "== review regressions: mcp-lint"
for good in "${tmp}"/rx-mcp/ok-*.json; do
  check "accepted: $(basename "${good}" .json)" 0 g mcp-lint "${good}"
done
for bad in "${tmp}"/rx-mcp/bad-*.json; do
  check "MCP list refused: $(basename "${bad}" .json)" 2 g mcp-lint "${bad}"
  refuse "secret not echoed: $(basename "${bad}" .json)" "plainvalue123|abcdefghijkl123|abcdef123456|ghp_abcdefghijklmnop|ecretpass"
done
check "empty allowed_tools is a warning" 0 g mcp-lint "${tmp}/rx-mcp/warn-empty.json"
expect "empty allowed_tools is explained" "exposes nothing"
check "wildcard allowed_tools is a warning" 0 g mcp-lint "${tmp}/rx-mcp/warn-star.json"
expect "wildcard allowed_tools is explained" "matches nothing"

echo "== review regressions: MCP server"
check "server survives hostile input" 0 bash -c 'python3 "$1" < "$2"' _ "${server}" "${tmp}/rx-rpc"
cp "${tmp}/out" "${tmp}/rx-replies"  # check overwrites out
check "hostile input gets the right errors" 0 python3 - "${tmp}/rx-replies" <<'PY'
import json
import sys

replies = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
by = {r["id"]: r for r in replies if r.get("id") is not None}
# Python builds without the integer digit limit parse the huge id and answer it normally.
assert len(replies) == 6
assert {r["error"]["code"] for r in replies if r.get("id") is None} == {-32700}
assert isinstance(by[1]["result"]["protocolVersion"], str)
assert by[2]["error"]["code"] == -32602
assert by[3]["error"]["code"] == -32602
assert len(by[4]["result"]["tools"]) == 7
PY

printf '\377\376\n{"jsonrpc":"2.0","id":7,"method":"ping"}\n' > "${tmp}/rx-bytes"
check "server survives invalid UTF-8" 0 bash -c 'python3 "$1" < "$2"' _ "${server}" "${tmp}/rx-bytes"
expect "server answers after invalid UTF-8" '"id": *7'

echo "== installer check arguments"
check "option-like argument refused" 64 bash "${here}/strix-installer-verify.sh" --run
check "missing trusted copy refused" 64 bash "${here}/strix-installer-verify.sh" "${tmp}/none.sh"

echo
if [[ "${fails}" -gt 0 ]]; then echo "SELFTEST FAILED: ${fails}"; exit 1; fi
echo "SELFTEST PASSED"
