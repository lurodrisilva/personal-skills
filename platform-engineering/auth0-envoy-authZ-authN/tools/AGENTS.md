<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 | DEEPINIT: 2026-12-14 -->

# tools

**Parent context:** `../AGENTS.md`

## Purpose
Stdlib-only, **read-only, value-free** Python toolkit for the `auth0-envoy-authZ-authN` skill.
Nothing here writes to Auth0 (no Management API), to a cluster or to disk, and nothing prints a
token or a secret: JWT signatures are replaced by their length and tokens are never echoed.
Network access is limited to GET/HEAD/OPTIONS over https (plain http only on localhost), no
redirects followed, 1 MiB / 10 s caps.

## Key Files
| File | Surfaces |
|------|----------|
| `auth0_envoy_guard.py` | Library + CLI. `jwt [--token-env VAR] [--issuer] [--audience] [--scope ...] [--jwks URL\|file] [--namespace]` (token from stdin or env, never argv; checks alg/kid, iss trailing slash, aud incl. `/userinfo`-only, exp/nbf/lifetime, scopes, `gty`/`@clients`, custom-claim namespacing; stdlib RS256 verification against a JWKS; opaque token → exit 2 with the missing-audience hint), `oidc-config ISSUER` (discovery + JWKS key ids, no key material; flags an issuer that differs only by the slash), `probe URL [--origin]` (no-token + garbage-token GET must be 401; WARN when the 401 lacks `Access-Control-Allow-Origin`; OPTIONS preflight), `lint-policy FILE...` (SecurityPolicy: apiVersion, targetRefs, issuer slash, audiences, localJWKS/remoteJWKS, extractFrom, array claims in claimToHeaders, defaultAction, undefined providers, precedence, cors with jwt, `*`+credentials, oidc literal secret). Exit 0 clean / 1 ERROR finding / 2 usage. YAML via PyYAML when present, else a built-in subset parser (`AUTH0_ENVOY_GUARD_NO_PYYAML=1` forces it) |
| `auth0_envoy_mcp_server.py` | MCP stdio server `auth0-envoy-guard` (newline-delimited JSON-RPC 2.0, protocol-only stdout): `auth0_envoy_decode_jwt`, `auth0_envoy_openid_config`, `auth0_envoy_probe_endpoint`, `auth0_envoy_lint_policy`. Lint reads only `.yaml`/`.yml`/`.json` regular files ≤2 MiB, optionally confined to `AUTH0_ENVOY_GUARD_ROOT`; `jwks_url` must be a URL (no local file reads through MCP) |
| `auth0-envoy-selftest.sh` | Offline suite: throwaway RSA key generated at runtime, fake issuer on 127.0.0.1 (discovery, JWKS, protected endpoints with/without CORS on the 401, an open endpoint), synthetic tokens (good, expired, wrong audience, M2M, HS256, tampered), both YAML parsers, MCP protocol smoke test + path hardening, and a leak check that no token or signature appears in any output. Exit 1 on any failure |

## For AI Agents

### Working In This Directory
- Keep stdlib-only (no `pip install`); PyYAML is optional and only improves YAML coverage.
- Keep it read-only: no POST/PUT/PATCH/DELETE, no Management API, no file writes. A new check
  that needs a write belongs in Terraform or in a human-run command documented in `SKILL.md`.
- Never add an argument that takes a token on the command line; tokens come from stdin or an
  env var name (`--token-env`). MCP tool output must not contain the token or its signature.
- Re-run `bash auth0-envoy-selftest.sh` after any change; add a fixture case for every new check.
- MCP server: nothing but JSON-RPC on stdout; tool failures become `isError: true` results.

## Manual Notes

<!-- MANUAL: -->
