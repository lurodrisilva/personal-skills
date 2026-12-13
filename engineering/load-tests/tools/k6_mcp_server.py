#!/usr/bin/env python3
"""k6-guard MCP server — read-only k6 / k6-operator helpers for the `load-tests` skill.

READ-ONLY: no tool generates load, applies a manifest, or mutates a cluster.
  * k6_lint_script / k6_summarize / k6_compare_summaries read local files.
  * k6_render_testrun returns YAML text — applying it is a separate, human-approved step.
  * k6_testrun_status / k6_operator_doctor run `kubectl get` only.
Running a test (`k6 run`, `kubectl apply -f testrun.yaml`) is deliberately NOT exposed:
load against a shared environment is a gated, human-approved action.

Transport: newline-delimited JSON-RPC 2.0 over stdio (MCP), Python 3 stdlib only.

Register (user scope):
  claude mcp add --scope user k6-guard -- python3 /abs/path/engineering/load-tests/tools/k6_mcp_server.py

Environment:
  K6_GUARD_ROOT   optional; when set, every file argument must resolve inside it.

Tools: k6_lint_script, k6_summarize, k6_compare_summaries, k6_render_testrun,
       k6_testrun_status, k6_operator_doctor
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import k6_guard as G  # noqa: E402

PROTOCOL_VERSION = "2025-06-18"
SUPPORTED = {"2024-11-05", "2025-03-26", "2025-06-18"}
SERVER_INFO = {"name": "k6-guard", "version": "1.0.0"}
INSTRUCTIONS = (
    "Read-only helpers for Grafana k6 and the k6-operator. Lint scripts before running them, "
    "summarize/compare handleSummary JSON (JSON.stringify(data)) results, render TestRun YAML for "
    "human review, and read TestRun status. Nothing here starts a load test — running k6 or "
    "applying a TestRun is a separate, human-approved action. For k6 API docs use the official "
    "grafana/mcp-k6 server or Context7 (/grafana/k6-docs)."
)
_RO = {"readOnlyHint": True, "destructiveHint": False, "idempotentHint": True}

TOOLS = [
    {"name": "k6_lint_script",
     "description": "Static checks on a k6 script (.js/.ts): missing thresholds, open() outside init, "
                    "hardcoded secrets, v2-removed executors, untagged dynamic URLs, no think time.",
     "inputSchema": {"type": "object", "properties": {"path": {"type": "string"}},
                     "required": ["path"], "additionalProperties": False}},
    {"name": "k6_summarize",
     "description": "Digest a handleSummary JSON file: threshold pass/fail, key metrics "
                    "(http_req_duration, http_req_failed, checks, dropped_iterations), warnings.",
     "inputSchema": {"type": "object", "properties": {"path": {"type": "string"}},
                     "required": ["path"], "additionalProperties": False}},
    {"name": "k6_compare_summaries",
     "description": "Compare a baseline and a candidate handleSummary JSON; flags p95/p99/avg latency, "
                    "error-rate, throughput and dropped-iteration regressions.",
     "inputSchema": {"type": "object", "properties": {
         "baseline": {"type": "string"}, "candidate": {"type": "string"},
         "tolerance_pct": {"type": "number", "default": 10},
         "rate_tolerance_pp": {"type": "number", "default": 1}},
         "required": ["baseline", "candidate"], "additionalProperties": False}},
    {"name": "k6_render_testrun",
     "description": "Return a k6-operator TestRun (k6.io/v1alpha1) manifest as YAML text for review. "
                    "Does not apply it.",
     "inputSchema": {"type": "object", "properties": {
         "name": {"type": "string"}, "configmap": {"type": "string"}, "file": {"type": "string"},
         "namespace": {"type": "string"}, "parallelism": {"type": "integer", "minimum": 1, "default": 1},
         "image": {"type": "string"}, "arguments": {"type": "string"},
         "separate": {"type": "boolean", "default": False},
         "cleanup": {"type": "boolean", "default": True}},
         "required": ["name", "configmap", "file"], "additionalProperties": False}},
    {"name": "k6_testrun_status",
     "description": "Read a TestRun's stage and its runner pods' exit codes (99 = thresholds failed) "
                    "via kubectl get. Verdict pass/fail/running/error/indeterminate.",
     "inputSchema": {"type": "object", "properties": {
         "name": {"type": "string"}, "namespace": {"type": "string", "default": "default"},
         "context": {"type": "string"}},
         "required": ["name"], "additionalProperties": False}},
    {"name": "k6_operator_doctor",
     "description": "Run the read-only k6-operator-doctor.sh readiness check (tooling, CRDs, controller, "
                    "TestRuns, runner pods).",
     "inputSchema": {"type": "object", "properties": {
         "namespace": {"type": "string", "default": "k6-operator-system"},
         "context": {"type": "string"}}, "additionalProperties": False}},
]
for _t in TOOLS:
    _t["annotations"] = dict(_RO)


class ToolError(Exception):
    pass


def _s(args: dict, key: str, required: bool = False, allow_dash: bool = False) -> str | None:
    val = args.get(key)
    if val is None:
        if required:
            raise ToolError(f"missing required argument: {key}")
        return None
    if not isinstance(val, str) or not val:
        raise ToolError(f"{key} must be a non-empty string")
    if (val.startswith("-") and not allow_dash) or any(c in val for c in "\n\r\0"):
        raise ToolError(f"{key}: value rejected (leading '-' or control characters)")
    return val


def _checked_path(raw: str) -> Path:
    p = Path(raw)
    if not p.is_absolute():
        p = Path.cwd() / p
    p = p.resolve()
    root = os.environ.get("K6_GUARD_ROOT")
    if root:
        base = Path(root).resolve()
        if p != base and base not in p.parents:
            raise ToolError(f"{raw}: outside K6_GUARD_ROOT")
    if not p.is_file():
        raise ToolError(f"{raw}: not a readable file")
    return p


def _summary(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise ToolError(f"{path}: cannot parse JSON ({exc})")
    if not isinstance(data, dict) or not isinstance(data.get("metrics"), dict):
        raise ToolError(f"{path}: no top-level `metrics` — expected handleSummary JSON.stringify(data)")
    return data


def call_tool(name: str, args: dict):
    if name == "k6_lint_script":
        return G.lint_script(_checked_path(_s(args, "path", True)))
    if name == "k6_summarize":
        return G.summarize(_summary(_checked_path(_s(args, "path", True))))
    if name == "k6_compare_summaries":
        b = _summary(_checked_path(_s(args, "baseline", True)))
        c = _summary(_checked_path(_s(args, "candidate", True)))
        return G.compare(b, c, float(args.get("tolerance_pct", 10)), float(args.get("rate_tolerance_pp", 1)))
    if name == "k6_render_testrun":
        par = args.get("parallelism", 1)
        if not isinstance(par, int) or isinstance(par, bool):
            raise ToolError("parallelism must be an integer")
        try:
            yaml = G.render_testrun(_s(args, "name", True), _s(args, "configmap", True),
                                    _s(args, "file", True), _s(args, "namespace"), par,
                                    _s(args, "image"), _s(args, "arguments", allow_dash=True),
                                    bool(args.get("separate", False)), bool(args.get("cleanup", True)))
        except ValueError as exc:
            raise ToolError(str(exc))
        return {"yaml": yaml, "note": "Review, then apply yourself: kubectl apply -f <file>. "
                                      "Not applied by this server."}
    if name == "k6_testrun_status":
        return G.testrun_status(_s(args, "name", True), _s(args, "namespace") or "default",
                                _s(args, "context"))
    if name == "k6_operator_doctor":
        cmd = ["bash", str(HERE / "k6-operator-doctor.sh"), "-n",
               _s(args, "namespace") or "k6-operator-system"]
        ctx = _s(args, "context")
        if ctx:
            cmd += ["--context", ctx]
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
        except subprocess.TimeoutExpired:
            raise ToolError("doctor timed out after 120s")
        return {"exit": proc.returncode, "stdout": proc.stdout, "stderr": proc.stderr}
    raise KeyError(name)


def _result(mid, result):
    return {"jsonrpc": "2.0", "id": mid, "result": result}


def _error(mid, code, message):
    return {"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}}


def handle(msg: dict):
    method, mid = msg.get("method"), msg.get("id")
    if mid is None:  # notification
        return None
    if method == "initialize":
        req = (msg.get("params") or {}).get("protocolVersion")
        return _result(mid, {"protocolVersion": req if req in SUPPORTED else PROTOCOL_VERSION,
                             "capabilities": {"tools": {}}, "serverInfo": SERVER_INFO,
                             "instructions": INSTRUCTIONS})
    if method == "ping":
        return _result(mid, {})
    if method == "tools/list":
        return _result(mid, {"tools": TOOLS})
    if method == "tools/call":
        params = msg.get("params") or {}
        name, args = params.get("name"), params.get("arguments") or {}
        if not isinstance(args, dict):
            return _error(mid, -32602, "arguments must be an object")
        try:
            payload = call_tool(name, args)
        except KeyError:
            return _error(mid, -32602, f"unknown tool: {name}")
        except ToolError as exc:
            return _result(mid, {"content": [{"type": "text", "text": str(exc)}], "isError": True})
        except Exception as exc:  # noqa: BLE001 — surface as a tool error, keep the server alive
            return _result(mid, {"content": [{"type": "text", "text": f"{type(exc).__name__}: {exc}"}],
                                 "isError": True})
        return _result(mid, {"content": [{"type": "text", "text": json.dumps(payload, indent=2)}],
                             "isError": False})
    return _error(mid, -32601, f"method not found: {method}")


def main() -> int:
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            resp = _error(None, -32700, "parse error")
        else:
            if not isinstance(msg, dict):
                resp = _error(None, -32600, "invalid request (batch not supported)")
            else:
                try:
                    resp = handle(msg)
                except Exception as exc:  # noqa: BLE001
                    resp = _error(msg.get("id"), -32603, f"internal error: {exc}")
        if resp is not None:
            sys.stdout.write(json.dumps(resp) + "\n")
            sys.stdout.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
