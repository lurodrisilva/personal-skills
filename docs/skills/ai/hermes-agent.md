# hermes-agent

> Install, configure, extend and operate Hermes Agent across six phases.

Skill source: [`ai/hermes-agent/SKILL.md`](../../../ai/hermes-agent/SKILL.md) · Skill name: `hermes-agent`

## What gets installed

The `hermes-agent` skill, six subagents (one per phase A-F) and three read-only audit scripts.

## Prerequisites

- Claude Code, Node 18+ and git.
- Optional: the `hermes` CLI, `bash` and `curl` for the audit scripts.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill hermes-agent -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `hermes-installer-operator` | Phase A: install contract, CLI/TUI, worktrees, maintenance, cost hygiene. |
| `hermes-config-secrets` | Phase B: config split, profiles, distributions, secret sources, egress proxy. |
| `hermes-skills-memory-engineer` | Phase C: skills, hub, curator, memory, context files, SOUL.md. |
| `hermes-automation-gateway-engineer` | Phase D: cron, heartbeat, webhooks, hooks, gateway, dashboard, API server. |
| `hermes-provider-integrator` | Phase E: providers, routing, local LLMs, MCP client config, Python library. |
| `hermes-extension-developer` | Phase F: architecture and every plugin type, upstream changes. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/hermes-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
|---|---|
| `hermes-env-audit.sh` | Install and config-split audit: binary, version, `~/.hermes` contract, `.env` permissions. |
| `hermes-profile-inventory.sh` | Inventory of profiles, skills, cron jobs, MCP servers, plugins and memory file sizes (`HERMES_HOME`). |
| `hermes-surface-probe.sh` | Probes the dashboard (127.0.0.1:9119), API server (127.0.0.1:8642), gateway and egress status. |

All three are read-only.

## MCP servers

This skill does not register a repo-owned MCP server. MCP is Hermes client configuration (`SKILL.md` lines 186-204: `mcp_servers:` in the Hermes config, `hermes mcp add|test`, `hermes mcp serve`, and Hermes Cloud at `https://portal.nousresearch.com/mcp`). Configure it through the `hermes` CLI, not `claude mcp add`.

## Verify

```bash
npx skills list -g | grep hermes-agent
ls ~/.claude/agents/hermes-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s hermes-agent -y
rm ~/.claude/agents/hermes-*.md
```

## References

- [`SKILL.md`](../../../ai/hermes-agent/SKILL.md)
- [`AGENTS.md`](../../../ai/hermes-agent/AGENTS.md)
- [`tools/AGENTS.md`](../../../ai/hermes-agent/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
