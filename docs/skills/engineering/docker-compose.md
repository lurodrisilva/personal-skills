# docker-compose

> Docker Compose for multi-service local development.

Skill source: [`engineering/docker-compose/SKILL.md`](../../../engineering/docker-compose/SKILL.md) · Skill name: `docker-compose-patterns`

## What gets installed

- The skill: `engineering/docker-compose/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Docker Engine or Docker Desktop with the `docker compose` (v2) plugin.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill docker-compose-patterns -g -a claude-code -y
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
npx skills list -g | grep docker-compose-patterns
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s docker-compose-patterns -y
```

## References

- [`SKILL.md`](../../../engineering/docker-compose/SKILL.md)
- [`AGENTS.md`](../../../engineering/docker-compose/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
