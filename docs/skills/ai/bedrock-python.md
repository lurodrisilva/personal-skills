# bedrock-python

> Python code for Amazon Bedrock with boto3.

Skill source: [`ai/bedrock-python/SKILL.md`](../../../ai/bedrock-python/SKILL.md) · Skill name: `bedrock-python`

## What gets installed

- The skill: `ai/bedrock-python/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Python with `boto3`, AWS credentials, and Bedrock model access in the target region.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill bedrock-python -g -a claude-code -y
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
npx skills list -g | grep bedrock-python
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s bedrock-python -y
```

## References

- [`SKILL.md`](../../../ai/bedrock-python/SKILL.md)
- [`AGENTS.md`](../../../ai/bedrock-python/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
