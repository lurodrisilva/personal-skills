# azure-finops

> FinOps on Azure: Cost Management exports in FOCUS format, allocation, budgets, rate optimization, waste cleanup and governance.

Skill source: [`platform-engineering/azure-finops/SKILL.md`](../../../platform-engineering/azure-finops/SKILL.md) · Skill name: `azure-finops`

## What gets installed

- The skill: `platform-engineering/azure-finops/SKILL.md`, plus its `tools/` directory.
- 5 subagents.
- 3 read-only tools.
- No repo-owned MCP server.

## Prerequisites

- Azure CLI with the `resource-graph` and `costmanagement` extensions, and Cost Management Reader plus Reader roles for the bundled tools.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill azure-finops -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
| --- | --- |
| `finops-budget-forecaster` | Budgets, forecasts, anomaly response and unit economics. |
| `finops-cost-allocator` | FOCUS exports, tag strategy, hierarchy and reporting. |
| `finops-governance-lead` | Azure Policy guardrails, chargeback, maturity and cadence. |
| `finops-rate-optimizer` | Reservations, Savings Plans, Spot and Azure Hybrid Benefit decisions. |
| `finops-usage-optimizer` | Rightsizing, orphaned resources, scheduling and AKS cost split. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/finops-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
| --- | --- |
| `azure-cost-summary.sh` | Cost summary from Cost Management. |
| `azure-waste-finder.sh` | Finds waste with Azure Resource Graph queries. |
| `azure-commitment-coverage.sh` | Commitment coverage using Advisor and Azure Hybrid Benefit. |

All tools are read-only. Review a script before running it, for example `bash platform-engineering/azure-finops/tools/azure-cost-summary.sh`. See [`tools/AGENTS.md`](../../../platform-engineering/azure-finops/tools/AGENTS.md).

## MCP servers

The skill's "MCP SURFACE (read-only)" section (`platform-engineering/azure-finops/SKILL.md` line 426) names the Azure MCP Server (`azure-mcp`, needs Cost Management Reader and Reader), kubernetes-mcp-server in `--read-only` mode and GitHub or Azure DevOps MCP read access. It gives no install commands, so this page does not invent one.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep azure-finops
ls ~/.claude/agents/finops-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s azure-finops -y
rm ~/.claude/agents/finops-*.md
```

## References

- [`SKILL.md`](../../../platform-engineering/azure-finops/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/azure-finops/AGENTS.md)
- [`tools/AGENTS.md`](../../../platform-engineering/azure-finops/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
