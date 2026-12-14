# dotnet-hex-clean

> Build .NET Clean Architecture projects (Ardalis template): aggregates, value objects, CQRS, FastEndpoints, Vogen, Mediator and EF Core.

Skill source: [`engineering/dotnet-hex-clean/SKILL.md`](../../../engineering/dotnet-hex-clean/SKILL.md) · Skill name: `dotnet-clean-arch`

## What gets installed

The `dotnet-clean-arch` skill (directory `dotnet-hex-clean`): a single `SKILL.md`.

## Prerequisites

- Claude Code, Node 18+ and git.
- The .NET SDK for the projects you build.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill dotnet-clean-arch -g -a claude-code -y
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
npx skills list -g | grep dotnet-clean-arch
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s dotnet-clean-arch -y
```

## References

- [`SKILL.md`](../../../engineering/dotnet-hex-clean/SKILL.md)
- [`AGENTS.md`](../../../engineering/dotnet-hex-clean/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
