# azure-sre-agent

> Operating Azure SRE Agent (Preview), Microsoft's managed AI-assisted site-reliability agent, with a repo-scoped five-subagent team that mirrors its built-in surfaces.

Skill source: [`operations/azure-sre-agent/SKILL.md`](../../../operations/azure-sre-agent/SKILL.md) · Skill name: `azure-sre-agent`

## What gets installed

- The skill: `SKILL.md` (no tools).
- Five subagents under `.claude/agents/`, one per built-in Azure SRE Agent surface.

## Prerequisites

- Claude Code with skills and subagents support.
- Azure SRE Agent is in Preview (SKILL.md); access to it is on the Azure side.
- `azure-sre-rca` only proposes mitigations; a human approves any write.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill azure-sre-agent -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `azure-sre-architecture` | Resource topology, dependency and blast-radius mapping. Read-only. |
| `azure-sre-observability` | App Insights, Log Analytics (KQL), Grafana and Dynatrace (DQL) queries; signal correlation. |
| `azure-sre-rca` | Root-cause narrative and a proposed, gated mitigation (never auto-applied). |
| `azure-sre-scanning` | Scheduled security and compliance sweeps. Read-only. |
| `azure-sre-sourcecode` | Correlates incidents with deploys, config changes and source diffs (GitHub or Azure DevOps). |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/azure-sre-architecture.md ~/.claude/agents/
cp personal-skills/.claude/agents/azure-sre-observability.md ~/.claude/agents/
cp personal-skills/.claude/agents/azure-sre-rca.md ~/.claude/agents/
cp personal-skills/.claude/agents/azure-sre-scanning.md ~/.claude/agents/
cp personal-skills/.claude/agents/azure-sre-sourcecode.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead for project scope. Restart Claude Code or run `/agents`.

## Tools

This skill ships no tools.

## MCP servers

The skill describes an MCP connector model (Phase B, SKILL.md line 152) but records no third-party `claude mcp add`, `npx` or `uvx` install command, so none is copied here. Dynatrace context comes from the `dynatrace` skill's MCP surface.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep azure-sre-agent
ls ~/.claude/agents/ | grep -E "azure-sre-architecture|azure-sre-observability|azure-sre-rca|azure-sre-scanning|azure-sre-sourcecode"
grep -n "SUBAGENT ORCHESTRATION" ~/.agents/skills/azure-sre-agent/SKILL.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s azure-sre-agent -y
rm ~/.claude/agents/azure-sre-architecture.md
rm ~/.claude/agents/azure-sre-observability.md
rm ~/.claude/agents/azure-sre-rca.md
rm ~/.claude/agents/azure-sre-scanning.md
rm ~/.claude/agents/azure-sre-sourcecode.md
```

## References

- [`operations/azure-sre-agent/SKILL.md`](../../../operations/azure-sre-agent/SKILL.md)
- [`operations/azure-sre-agent/AGENTS.md`](../../../operations/azure-sre-agent/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
