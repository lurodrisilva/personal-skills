# helm-chart-packages

> Author, package, publish and sign Helm charts, including OCI registries, hooks, tests and library charts.

Skill source: [`platform-engineering/helm-chart-packages/SKILL.md`](../../../platform-engineering/helm-chart-packages/SKILL.md) · Skill name: `helm-chart-packages`

## What gets installed

- The skill `helm-chart-packages` (`SKILL.md`)
- No subagents
- No tools
- MCP servers: none

## Prerequisites

- Helm 3 on `PATH`
- A Kubernetes cluster or registry only if you install or push charts

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill helm-chart-packages -g -a claude-code -y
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
npx skills list -g | grep helm-chart-packages
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s helm-chart-packages -y
```

## References

- [SKILL.md](../../../platform-engineering/helm-chart-packages/SKILL.md)
- [AGENTS.md](../../../platform-engineering/helm-chart-packages/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
