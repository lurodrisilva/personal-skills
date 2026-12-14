# golang-hex-clean

> Build Go hexagonal and clean architecture projects following Google, Uber and Effective Go style.

Skill source: [`engineering/golang-hex-clean/SKILL.md`](../../../engineering/golang-hex-clean/SKILL.md) · Skill name: `golang-hex-clean`

## What gets installed

The `golang-hex-clean` skill: a single `SKILL.md` covering aggregates, value objects, CQRS use cases and HTTP/gRPC adapters.

## Prerequisites

- Claude Code, Node 18+ and git.
- A Go toolchain; integration tests described in the skill need Docker.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill golang-hex-clean -g -a claude-code -y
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
npx skills list -g | grep golang-hex-clean
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s golang-hex-clean -y
```

## References

- [`SKILL.md`](../../../engineering/golang-hex-clean/SKILL.md)
- [`AGENTS.md`](../../../engineering/golang-hex-clean/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
