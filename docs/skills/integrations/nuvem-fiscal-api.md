# nuvem-fiscal-api

> Nuvem Fiscal integration playbook: NF-e consultation and Distribuicao DF-e to validate notes backing receivables anticipation.

Skill source: [`integrations/nuvem-fiscal-api/SKILL.md`](../../../integrations/nuvem-fiscal-api/SKILL.md) · Skill name: `nuvem-fiscal-api`

## What gets installed

- The skill: `integrations/nuvem-fiscal-api/SKILL.md`.
- References: `references/api-reference.md`, `references/receivables-integration.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Nuvem Fiscal account with OAuth2 client credentials, the company registered with its A1 digital certificate uploaded, and the credentials stored in your secret store.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill nuvem-fiscal-api -g -a claude-code -y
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
npx skills list -g | grep nuvem-fiscal-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s nuvem-fiscal-api -y
```

## References

- [`SKILL.md`](../../../integrations/nuvem-fiscal-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/nuvem-fiscal-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
