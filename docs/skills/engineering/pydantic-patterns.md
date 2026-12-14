# pydantic-patterns

> Pydantic v2 modelling, validation and serialization patterns.

Skill source: [`engineering/pydantic-patterns/SKILL.md`](../../../engineering/pydantic-patterns/SKILL.md) · Skill name: `pydantic-patterns`

## What gets installed

- The skill: `engineering/pydantic-patterns/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Python project using Pydantic v2 (or migrating from v1).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill pydantic-patterns -g -a claude-code -y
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
npx skills list -g | grep pydantic-patterns
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s pydantic-patterns -y
```

## References

- [`SKILL.md`](../../../engineering/pydantic-patterns/SKILL.md)
- [`AGENTS.md`](../../../engineering/pydantic-patterns/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
