# asaas-api

> Integration playbook for the Asaas API (v3): boleto issuing, webhooks, sub-accounts and Pix, with a Go adapter blueprint.

Skill source: [`integrations/asaas-api/SKILL.md`](../../../integrations/asaas-api/SKILL.md) · Skill name: `asaas-api`

## What gets installed

- The skill: `integrations/asaas-api/SKILL.md`, plus its `references/` (`api-reference.md`, `go-integration.md`).
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- An Asaas account (sandbox for development, production for real charges) and an API key kept in a secret store, never in the repository.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill asaas-api -g -a claude-code -y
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
npx skills list -g | grep asaas-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s asaas-api -y
```

## References

- [`SKILL.md`](../../../integrations/asaas-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/asaas-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
