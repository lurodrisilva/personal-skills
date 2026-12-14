# jucesp-api

> JUCESP (Sao Paulo commercial registry) integration playbook: company registry lookups and onboarding validation.

Skill source: [`integrations/jucesp-api/SKILL.md`](../../../integrations/jucesp-api/SKILL.md) · Skill name: `jucesp-api`

## What gets installed

- The skill: `integrations/jucesp-api/SKILL.md`.
- References: `references/api-reference.md`, `references/onboarding-integration.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A JUCESP data-access contract or authorized intermediary, and its credentials stored in your secret store. Access terms are a business/legal matter outside this skill.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill jucesp-api -g -a claude-code -y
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
npx skills list -g | grep jucesp-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s jucesp-api -y
```

## References

- [`SKILL.md`](../../../integrations/jucesp-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/jucesp-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
