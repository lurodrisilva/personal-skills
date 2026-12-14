# dockerfile-instructions

> Write and review Dockerfiles and Containerfiles: BuildKit, multi-stage, buildx, multi-arch and distroless.

Skill source: [`engineering/dockerfile-instructions/SKILL.md`](../../../engineering/dockerfile-instructions/SKILL.md) · Skill name: `dockerfile-instructions`

## What gets installed

The `dockerfile-instructions` skill: a single `SKILL.md`.

## Prerequisites

- Claude Code, Node 18+ and git.
- Docker with BuildKit (`SKILL.md` line 45).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill dockerfile-instructions -g -a claude-code -y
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
npx skills list -g | grep dockerfile-instructions
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s dockerfile-instructions -y
```

## References

- [`SKILL.md`](../../../engineering/dockerfile-instructions/SKILL.md)
- [`AGENTS.md`](../../../engineering/dockerfile-instructions/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
