# supermemory

> Add Supermemory long-term memory: ingestion, retrieval, SDKs, platform surfaces and agent memory design.

Skill source: [`ai/supermemory/SKILL.md`](../../../ai/supermemory/SKILL.md) · Skill name: `supermemory`

## What gets installed

The `supermemory` skill, five phase subagents and three read-only scripts.

## Prerequisites

- Claude Code, Node 18+ and git.
- A Supermemory API key in `SUPERMEMORY_API_KEY` for the probes (`SUPERMEMORY_BASE_URL` for self-hosted).
- `curl` and `jq`.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill supermemory -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `supermemory-ingestion-engineer` | Phase A: ingestion, data model, containerTags, connectors, org settings. |
| `supermemory-retrieval-engineer` | Phase B: search, filters, profiles, memory lifecycle. |
| `supermemory-sdk-integrator` | Phase C: TS and Python SDKs, `@supermemory/tools`, framework wiring. |
| `supermemory-platform-operator` | Phase D: MCP, plugins, self-hosting, API keys, billing. |
| `supermemory-agentic-architect` | Phase E: designing memory into agentic workflows. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/supermemory-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
|---|---|
| `supermemory-api-probe.sh` | Read-only GETs of settings, container tags and processing documents. |
| `supermemory-search-probe.sh` | One POST `/v4/search` (env `Q`, `TAG`). |
| `supermemory-config-audit.sh` | Local file reads only: SDK deps, `@supermemory/tools` version, env usage, hardcoded keys, MCP entries. No network. |

All three are read-only.

## MCP servers

Third-party hosted Memory MCP (OAuth, no API key), from `SKILL.md` lines 250-265. The skill documents it as client configuration, not as a `claude mcp add` command:

```json
{ "mcpServers": { "supermemory": { "url": "https://mcp.supermemory.ai/mcp" } } }
```

The Docs MCP is `https://supermemory.ai/docs/mcp`. The Claude Code plugin is installed inside Claude Code with `/plugin marketplace add supermemoryai/claude-supermemory`.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep supermemory
ls ~/.claude/agents/supermemory-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s supermemory -y
rm ~/.claude/agents/supermemory-*.md
```

## References

- [`SKILL.md`](../../../ai/supermemory/SKILL.md)
- [`AGENTS.md`](../../../ai/supermemory/AGENTS.md)
- [`tools/AGENTS.md`](../../../ai/supermemory/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
