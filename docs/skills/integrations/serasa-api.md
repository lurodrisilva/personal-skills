# serasa-api

> Integration playbook for Serasa Experian, the Brazilian PJ credit bureau: Consulta CNPJ, Score Positivo PJ, negativações, with a Go `CreditBureau` adapter blueprint.

Skill source: [`integrations/serasa-api/SKILL.md`](../../../integrations/serasa-api/SKILL.md) · Skill name: `serasa-api`

## What gets installed

- The skill: `integrations/serasa-api/SKILL.md`, plus its `references/` (`api-reference.md`, `credit-integration.md`).
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Serasa Experian commercial contract with homologação access, and the usuário/senha credentials kept in a secret store, never in the repository.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill serasa-api -g -a claude-code -y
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
npx skills list -g | grep serasa-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s serasa-api -y
```

## References

- [`SKILL.md`](../../../integrations/serasa-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/serasa-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
