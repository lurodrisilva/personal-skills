# langgraph-agent

> Building LangGraph agents.

Skill source: [`ai/langgraph-agent/SKILL.md`](../../../ai/langgraph-agent/SKILL.md) · Skill name: `langgraph-agent`

## What gets installed

- The skill: `ai/langgraph-agent/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Python 3.10+ with `langgraph` installed.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill langgraph-agent -g -a claude-code -y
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
npx skills list -g | grep langgraph-agent
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s langgraph-agent -y
```

## References

- [`SKILL.md`](../../../ai/langgraph-agent/SKILL.md)
- [`AGENTS.md`](../../../ai/langgraph-agent/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
