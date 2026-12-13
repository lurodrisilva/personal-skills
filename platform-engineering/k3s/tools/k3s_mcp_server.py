#!/usr/bin/env python3
"""k3s_mcp_server.py — READ-ONLY MCP server `k3s-guard` for the k3s skill.

Transport: newline-delimited JSON-RPC 2.0 over stdio (MCP stdio transport).
Register:  claude mcp add --scope user k3s-guard -- python3 /ABSOLUTE/PATH/platform-engineering/k3s/tools/k3s_mcp_server.py

Every tool wraps a pure function in k3s_guard.py. Nothing here runs k3s, kubectl, helm,
systemctl or any other process, writes files or touches a cluster: tools read local files and
return findings or rendered YAML. Applying a manifest or editing a node is a human step.
File arguments are confined to K3S_GUARD_ROOT (default: the server's working directory - set
K3S_GUARD_ROOT explicitly), must end in .yaml/.yml and be at most 1 MiB. A K3S_GUARD_ROOT that is
not a directory makes the server exit 2 at startup.

Tools: k3s_lint_config, k3s_lint_registries, k3s_diff_server_flags, k3s_render_k6_helmchart,
       k3s_render_upgrade_plans, k3s_ports.
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import k3s_guard as G  # noqa: E402

PROTOCOL_VERSION = "2025-06-18"
SUPPORTED = {"2024-11-05", "2025-03-26", "2025-06-18"}
SERVER_INFO = {"name": "k3s-guard", "version": "1.0.0"}
INSTRUCTIONS = (
    "Read-only K3s helpers: lint config.yaml / registries.yaml, compare must-match server "
    "flags across servers, list required inbound ports, and render a k6-operator HelmChart or "
    "system-upgrade-controller Plans as YAML text. Nothing is applied; installing, upgrading or "
    "copying manifests onto a node is a separate human-approved step. Secret values are never "
    "echoed."
)
_RO = {"readOnlyHint": True, "destructiveHint": False, "idempotentHint": True,
       "openWorldHint": False}

TOOLS = [
    {"name": "k3s_lint_config",
     "description": "Lint K3s config.yaml files (/etc/rancher/k3s/config.yaml and "
                    "config.yaml.d drop-ins): unknown keys, literal tokens, cluster-init+server, "
                    "world-readable kubeconfig mode, invalid disable items, `key+:` appends.",
     "inputSchema": {"type": "object", "additionalProperties": False, "required": ["paths"],
                     "properties": {"paths": {"type": "array", "minItems": 1,
                                              "items": {"type": "string"}}}}},
    {"name": "k3s_lint_registries",
     "description": "Lint a K3s registries.yaml: mirrors/configs schema, endpoint URLs, "
                    "plaintext auth, insecure_skip_verify.",
     "inputSchema": {"type": "object", "additionalProperties": False, "required": ["path"],
                     "properties": {"path": {"type": "string"}}}},
    {"name": "k3s_diff_server_flags",
     "description": "Compare the flags that must be identical on every K3s server across two or "
                    "more server config files (token values are redacted).",
     "inputSchema": {"type": "object", "additionalProperties": False, "required": ["paths"],
                     "properties": {"paths": {"type": "array", "minItems": 2,
                                              "items": {"type": "string"}}}}},
    {"name": "k3s_render_k6_helmchart",
     "description": "Render a helm.cattle.io/v1 HelmChart for grafana/k6-operator (YAML text "
                    "only; dropping it into /var/lib/rancher/k3s/server/manifests is a human step).",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"chart_version": {"type": "string", "default": "4.8.0"},
                                    "namespace": {"type": "string",
                                                  "default": "k6-operator-system"}}}},
    {"name": "k3s_render_upgrade_plans",
     "description": "Render server + agent upgrade.cattle.io/v1 Plans pinned to a K3s version "
                    "(vX.Y.Z+k3sN) for system-upgrade-controller (YAML text only).",
     "inputSchema": {"type": "object", "additionalProperties": False, "required": ["version"],
                     "properties": {"version": {"type": "string"},
                                    "concurrency": {"type": "integer", "minimum": 1,
                                                    "maximum": 50, "default": 1},
                                    "namespace": {"type": "string",
                                                  "default": "system-upgrade"}}}},
    {"name": "k3s_ports",
     "description": "Required inbound ports for a K3s node by role, HA datastore and flannel "
                    "backend (from docs.k3s.io/installation/requirements).",
     "inputSchema": {"type": "object", "additionalProperties": False, "required": ["role"],
                     "properties": {"role": {"type": "string", "enum": ["server", "agent"]},
                                    "ha": {"type": "string", "enum": ["etcd", "external", "none"],
                                           "default": "none"},
                                    "flannel": {"type": "string",
                                                "enum": list(G.FLANNEL_BACKENDS),
                                                "default": "vxlan"},
                                    "embedded_registry": {"type": "boolean", "default": False}}}},
]
for _t in TOOLS:
    _t["annotations"] = dict(_RO)


class ToolError(Exception):
    """Bad tool arguments; reported as an isError tool result."""


def _s(args: dict, key: str, required: bool = False, default: str | None = None) -> str | None:
    val = args.get(key, default)
    if val is None:
        if required:
            raise ToolError(f"missing required argument: {key}")
        return None
    if not isinstance(val, str) or not val:
        raise ToolError(f"{key} must be a non-empty string")
    if val.startswith("-"):
        raise ToolError(f"{key} must not start with '-'")
    if any(c in val for c in "\n\r\0"):
        raise ToolError(f"{key} contains control characters")
    return val


MAX_FILE_BYTES = 1 << 20  # 1 MiB
YAML_SUFFIXES = (".yaml", ".yml")


def _root() -> Path:
    return Path(os.environ.get("K3S_GUARD_ROOT") or os.getcwd()).resolve()


def _checked_path(raw: Any) -> str:
    if not isinstance(raw, str) or not raw or raw.startswith("-") or any(
            c in raw for c in "\n\r\0"):
        raise ToolError("file paths must be non-empty strings without control characters")
    base = _root()
    p = Path(raw)
    p = (p if p.is_absolute() else base / p).resolve()
    if not (p == base or base in p.parents):
        raise ToolError(f"path {raw!r} is outside K3S_GUARD_ROOT")
    if p.suffix.lower() not in YAML_SUFFIXES:
        raise ToolError(f"not a .yaml/.yml file: {raw}")
    if not p.is_file():
        raise ToolError(f"not a file: {raw}")
    if p.stat().st_size > MAX_FILE_BYTES:
        raise ToolError(f"file larger than {MAX_FILE_BYTES} bytes: {raw}")
    return str(p)


def _paths(args: dict, minimum: int) -> list[str]:
    raw = args.get("paths")
    if not isinstance(raw, list) or len(raw) < minimum:
        raise ToolError(f"paths must be a list of at least {minimum} file path(s)")
    return [_checked_path(r) for r in raw]


def call_tool(name: str, args: dict) -> dict:
    try:
        if name == "k3s_lint_config":
            return G.lint_config(_paths(args, 1))
        if name == "k3s_lint_registries":
            return G.lint_registries(_checked_path(args.get("path")))
        if name == "k3s_diff_server_flags":
            return G.diff_server_flags(_paths(args, 2))
        if name == "k3s_render_k6_helmchart":
            return G.render_k6_helmchart(_s(args, "chart_version", default="4.8.0"),
                                         _s(args, "namespace", default="k6-operator-system"))
        if name == "k3s_render_upgrade_plans":
            conc = args.get("concurrency", 1)
            if not isinstance(conc, int) or isinstance(conc, bool):
                raise ToolError("concurrency must be an integer")
            return G.render_upgrade_plans(_s(args, "version", required=True), conc,
                                          _s(args, "namespace", default="system-upgrade"))
        if name == "k3s_ports":
            reg = args.get("embedded_registry", False)
            if not isinstance(reg, bool):
                raise ToolError("embedded_registry must be a boolean")
            return G.ports(_s(args, "role", required=True), _s(args, "ha", default="none"),
                           _s(args, "flannel", default="vxlan"), reg)
    except G.InputError as exc:  # strip the absolute root so errors show root-relative paths
        raise ToolError(str(exc).replace(str(_root()) + os.sep, "")) from None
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
                                          "text": json.dumps(payload, indent=2)}],
                             "isError": False})
    return _error(mid, -32601, f"method not found: {method}")


def main() -> int:
    root = os.environ.get("K3S_GUARD_ROOT")
    if root and not Path(root).is_dir():
        print("k3s_mcp_server: K3S_GUARD_ROOT is set but is not a directory", file=sys.stderr)
        return 2
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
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
