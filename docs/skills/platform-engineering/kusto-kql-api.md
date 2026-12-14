# kusto-kql-api

> Author, review and debug anything that talks to a Kusto engine (ADX, Fabric Eventhouse, Log Analytics, Application Insights, Sentinel) over REST or KQL.

Skill source: [`platform-engineering/kusto-kql-api/SKILL.md`](../../../platform-engineering/kusto-kql-api/SKILL.md) · Skill name: `kusto-kql-api`

## What gets installed

- The skill `kusto-kql-api` (`SKILL.md`)
- No subagents
- No tools
- MCP servers: none

## Prerequisites

- Access to a Kusto-backed workspace or cluster and a credential for it

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kusto-kql-api -g -a claude-code -y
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
npx skills list -g | grep kusto-kql-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kusto-kql-api -y
```

## References

- [SKILL.md](../../../platform-engineering/kusto-kql-api/SKILL.md)
- [AGENTS.md](../../../platform-engineering/kusto-kql-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
