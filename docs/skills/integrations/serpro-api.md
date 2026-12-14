# serpro-api

> Serpro Consulta CNPJ and Datavalid: official cadastral and identity validation for Brazilian onboarding.

Skill source: [`integrations/serpro-api/SKILL.md`](../../../integrations/serpro-api/SKILL.md) · Skill name: `serpro-api`

## What gets installed

- The skill: `integrations/serpro-api/SKILL.md` plus its `references/` files.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Serpro contract (Consulta CNPJ and/or Datavalid) with a Consumer Key/Secret pair.
- Serpro Consumer Key and Secret kept in a secret store, never in the repository.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill serpro-api -g -a claude-code -y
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
npx skills list -g | grep serpro-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s serpro-api -y
```

## References

- [`SKILL.md`](../../../integrations/serpro-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/serpro-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
