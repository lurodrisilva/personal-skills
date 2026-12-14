#!/usr/bin/env python3
"""auth0_envoy_mcp_server.py — dependency-free, read-only MCP stdio server for Auth0 + Envoy Gateway.

Transport: newline-delimited JSON-RPC 2.0 on stdin/stdout (MCP stdio).
stdout carries protocol messages only; diagnostics go to stderr.

Register (run it yourself; it changes your Claude Code configuration):
  claude mcp add auth0-envoy-guard -- python3 /abs/path/platform-engineering/auth0-envoy-authZ-authN/tools/auth0_envoy_mcp_server.py

Tools
  auth0_envoy_decode_jwt         decode + check a JWT (signature redacted; token never echoed)
  auth0_envoy_openid_config      discovery document + JWKS key ids for an issuer
  auth0_envoy_probe_endpoint     no-token / garbage-token probe, CORS headers on the 401
  auth0_envoy_lint_policy        lint SecurityPolicy manifests (path or inline content)

Nothing here writes: no Auth0 Management API, no cluster, no disk. Network calls are GET/HEAD/OPTIONS
over https (http only on localhost), no redirects followed, 1 MiB / 10 s caps.
Env: AUTH0_ENVOY_GUARD_ROOT (optional) confines lint `path` reads to that directory.
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import auth0_envoy_guard as G  # noqa: E402

PROTOCOL_VERSION = "2025-06-18"
SUPPORTED_PROTOCOL_VERSIONS = {"2024-11-05", "2025-03-26", "2025-06-18"}
SERVER_INFO = {"name": "auth0-envoy-guard", "version": "1.0.0"}

_STR = {"type": "string"}
TOOLS = [
    {
        "name": "auth0_envoy_decode_jwt",
        "description": ("Decode a JWT and check alg/kid, iss trailing slash, aud, exp, scope, gty (M2M) and custom-claim "
                        "namespacing. The signature is replaced by its length and the token is never echoed. "
                        "Optionally verifies RS256 against `jwks_url`. Prefer test-tenant tokens."),
        "inputSchema": {"type": "object", "required": ["token"], "properties": {
            "token": {**_STR, "description": "the JWT (a 'Bearer ' prefix is stripped)"},
            "expected_issuer": _STR, "expected_audience": _STR,
            "required_scopes": {"type": "array", "items": _STR},
            "claim_namespace": _STR,
            "jwks_url": {**_STR, "description": "https JWKS URL, e.g. https://<tenant-domain>/.well-known/jwks.json"}}},
    },
    {
        "name": "auth0_envoy_openid_config",
        "description": ("GET <issuer>/.well-known/openid-configuration and its JWKS. Returns the exact issuer string "
                        "(copy it, trailing slash included, into SecurityPolicy), jwks_uri, endpoints and key ids."),
        "inputSchema": {"type": "object", "required": ["issuer"], "properties": {
            "issuer": {**_STR, "description": "https://<tenant-domain>/ or the custom domain"}}},
    },
    {
        "name": "auth0_envoy_probe_endpoint",
        "description": ("GET an API endpoint with no token and with a garbage token; a protected route must answer 401. "
                        "With `origin`, also checks CORS headers on the 401 and the OPTIONS preflight "
                        "(a 401 without Access-Control-Allow-Origin shows in the browser as a CORS error)."),
        "inputSchema": {"type": "object", "required": ["url"], "properties": {"url": _STR, "origin": _STR}},
    },
    {
        "name": "auth0_envoy_lint_policy",
        "description": ("Lint Envoy Gateway SecurityPolicy manifests (YAML or JSON, multi-document) given by `path` or "
                        "inline `content`: issuer slash, audiences, remoteJWKS, targetRefs, authorization defaultAction "
                        "and providers, policy precedence, cors with jwt, oidc secret references."),
        "inputSchema": {"type": "object", "properties": {"path": _STR, "content": _STR}},
    },
]

MAX_INPUT_BYTES = 2 * 1024 * 1024
ALLOWED_SUFFIXES = {".yaml", ".yml", ".json"}


def _read_manifest(args: dict) -> str:
    """Read only .yaml/.yml/.json regular files, size-capped, optionally confined to
    $AUTH0_ENVOY_GUARD_ROOT — results are echoed to the model, so secret files must not be reachable."""
    if args.get("path"):
        p = Path(args["path"]).expanduser().resolve()
        if p.suffix.lower() not in ALLOWED_SUFFIXES:
            raise G.GuardError(f"refusing {p.name}: only .yaml/.yml/.json files are read")
        root = os.environ.get("AUTH0_ENVOY_GUARD_ROOT")
        if root and not p.is_relative_to(Path(root).expanduser().resolve()):
            raise G.GuardError(f"refusing {p}: outside AUTH0_ENVOY_GUARD_ROOT")
        if not p.is_file():
            raise G.GuardError(f"{p} is not a regular file")
        if p.stat().st_size > MAX_INPUT_BYTES:
            raise G.GuardError(f"{p} exceeds {MAX_INPUT_BYTES} bytes")
        return p.read_text(encoding="utf-8")
    if "content" in args:
        content = str(args["content"])
        if len(content) > MAX_INPUT_BYTES:
            raise G.GuardError(f"content exceeds {MAX_INPUT_BYTES} chars")
        return content
    raise G.GuardError("pass `path` or `content`")


def call_tool(name: str, args: dict) -> object:
    if name == "auth0_envoy_decode_jwt":
        if args.get("jwks_url") and not str(args["jwks_url"]).startswith(("https://", "http://")):
            raise G.GuardError("jwks_url must be a URL (local files are not read through MCP)")
        jwks = G.fetch_json(str(args["jwks_url"])) if args.get("jwks_url") else None
        return G.decode_and_check(str(args["token"]), expected_issuer=args.get("expected_issuer"),
                                  expected_audience=args.get("expected_audience"),
                                  required_scopes=args.get("required_scopes") or None,
                                  claim_namespace=args.get("claim_namespace"), jwks=jwks)
    if name == "auth0_envoy_openid_config":
        return G.check_openid_config(str(args["issuer"]))
    if name == "auth0_envoy_probe_endpoint":
        return G.probe_endpoint_auth(str(args["url"]), args.get("origin"))
    if name == "auth0_envoy_lint_policy":
        return G.lint_security_policy(_read_manifest(args))
    raise KeyError(name)


def handle(msg: dict) -> dict | None:
    method, mid = msg.get("method"), msg.get("id")
    params = msg.get("params", {})
    if mid is not None and not isinstance(params, dict):
        return {"jsonrpc": "2.0", "id": mid, "error": {"code": -32602, "message": "params must be an object"}}
    if mid is None:  # notification (e.g. notifications/initialized)
        return None
    if method == "initialize":
        result = {"protocolVersion": params.get("protocolVersion") if params.get("protocolVersion")
                  in SUPPORTED_PROTOCOL_VERSIONS else PROTOCOL_VERSION,
                  "capabilities": {"tools": {}}, "serverInfo": SERVER_INFO}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": TOOLS}
    elif method == "tools/call":
        name = params.get("name", "")
        arguments = params.get("arguments") or {}
        if not isinstance(arguments, dict):
            return {"jsonrpc": "2.0", "id": mid, "error": {"code": -32602, "message": "arguments must be an object"}}
        if name not in {t["name"] for t in TOOLS}:
            return {"jsonrpc": "2.0", "id": mid, "error": {"code": -32602, "message": f"unknown tool {name}"}}
        try:
            payload = call_tool(name, arguments)
            result = {"content": [{"type": "text", "text": json.dumps(payload, ensure_ascii=False, indent=2)}],
                      "isError": False}
        except Exception as e:  # any tool failure is a tool result, never a server crash
            result = {"content": [{"type": "text", "text": f"{type(e).__name__}: {e}"}], "isError": True}
    else:
        return {"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": f"method not found: {method}"}}
    return {"jsonrpc": "2.0", "id": mid, "result": result}


def main() -> None:
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except json.JSONDecodeError as e:
            resp = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": str(e)}}
        else:
            if not isinstance(msg, dict):
                resp = {"jsonrpc": "2.0", "id": None, "error": {"code": -32600, "message": "batch not supported"}}
            else:
                try:
                    resp = handle(msg)
                except Exception as e:  # keep the stdio loop alive
                    resp = {"jsonrpc": "2.0", "id": msg.get("id"),
                            "error": {"code": -32603, "message": f"internal error: {e}"}}
        if resp is not None:
            sys.stdout.write(json.dumps(resp, ensure_ascii=False) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    main()
