# opencost

> Install, configure, query, integrate and troubleshoot OpenCost, the CNCF project that measures and allocates Kubernetes and cloud cost.

Skill source: [`platform-engineering/opencost/SKILL.md`](../../../platform-engineering/opencost/SKILL.md) · Skill name: `opencost`

## What gets installed

- The skill `opencost` (`SKILL.md`)
- 5 subagents
- 3 read-only tools
- MCP servers: 1 (third-party, built into the OpenCost Helm chart)

## Prerequisites

- A Kubernetes cluster, `kubectl` and Helm; see the Prerequisites section of SKILL.md (line 208)
- A Prometheus that OpenCost can query
- `curl` for the read-only tools

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill opencost -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `opencost-api-analyst` | Allocation, assets and cloudCost queries, `kubectl cost` |
| `opencost-cloud-integrator` | Cloud billing integration and custom pricing |
| `opencost-export-integrator` | CSV and Parquet export, carbon costs, plugins, MCP server |
| `opencost-installer` | Helm install, ports, Prometheus scrape, multi-cluster |
| `opencost-troubleshooter` | Failure decision trees and diagnostics |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/opencost-*.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/opencost-health.sh` | Deployment, pod and service state, cloud-costs secret presence, log head, a sample allocation query |
| `tools/opencost-pricing-check.sh` | Prometheus instant queries such as `node_cpu_hourly_cost` |
| `tools/opencost-allocation-summary.sh` | One `/allocation` GET via port-forward, summarized |

## MCP servers

OpenCost serves an MCP server over HTTP on port 8081 with tools `get_allocation_costs`, `get_asset_costs`, `get_cloud_costs`. SKILL.md gives no `claude mcp add` command, only this client config, copied verbatim from [SKILL.md](../../../platform-engineering/opencost/SKILL.md) lines 924-928:

```json
{
  "mcpServers": {
    "opencost": { "type": "http", "url": "http://localhost:8081" }
  }
}
```

The docs do not label the server read-only; SKILL.md says to expose it in-cluster or by port-forward only.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep opencost
ls ~/.claude/agents/ | grep -E 'opencost-'
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s opencost -y
rm ~/.claude/agents/opencost-*.md
```

## References

- [SKILL.md](../../../platform-engineering/opencost/SKILL.md)
- [AGENTS.md](../../../platform-engineering/opencost/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/opencost/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
