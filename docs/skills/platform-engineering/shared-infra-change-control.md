# shared-infra-change-control

> Change control for infrastructure shared by staging and production.

Skill source: [`platform-engineering/shared-infra-change-control/SKILL.md`](../../../platform-engineering/shared-infra-change-control/SKILL.md) · Skill name: `shared-infra-change-control`

## What gets installed

- The skill: `platform-engineering/shared-infra-change-control/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- `git` and the GitHub CLI (`gh`) for the merge commands the skill shows; Terraform or a GitOps controller where the change lands.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill shared-infra-change-control -g -a claude-code -y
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
npx skills list -g | grep shared-infra-change-control
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s shared-infra-change-control -y
```

## References

- [`SKILL.md`](../../../platform-engineering/shared-infra-change-control/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/shared-infra-change-control/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
