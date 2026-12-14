# aws-finops

> FinOps on AWS: the FinOps Framework, the Well-Architected Cost Optimization pillar and FOCUS, plus the AWS cost toolchain (CUR 2.0, Data Exports, Cost Explorer, Budgets, Cost Anomaly Detection, Compute Optimizer and more).

Skill source: [`platform-engineering/aws-finops/SKILL.md`](../../../platform-engineering/aws-finops/SKILL.md) · Skill name: `aws-finops`

## What gets installed

- The skill: `platform-engineering/aws-finops/SKILL.md`, plus its `tools/` directory.
- 5 subagents.
- 3 read-only tools.
- No repo-owned MCP server.

## Prerequisites

- AWS CLI and credentials with read access to billing and Cost Explorer for the bundled tools (Cost Explorer API calls are billed per request).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill aws-finops -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
| --- | --- |
| `aws-finops-budget-forecaster` | Budgets, forecasts, anomaly response and unit economics. |
| `aws-finops-cost-allocator` | Data ingestion (Data Exports, CUR 2.0), cost allocation tags and reporting. |
| `aws-finops-governance-lead` | Guardrails (SCPs, tag policies), chargeback, maturity and cadence. |
| `aws-finops-rate-optimizer` | Savings Plans, Reserved Instances, Spot and Graviton commitment decisions. |
| `aws-finops-usage-optimizer` | Rightsizing, waste cleanup, scheduling and storage optimization. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/aws-finops-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
| --- | --- |
| `aws-cost-summary.sh` | Top spend by service and linked account. |
| `aws-waste-finder.sh` | Finds unattached EBS volumes, unassociated Elastic IPs, stopped EC2, aged snapshots and load balancers in one Region. |
| `aws-commitment-coverage.sh` | Savings Plans and Reserved Instance coverage and utilization, plus Cost Optimization Hub. |

All tools are read-only. Review a script before running it, for example `bash platform-engineering/aws-finops/tools/aws-cost-summary.sh`. See [`tools/AGENTS.md`](../../../platform-engineering/aws-finops/tools/AGENTS.md).

## MCP servers

AWS MCP servers (AWS Labs cost and billing, Cost Explorer), the AWS FinOps Agent (preview), kubernetes-mcp-server in `--read-only` mode and GitHub MCP read toolsets. The skill names them in its "MCP SURFACE (read-only)" section (`platform-engineering/aws-finops/SKILL.md` line 455) but gives no install commands, so this page does not invent one.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep aws-finops
ls ~/.claude/agents/aws-finops-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s aws-finops -y
rm ~/.claude/agents/aws-finops-*.md
```

## References

- [`SKILL.md`](../../../platform-engineering/aws-finops/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/aws-finops/AGENTS.md)
- [`tools/AGENTS.md`](../../../platform-engineering/aws-finops/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
