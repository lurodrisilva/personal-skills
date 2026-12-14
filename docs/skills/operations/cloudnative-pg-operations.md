# cloudnative-pg-operations

> Day-2 operations for CloudNativePG (CNPG) PostgreSQL clusters on Kubernetes.

Skill source: [`operations/cloudnative-pg-operations/SKILL.md`](../../../operations/cloudnative-pg-operations/SKILL.md) · Skill name: `cloudnative-pg-operations`

## What gets installed

- The skill: `operations/cloudnative-pg-operations/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Kubernetes cluster running the CloudNativePG operator, and `kubectl` with the `cnpg` plugin for the commands the skill shows.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill cloudnative-pg-operations -g -a claude-code -y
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
npx skills list -g | grep cloudnative-pg-operations
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s cloudnative-pg-operations -y
```

## References

- [`SKILL.md`](../../../operations/cloudnative-pg-operations/SKILL.md)
- [`AGENTS.md`](../../../operations/cloudnative-pg-operations/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
