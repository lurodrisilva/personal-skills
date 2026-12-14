# aws-cli

> Guidance for driving AWS through the AWS CLI, including authentication, output shaping and automation.

Skill source: [`platform-engineering/aws-cli/SKILL.md`](../../../platform-engineering/aws-cli/SKILL.md) · Skill name: `aws-cli`

## What gets installed

- The skill: `platform-engineering/aws-cli/SKILL.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- AWS CLI installed and credentials configured for the account you work against.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill aws-cli -g -a claude-code -y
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
npx skills list -g | grep aws-cli
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s aws-cli -y
```

## References

- [`SKILL.md`](../../../platform-engineering/aws-cli/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/aws-cli/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
