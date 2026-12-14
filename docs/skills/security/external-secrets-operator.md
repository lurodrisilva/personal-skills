# external-secrets-operator

> Delivering AWS Secrets Manager secrets to Kubernetes pods with the External Secrets Operator.

Skill source: [`security/external-secrets-operator/SKILL.md`](../../../security/external-secrets-operator/SKILL.md) · Skill name: `external-secrets-operator`

## What gets installed

- The skill: `security/external-secrets-operator/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Kubernetes cluster with the External Secrets Operator installed and an IAM role for its controller that can read the secrets.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill external-secrets-operator -g -a claude-code -y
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
npx skills list -g | grep external-secrets-operator
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s external-secrets-operator -y
```

## References

- [`SKILL.md`](../../../security/external-secrets-operator/SKILL.md)
- [`AGENTS.md`](../../../security/external-secrets-operator/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
