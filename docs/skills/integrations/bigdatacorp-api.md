# bigdatacorp-api

> BigDataCorp datasets-on-demand: low-cost company, QSA and UBO enrichment for Brazilian onboarding.

Skill source: [`integrations/bigdatacorp-api/SKILL.md`](../../../integrations/bigdatacorp-api/SKILL.md) · Skill name: `bigdatacorp-api`

## What gets installed

- The skill: `integrations/bigdatacorp-api/SKILL.md` plus its `references/` files.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- BigDataCorp account with an AccessToken and TokenId.
- BigDataCorp AccessToken and TokenId kept in a secret store, never in the repository.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill bigdatacorp-api -g -a claude-code -y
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
npx skills list -g | grep bigdatacorp-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s bigdatacorp-api -y
```

## References

- [`SKILL.md`](../../../integrations/bigdatacorp-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/bigdatacorp-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
