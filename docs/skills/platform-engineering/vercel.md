# vercel

> Build on, deploy to, configure, automate, secure and troubleshoot Vercel end to end.

Skill source: [`platform-engineering/vercel/SKILL.md`](../../../platform-engineering/vercel/SKILL.md) · Skill name: `vercel`

## What gets installed

- The skill `vercel` (`SKILL.md`)
- 6 subagents
- 3 read-only tools
- MCP servers: 1 (third-party)

## Prerequisites

- Vercel CLI (`vercel`) and a Vercel account
- `VERCEL_TOKEN` (and `VERCEL_TEAM_ID` for teams) for the read-only tools; `curl` and `jq`

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill vercel -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `vercel-cli-api-automator` | CLI, CI, REST API, `@vercel/sdk`, tokens, OIDC |
| `vercel-domains-router` | Domains, DNS, certificates, routing rules |
| `vercel-functions-engineer` | Functions, Fluid compute, middleware, caching, crons, storage |
| `vercel-mcp-ai-integrator` | Vercel MCP server and AI Gateway |
| `vercel-observability-securer` | Logs, drains, protection, WAF, RBAC, audit |
| `vercel-project-deployer` | Projects, environments, builds, promote and rollback |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/vercel-cli-api-automator.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-domains-router.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-functions-engineer.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-mcp-ai-integrator.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-observability-securer.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-project-deployer.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/vercel-project-status.sh` | `GET /v2/user`, project card, recent deployments |
| `tools/vercel-env-audit.sh` | Env var keys, types and targets only (needs `jq`) |
| `tools/vercel-domain-dns-check.sh` | Project domains and config check; optional `dig` |

## MCP servers

Copied verbatim from [SKILL.md](../../../platform-engineering/vercel/SKILL.md) lines 739-743:

```bash
# Claude Code
claude mcp add --transport http vercel https://mcp.vercel.com   # then /mcp to auth
# Cursor (.cursor/mcp.json)
{ "mcpServers": { "vercel": { "url": "https://mcp.vercel.com" } } }
# Quick setup for supported clients
npx -y add-mcp https://mcp.vercel.com -g
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep vercel
ls ~/.claude/agents/ | grep -E 'vercel-cli-api-automator|vercel-domains-router|vercel-functions-engineer|vercel-mcp-ai-integrator|vercel-observability-securer|vercel-project-deployer'
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s vercel -y
rm ~/.claude/agents/vercel-cli-api-automator.md
rm ~/.claude/agents/vercel-domains-router.md
rm ~/.claude/agents/vercel-functions-engineer.md
rm ~/.claude/agents/vercel-mcp-ai-integrator.md
rm ~/.claude/agents/vercel-observability-securer.md
rm ~/.claude/agents/vercel-project-deployer.md
claude mcp remove vercel -s user
```

## References

- [SKILL.md](../../../platform-engineering/vercel/SKILL.md)
- [AGENTS.md](../../../platform-engineering/vercel/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/vercel/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
