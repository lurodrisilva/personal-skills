# obsidian-brain

> An Obsidian vault as an LLM-maintained knowledge base.

Skill source: [`ai/obsidian-brain/SKILL.md`](../../../ai/obsidian-brain/SKILL.md) · Skill name: `obsidian-brain`

## What gets installed

- The skill: `ai/obsidian-brain/SKILL.md` and its `references/` folder.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- Obsidian (optional for viewing — the vault is plain markdown).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill obsidian-brain -g -a claude-code -y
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
npx skills list -g | grep obsidian-brain
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s obsidian-brain -y
```

## References

- [`SKILL.md`](../../../ai/obsidian-brain/SKILL.md)
- [`AGENTS.md`](../../../ai/obsidian-brain/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
