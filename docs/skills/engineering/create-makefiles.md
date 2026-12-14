# create-makefiles

> Create, review and modify Makefiles with safe defaults, help targets and per-language templates.

Skill source: [`engineering/create-makefiles/SKILL.md`](../../../engineering/create-makefiles/SKILL.md) · Skill name: `create-makefiles`

## What gets installed

The `create-makefiles` skill: a single `SKILL.md` covering shell defaults, variables, pattern rules, phony targets, parallelism and templates for Go, Node, Python, .NET and C/C++.

## Prerequisites

- Claude Code, Node 18+ and git.
- `make` to run the Makefiles you author.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill create-makefiles -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

This skill has no subagents.

## Tools

This skill ships no tools.

## MCP servers

This skill does not use an MCP server.

## Verify

```bash
npx skills list -g | grep create-makefiles
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s create-makefiles -y
```

## References

- [`SKILL.md`](../../../engineering/create-makefiles/SKILL.md)
- [`AGENTS.md`](../../../engineering/create-makefiles/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
