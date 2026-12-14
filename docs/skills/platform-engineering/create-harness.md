# create-harness

> Scaffolds a new Claude Code agent harness: a versioned monorepo of canonical skills, MCP servers, sub-agents and a knowledge vault, plus a workspace of product repos synced into `.claude/` by `bin/harness sync`.

Skill source: [`platform-engineering/create-harness/SKILL.md`](../../../platform-engineering/create-harness/SKILL.md) · Skill name: `create-harness`

## What gets installed

- The skill: `platform-engineering/create-harness/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Claude Code, Git, and access to the repositories the harness will contain.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill create-harness -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

This skill has no subagents.

## Tools

This skill ships no tools.

## MCP servers

This skill does not install an MCP server. It scaffolds the harness's own MCP configuration: `mcp/servers.json` is the canonical list (`platform-engineering/create-harness/SKILL.md` line 36) and the interview asks which of linear, github, context7 and figma to enable (line 72).

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep create-harness
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s create-harness -y
```

## References

- [`SKILL.md`](../../../platform-engineering/create-harness/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/create-harness/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
