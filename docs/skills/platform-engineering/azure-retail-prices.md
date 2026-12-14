# azure-retail-prices

> Guidance for code that reads prices from the public, unauthenticated Azure Retail Prices REST API (`https://prices.azure.com/api/retail/prices`).

Skill source: [`platform-engineering/azure-retail-prices/SKILL.md`](../../../platform-engineering/azure-retail-prices/SKILL.md) · Skill name: `azure-retail-prices`

## What gets installed

- The skill: `platform-engineering/azure-retail-prices/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Network access to the public Azure Retail Prices API; no authentication is needed.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill azure-retail-prices -g -a claude-code -y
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
npx skills list -g | grep azure-retail-prices
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s azure-retail-prices -y
```

## References

- [`SKILL.md`](../../../platform-engineering/azure-retail-prices/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/azure-retail-prices/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
