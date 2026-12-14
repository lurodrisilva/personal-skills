# addons-and-building-blocks

> Guidance for Kubernetes platform-engineering workspaces that ship baseline addons (ArgoCD App-of-Apps `base_chart/` plus per-addon `addon_charts/*`) and building blocks (application Helm charts built on a shared library chart).

Skill source: [`platform-engineering/addons-and-building-blocks/SKILL.md`](../../../platform-engineering/addons-and-building-blocks/SKILL.md) · Skill name: `addons-and-building-blocks`

## What gets installed

- The skill: `platform-engineering/addons-and-building-blocks/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Helm and an Argo CD based platform workspace to author against.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill addons-and-building-blocks -g -a claude-code -y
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
npx skills list -g | grep addons-and-building-blocks
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s addons-and-building-blocks -y
```

## References

- [`SKILL.md`](../../../platform-engineering/addons-and-building-blocks/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/addons-and-building-blocks/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
