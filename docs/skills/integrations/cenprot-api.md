# cenprot-api

> Integration playbook for the national protest lookup (CenProt / IEPTB) via Direct Data, with a Go adapter blueprint for the protest-registry half of a `CreditBureau` port.

Skill source: [`integrations/cenprot-api/SKILL.md`](../../../integrations/cenprot-api/SKILL.md) · Skill name: `cenprot-api`

## What gets installed

- The skill: `integrations/cenprot-api/SKILL.md`, plus its `references/` (`api-reference.md`, `credit-integration.md`).
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Direct Data account/contract (pay-per-use) and its token kept in a secret store, never in the repository.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill cenprot-api -g -a claude-code -y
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
npx skills list -g | grep cenprot-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s cenprot-api -y
```

## References

- [`SKILL.md`](../../../integrations/cenprot-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/cenprot-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
