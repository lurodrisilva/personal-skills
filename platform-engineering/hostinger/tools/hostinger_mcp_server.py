#!/usr/bin/env python3
"""hostinger_mcp_server.py — READ-ONLY MCP server `hostinger-guard` for the hostinger skill.

Transport: newline-delimited JSON-RPC 2.0 over stdio (MCP stdio transport).
Register:  claude mcp add --scope user hostinger-guard -- python3 /ABSOLUTE/PATH/platform-engineering/hostinger/tools/hostinger_mcp_server.py

Every tool wraps a pure function in hostinger_guard.py, except `doctor`, which runs the
read-only hostinger-doctor.sh under a timeout. This server never calls the Hostinger API,
never runs a mutating `hostinger` command, never writes files and never returns a token value.
File arguments are confined to HOSTINGER_GUARD_ROOT (required), resolved through symlinks, opened
once (O_NOFOLLOW, inode re-checked against the root) and must be at most 1 MiB. The absolute root
is stripped (prefix match) from errors and results. A missing HOSTINGER_GUARD_ROOT, one that is not
a directory, or one that is `/` or $HOME makes the server exit 2 at startup. Request lines longer
than 1 MiB are rejected (-32700) without being buffered.

Tools: classify_command, scan_config, dns_diff, mcp_allowlist, doctor.
"""
from __future__ import annotations

import json
import os
import signal
import subprocess
import sys
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import hostinger_guard as G  # noqa: E402

PROTOCOL_VERSION = "2025-06-18"
SUPPORTED = {"2024-11-05", "2025-03-26", "2025-06-18"}
SERVER_INFO = {"name": "hostinger-guard", "version": "1.0.0"}
INSTRUCTIONS = (
    "Read-only Hostinger helpers: classify a `hostinger` CLI command (read-only / mutating / "
    "destructive / spends-money / returns-secret) BEFORE running it, scan config files for "
    "plaintext API tokens (names and locations only), diff two DNS zone JSON files offline, print "
    "the read-only allow-list for the official Hostinger MCP, and run the local doctor. Nothing "
    "here calls the Hostinger API; any non-read-only command needs explicit human approval."
)
_RO = {"readOnlyHint": True, "destructiveHint": False, "idempotentHint": True,
       "openWorldHint": False}
MAX_FILE_BYTES = 1 << 20  # 1 MiB
MAX_LINE_BYTES = 1 << 20  # 1 MiB per JSON-RPC line
DOCTOR_TIMEOUT_S = 60

TOOLS = [
    {"name": "classify_command",
     "description": "Classify a hostinger CLI invocation without running it. Returns class "
                    "(read-only|mutating|destructive|spends-money|returns-secret), reason and "
                    "notes. Unknown commands are `mutating` (fail-safe); --dry-run is noted.",
     "inputSchema": {"type": "object", "additionalProperties": False, "required": ["args"],
                     "properties": {"args": {"type": "array", "minItems": 1, "maxItems": 64,
                                             "items": {"type": "string"},
                                             "description": "argv after `hostinger`, e.g. "
                                                            "[\"vps\",\"virtual-machines\",\"list\"]"}}}},
    {"name": "scan_config",
     "description": "Find plaintext Hostinger API tokens in config files (~/.hostinger.yaml, MCP "
                    "client configs, .env). Reports file, key name, location and file mode — never "
                    "the value. Without `paths`, scans the default locations.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"paths": {"type": "array", "maxItems": 32,
                                              "items": {"type": "string"},
                                              "description": "files under HOSTINGER_GUARD_ROOT"}}}},
    {"name": "dns_diff",
     "description": "Offline diff of two DNS zone JSON files ([{name,type,ttl,records:[{content}]}]); "
                    "warns which records `dns records update` (default --overwrite=true) would drop.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "required": ["current", "desired"],
                     "properties": {"current": {"type": "string"}, "desired": {"type": "string"}}}},
    {"name": "mcp_allowlist",
     "description": "Read-only allow-list (search, execute-read, multi-execute-read) for the official "
                    "Hostinger MCP as a Claude Code permissions snippet.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"format": {"type": "string", "enum": ["claude", "json"],
                                               "default": "claude"},
                                    "server": {"type": "string", "default": "hostinger",
                                               "pattern": "^[A-Za-z0-9_-]{1,64}$"}}}},
    {"name": "doctor",
     "description": "Run the read-only hostinger-doctor.sh (CLI version vs pin, credential sources "
                    "by name, config permissions, redacted auth status) and return its output and "
                    "exit code (0 ok, 2 CLI missing, 3 no credentials, 4 warnings).",
     "inputSchema": {"type": "object", "additionalProperties": False, "properties": {}}},
]
for _t in TOOLS:
    _t["annotations"] = dict(_RO)


class ToolError(Exception):
    """Bad tool arguments; reported as an isError tool result."""


def _root() -> Path:
    return Path(os.environ["HOSTINGER_GUARD_ROOT"]).resolve()


def _root_problem() -> str | None:
    raw = os.environ.get("HOSTINGER_GUARD_ROOT")
    if not raw:
        return "HOSTINGER_GUARD_ROOT is required (the directory file arguments are confined to)"
    p = Path(raw).expanduser()
    if not p.is_dir():
        return "HOSTINGER_GUARD_ROOT is set but is not a directory"
    r = p.resolve()
    if r == Path(r.anchor) or r == Path.home().resolve():
        return "HOSTINGER_GUARD_ROOT must not be / or $HOME — point it at a dedicated directory"
    return None


def _hide_root(text: str) -> str:
    """Root-relative form of a path-prefixed string: only a leading `<root>/` or an exact `<root>` is
    rewritten (prefix match, so `/srv/a` never mangles `/srv/ab`)."""
    root = str(_root())
    if text == root:
        return "."
    if text.startswith(root + os.sep):
        return text[len(root) + 1:]
    return text


def _hide_in(obj: Any) -> Any:
    if isinstance(obj, str):
        return _hide_root(obj)
    if isinstance(obj, list):
        return [_hide_in(v) for v in obj]
    if isinstance(obj, dict):
        return {k: _hide_in(v) for k, v in obj.items()}
    return obj


def _checked_path(raw: Any) -> str:
    if not isinstance(raw, str) or not raw or raw.startswith("-") or any(
            c in raw for c in "\n\r\0"):
        raise ToolError("file paths must be non-empty strings without control characters")
    base = _root()
    p = Path(raw).expanduser()
    p = (p if p.is_absolute() else base / p).resolve()
    if not (p == base or base in p.parents):
        raise ToolError(f"path {_hide_root(raw)!r} is outside HOSTINGER_GUARD_ROOT")
    if not p.is_file():
        raise ToolError(f"not a file: {_hide_root(raw)}")
    return str(p)  # size cap, O_NOFOLLOW and the inode/root re-check happen at open (G._read_capped)


def _str(args: dict, key: str, default: str) -> str:
    val = args.get(key, default)
    if not isinstance(val, str) or not val or val.startswith("-") or any(c in val for c in "\n\r\0"):
        raise ToolError(f"{key} must be a non-empty string")
    return val


def _doctor() -> dict:
    script = HERE / "hostinger-doctor.sh"
    # own session/process group, so a timeout kills the doctor AND any hostinger child it started
    proc = subprocess.Popen(["bash", str(script)], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, start_new_session=True)
    try:
        out, _ = proc.communicate(timeout=DOCTOR_TIMEOUT_S)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        proc.communicate()
        raise ToolError(f"hostinger-doctor.sh timed out after {DOCTOR_TIMEOUT_S}s") from None
    return {"exit_code": proc.returncode, "output": out}


def call_tool(name: str, args: dict) -> dict:
    G.CONFINE_ROOT = _root()  # every explicit file read re-checks the root at open time
    try:
        if name == "classify_command":
            argv = args.get("args")
            if not isinstance(argv, list) or not argv or not all(isinstance(a, str) for a in argv):
                raise ToolError("args must be a non-empty list of strings")
            return G.classify(argv)
        if name == "scan_config":
            raw = args.get("paths")
            if raw is None:  # default locations live outside the root by design (names only)
                G.CONFINE_ROOT = None
                return G.scan_config(None)
            if not isinstance(raw, list) or not raw:
                raise ToolError("paths must be a non-empty list of file paths (or omitted)")
            return G.scan_config([_checked_path(r) for r in raw])
        if name == "dns_diff":
            return G.dns_diff(_checked_path(args.get("current")), _checked_path(args.get("desired")))
        if name == "mcp_allowlist":
            fmt = _str(args, "format", "claude")
            if fmt not in ("claude", "json"):
                raise ToolError("format must be claude or json")
            return G.mcp_allowlist(fmt, _str(args, "server", "hostinger"))
        if name == "doctor":
            return _doctor()
    except G.InputError as exc:  # strip the absolute root so errors show root-relative paths
        raise ToolError(_hide_root(str(exc))) from None
    finally:
        G.CONFINE_ROOT = None
    raise KeyError(name)


def _result(mid: Any, result: dict) -> dict:
    return {"jsonrpc": "2.0", "id": mid, "result": result}


def _error(mid: Any, code: int, message: str) -> dict:
    return {"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}}


def handle(msg: dict) -> dict | None:
    mid = msg.get("id")
    method = msg.get("method")
    params = msg.get("params") or {}
    if mid is None:  # notification (e.g. notifications/initialized): no response
        return None
    if method == "initialize":
        requested = params.get("protocolVersion") if isinstance(params, dict) else None
        version = requested if requested in SUPPORTED else PROTOCOL_VERSION
        return _result(mid, {"protocolVersion": version, "capabilities": {"tools": {}},
                             "serverInfo": SERVER_INFO, "instructions": INSTRUCTIONS})
    if method == "ping":
        return _result(mid, {})
    if method == "tools/list":
        return _result(mid, {"tools": TOOLS})
    if method == "tools/call":
        if not isinstance(params, dict):
            return _error(mid, -32602, "params must be an object")
        name = params.get("name")
        args = params.get("arguments") or {}
        if not isinstance(args, dict):
            return _error(mid, -32602, "arguments must be an object")
        if name not in {t["name"] for t in TOOLS}:
            return _error(mid, -32602, f"unknown tool: {name}")
        try:
            payload = call_tool(name, args)
        except ToolError as exc:
            return _result(mid, {"content": [{"type": "text", "text": str(exc)}],
                                 "isError": True})
        except Exception as exc:  # noqa: BLE001 - surface as tool error, keep serving
            return _result(mid, {"content": [{"type": "text",
                                              "text": f"internal error ({type(exc).__name__})"}],
                                 "isError": True})
        return _result(mid, {"content": [{"type": "text",
                                          "text": json.dumps(_hide_in(payload), indent=2)}],
                             "isError": False})
    return _error(mid, -32601, f"method not found: {method}")


def _lines():
    """Yield stdin lines, each read with a 1 MiB bound; an over-long line yields None (rest discarded)."""
    stdin = sys.stdin.buffer
    while True:
        raw = stdin.readline(MAX_LINE_BYTES + 1)
        if not raw:
            return
        if len(raw) > MAX_LINE_BYTES and not raw.endswith(b"\n"):
            while raw and not raw.endswith(b"\n"):  # drain the rest of the line in bounded chunks
                raw = stdin.readline(MAX_LINE_BYTES)
            yield None
            continue
        yield raw.decode("utf-8", errors="replace").strip()


def main() -> int:
    problem = _root_problem()
    if problem:
        print(f"hostinger_mcp_server: {problem}", file=sys.stderr)
        return 2
    G.MAX_READ_BYTES = MAX_FILE_BYTES
    for line in _lines():
        if line == "":
            continue
        try:
            if line is None:
                raise json.JSONDecodeError("line too long", "", 0)
            msg = json.loads(line)
        except json.JSONDecodeError:
            resp: dict | None = _error(None, -32700, "parse error")
        else:
            if not isinstance(msg, dict):
                resp = _error(None, -32600, "invalid request")
            else:
                try:
                    resp = handle(msg)
                except Exception as exc:  # noqa: BLE001
                    resp = _error(msg.get("id"), -32603,
                                  f"internal error ({type(exc).__name__})")
        if resp is not None:
            sys.stdout.write(json.dumps(resp) + "\n")
            sys.stdout.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())
