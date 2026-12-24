<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 | DEEPINIT: 2026-12-14 -->

# auth0-envoy-authZ-authN

**Parent context:** `../AGENTS.md`

## Purpose
Skill that guides authoring + reviewing **authentication and authorization at an Envoy Gateway edge with Auth0 as the OIDC / OAuth 2.0 Identity Provider**, plus **service-to-service (M2M) authentication with Auth0**. Covers the Envoy Gateway `SecurityPolicy` CRD (`jwt` providers with `issuer` / `audiences` / `remoteJWKS` / `claimToHeaders` / `extractFrom`, `authorization` with `defaultAction: Deny`, `cors`, `oidc`, `extAuth`), `targetRefs` attachment and precedence, `ReferenceGrant`, rate limits keyed on verified identity; the Auth0 tenant as code (Terraform `auth0/auth0`), APIs and `audience`, namespaced custom claims via Actions, M2M `client_credentials` with one client per caller and token caching, refresh-token rotation and reuse detection, password-grant test fixtures and Bot Detection, east-west options (upstream re-validation, internal listener, ext_authz, mesh mTLS, NetworkPolicy), and a 401 / 403 / CORS-masked-401 debugging table.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | Skill definition — `name: auth0-envoy-authz-authn`, `domain: platform-engineering`, `pattern: edge-authn-authz + service-to-service-authn`, `platform: envoy-gateway + auth0`, `protocol: oidc + oauth2`, `stack: envoy-gateway + gateway-api + auth0 + jwks` |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `tools/` | Stdlib-only, read-only, value-free toolkit: `auth0_envoy_guard.py` (JWT inspect, discovery, endpoint probe, SecurityPolicy lint), the `auth0-envoy-guard` MCP stdio server, and the offline selftest (see `tools/AGENTS.md`) |

## Companion Subagents
Four agents in `../../.claude/agents/`, one per section group; all work in the repo, and every
tenant apply, Action deploy or cluster apply is a separate, human-approved action:

| Agent | Phase |
|-------|-------|
| `auth0-envoy-edge-jwt` | ENVOY GATEWAY SIDE + USER FLOWS — SecurityPolicy jwt/authorization/cors, precedence, oidc, SPA + PKCE |
| `auth0-envoy-service-to-service` | SERVICE-TO-SERVICE — M2M client per caller, audience/scopes, token caching, east-west |
| `auth0-envoy-tenant-as-code` | AUTH0 SIDE + TEST FIXTURES — Terraform provider, Actions claims, refresh-token rotation, ROPG fixtures, Auth0 MCP (read-only) |
| `auth0-envoy-troubleshooter` | DEBUGGING + TESTING — decision table, negative matrix (read-only) |

## For AI Agents

### Working In This Directory
- Edit `SKILL.md` for guidance and `tools/` for the toolkit; keep the SKILL.md "TOOLS SHIPPED", "MCP SERVERS" and "SUBAGENT ORCHESTRATION" tables in sync with `tools/` and `../../.claude/agents/auth0-envoy-*.md`.
- The 15 non-negotiables at the top of the body are flag-first rules in any Envoy Gateway / Auth0 review. Load-bearers: edge verifies + upstream authorizes resources (#1), JWKS-not-introspection (#2), no key pinning (#3), `audience` per API (#4), trailing-slash `iss` (#5), fail-closed `authorization` (#6), `targetRefs` proven by a no-token test (#7), one M2M client per caller (#8), M2M token caching (#9), east-west is not covered by the gateway (#10).
- Kong content lives in the sibling `../auth0-kong-authZ-authN/`; this skill cross-references it and carries only a Kong -> Envoy Gateway map. Keep the two complementary instead of duplicating.
- Facts not verified against vendor docs are marked **(confirm)**. Remove the marker only after checking the current Envoy Gateway / Auth0 documentation.
- The `description:` field is intentionally exhaustive (trigger surface for auto-detection). When extending coverage, extend its trigger list to match.

### Testing Requirements
- **`scripts/validate-skills.sh` validates this directory** (its `DOMAIN_DIRS` includes `platform-engineering/`) — CI runs it on every push and PR. Run it locally before pushing; it checks:
  1. YAML frontmatter parses and contains `name`, `description`, `license`, `compatibility`, non-empty `metadata` map.
  2. Markdown body after the closing `---` is non-empty.
  3. Fenced code-block markers are even in count (an unclosed ` ``` ` fails CI).
- After any change under `tools/`, run `bash tools/auth0-envoy-selftest.sh` (offline; must end in `ALL SELFTESTS PASSED`).
- The skill's own snippets must satisfy its own rules — every `SecurityPolicy` example with `jwt` declares `issuer` with trailing slash, `audiences`, `remoteJWKS`, and a non-public route carries `authorization.defaultAction: Deny`.
- Keep examples generic: `example.com`, `my-tenant-*.us.auth0.com`, no real tenant, client ID, cluster or account identifiers.

### Common Patterns
- "Non-negotiables encoded in this skill" numbered list, then the "WHEN TO USE THIS SKILL" matrix — same authoring style as `auth0-kong-authZ-authN`.
- Debugging is a symptom -> cause -> fix table; anti-patterns map each violation to why it breaks.
- Verification is a negative matrix (no token 401, wrong audience 401, missing scope 403) rather than a happy-path call.

## Dependencies

### Internal
- `../../README.md` — lists this skill in the "Platform Engineering" table.
- `../../docs/skills/platform-engineering/auth0-envoy-authZ-authN.md` — install page.
- `../../scripts/validate-skills.sh` — validates this file; CI runs it on every push and PR.
- `../../.claude/agents/auth0-envoy-*.md` — the four companion subagents.
- `../../docs/mcp/README.md` — registration and smoke test of the `auth0-envoy-guard` MCP server.
- `../auth0-kong-authZ-authN/SKILL.md` — sibling skill for the same Auth0 contract behind Kong Gateway.

### External
- Python 3.9+ (stdlib) for `tools/`; PyYAML optional.
- Optional third-party MCP: the official Auth0 MCP server (`@auth0/auth0-mcp-server`, register with `--read-only`) and Context7.

## Manual Notes

<!-- MANUAL: -->
