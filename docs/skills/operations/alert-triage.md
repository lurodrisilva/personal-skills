# alert-triage

> Read-first triage loop for Prometheus/Alertmanager alerts on Kubernetes.

Skill source: [`operations/alert-triage/SKILL.md`](../../../operations/alert-triage/SKILL.md) · Skill name: `alert-triage`

## What gets installed

- The skill: `operations/alert-triage/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Read access to the Prometheus rules and Alertmanager, and to the control-plane audit log (on EKS, CloudWatch Logs with audit logging enabled).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill alert-triage -g -a claude-code -y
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
npx skills list -g | grep alert-triage
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s alert-triage -y
```

## References

- [`SKILL.md`](../../../operations/alert-triage/SKILL.md)
- [`AGENTS.md`](../../../operations/alert-triage/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
