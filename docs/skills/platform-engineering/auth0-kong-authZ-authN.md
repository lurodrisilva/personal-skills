# auth0-kong-authZ-authN

> Guidance for authentication and authorization at a Kong API Gateway fronted by Auth0 as the OIDC identity provider, centred on the Kong Gateway Enterprise `openid-connect` plugin.

Skill source: [`platform-engineering/auth0-kong-authZ-authN/SKILL.md`](../../../platform-engineering/auth0-kong-authZ-authN/SKILL.md) · Skill name: `auth0-kong-authz-authn`

## What gets installed

- The skill: `platform-engineering/auth0-kong-authZ-authN/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Kong Gateway Enterprise and an Auth0 tenant to apply the guidance to.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill auth0-kong-authz-authn -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

This skill has no subagents.

## Tools

This skill ships no tools.

## MCP servers

This skill does not use an MCP server.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep auth0-kong-authz-authn
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s auth0-kong-authz-authn -y
```

## References

- [`SKILL.md`](../../../platform-engineering/auth0-kong-authZ-authN/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/auth0-kong-authZ-authN/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
