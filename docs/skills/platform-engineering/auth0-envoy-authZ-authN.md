# auth0-envoy-authZ-authN

> Guidance for authentication and authorization at an Envoy Gateway edge with Auth0 as the OIDC identity provider, centred on the Envoy Gateway `SecurityPolicy` CRD, plus service-to-service (M2M) authentication with Auth0.

Skill source: [`platform-engineering/auth0-envoy-authZ-authN/SKILL.md`](../../../platform-engineering/auth0-envoy-authZ-authN/SKILL.md) · Skill name: `auth0-envoy-authz-authn`

## What gets installed

The `auth0-envoy-authz-authn` skill, four subagents and a read-only stdlib Python toolkit with an MCP server.

## Prerequisites

- Claude Code, Node 18+ and git.
- Python 3.9+ (standard library only; PyYAML optional). The tools are read-only: no Auth0 Management API call, no cluster write, no file write, and no token or secret in their output.
- Envoy Gateway (Gateway API) and an Auth0 tenant to apply the guidance to.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill auth0-envoy-authz-authn -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `auth0-envoy-edge-jwt` | SecurityPolicy jwt / authorization / cors at the gateway, precedence, oidc, SPA + PKCE. |
| `auth0-envoy-service-to-service` | M2M client per caller, audience and scopes per API, token caching, east-west traffic. |
| `auth0-envoy-tenant-as-code` | Terraform provider, APIs and grants, Actions custom claims, refresh-token rotation, test fixtures. |
| `auth0-envoy-troubleshooter` | Read-only: 401 vs 403 vs CORS-masked 401, issuer and audience mismatches, negative test matrix. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/auth0-envoy-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
|---|---|
| `auth0_envoy_guard.py` | CLI: `jwt` (token from stdin or `--token-env`; issuer slash, audience, exp, scopes, M2M, namespacing, optional RS256 check against a JWKS), `oidc-config ISSUER`, `probe URL [--origin]`, `lint-policy FILE...`. |
| `auth0_envoy_mcp_server.py` | MCP stdio server `auth0-envoy-guard`. |
| `auth0-envoy-selftest.sh` | Offline self-test suite (throwaway key, fake issuer on 127.0.0.1, synthetic tokens). |

## MCP servers

Repo-owned `auth0-envoy-guard` server (see [auth0-envoy-guard](../../mcp/README.md#auth0-envoy-guard-auth0-envoy-authz-authn)):

```bash
claude mcp add --scope user auth0-envoy-guard -e AUTH0_ENVOY_GUARD_ROOT=/abs/dir/with/manifests -- python3 "$HOME/.claude/skills/auth0-envoy-authz-authn/tools/auth0_envoy_mcp_server.py"
```

Tools: `auth0_envoy_decode_jwt`, `auth0_envoy_openid_config`, `auth0_envoy_probe_endpoint`, `auth0_envoy_lint_policy`. `AUTH0_ENVOY_GUARD_ROOT` is optional and confines the files the lint tool may read.

Third-party, optional: the official Auth0 MCP server can **write** to the tenant by default (create/update applications, APIs, Actions, deploy Actions, save client credentials to a file). Register it read-only:

```bash
npx @auth0/auth0-mcp-server init --client claude-code --read-only
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep auth0-envoy-authz-authn
ls ~/.claude/agents/auth0-envoy-*.md
bash ~/.claude/skills/auth0-envoy-authz-authn/tools/auth0-envoy-selftest.sh
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s auth0-envoy-authz-authn -y
rm ~/.claude/agents/auth0-envoy-*.md
claude mcp remove auth0-envoy-guard -s user
npx @auth0/auth0-mcp-server logout   # only if you registered the Auth0 MCP server
```

## References

- [`SKILL.md`](../../../platform-engineering/auth0-envoy-authZ-authN/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/auth0-envoy-authZ-authN/AGENTS.md)
- [`tools/AGENTS.md`](../../../platform-engineering/auth0-envoy-authZ-authN/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
