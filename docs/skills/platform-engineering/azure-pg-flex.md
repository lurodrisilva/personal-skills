# azure-pg-flex

> Observability for Azure Database for PostgreSQL Flexible Server: metrics, alerting and governance, including why some metrics come back empty.

Skill source: [`platform-engineering/azure-pg-flex/SKILL.md`](../../../platform-engineering/azure-pg-flex/SKILL.md) · Skill name: `azure-pg-flex-observability`

## What gets installed

- The skill: `platform-engineering/azure-pg-flex/SKILL.md` and `azure-pg-flex-empty-metrics-expertise.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Azure CLI access to the Flexible Server resource to query.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill azure-pg-flex-observability -g -a claude-code -y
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
npx skills list -g | grep azure-pg-flex-observability
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s azure-pg-flex-observability -y
```

## References

- [`SKILL.md`](../../../platform-engineering/azure-pg-flex/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/azure-pg-flex/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
