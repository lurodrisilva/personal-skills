# clicksign-api

> Electronic signature (Clicksign API v3): envelopes, signers, requirements, webhooks.

Skill source: [`integrations/clicksign-api/SKILL.md`](../../../integrations/clicksign-api/SKILL.md) · Skill name: `clicksign-api`

## What gets installed

- The skill: `integrations/clicksign-api/SKILL.md` plus its `references/` files.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Clicksign account and API access token (sandbox first).
- Clicksign access token and webhook secret kept in a secret store, never in the repository.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill clicksign-api -g -a claude-code -y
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
npx skills list -g | grep clicksign-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s clicksign-api -y
```

## References

- [`SKILL.md`](../../../integrations/clicksign-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/clicksign-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
