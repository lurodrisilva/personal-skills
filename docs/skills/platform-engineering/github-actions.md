# github-actions

> Guidance for writing and reviewing GitHub Actions workflows, composite and JavaScript actions, reusable workflows, caching, OIDC to cloud providers and build provenance.

Skill source: [`platform-engineering/github-actions/SKILL.md`](../../../platform-engineering/github-actions/SKILL.md) · Skill name: `github-actions`

## What gets installed

- The skill: `platform-engineering/github-actions/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A GitHub repository where the workflows will live.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill github-actions -g -a claude-code -y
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
npx skills list -g | grep github-actions
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s github-actions -y
```

## References

- [`SKILL.md`](../../../platform-engineering/github-actions/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/github-actions/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
