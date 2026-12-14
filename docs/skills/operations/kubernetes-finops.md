# kubernetes-finops

> FinOps on Kubernetes: allocating, understanding and optimizing the cost of containerized workloads on any cluster.

Skill source: [`operations/kubernetes-finops/SKILL.md`](../../../operations/kubernetes-finops/SKILL.md) · Skill name: `kubernetes-finops`

## What gets installed

- The skill: `SKILL.md` and read-only `tools/` scripts.
- Five subagents under `.claude/agents/`.

## Prerequisites

- Claude Code with skills and subagents support.
- `kubectl top` needs metrics-server; historical allocation needs Prometheus (SKILL.md line 119).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kubernetes-finops -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `k8s-cost-allocator` | Container cost model, OpenCost or Kubecost allocation, labeling, showback and chargeback. |
| `k8s-cost-autoscaler` | Workload scaling for cost and node efficiency. |
| `k8s-cost-governor` | ResourceQuota, LimitRange, admission policy, budgets and maturity. |
| `k8s-rightsizer` | Requests versus usage, QoS, VPA recommendations, Goldilocks, KRR. |
| `k8s-waste-hunter` | Idle and orphaned resources, found read-only. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/k8s-cost-allocator.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-cost-autoscaler.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-cost-governor.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-rightsizer.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-waste-hunter.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead for project scope. Restart Claude Code or run `/agents`.

## Tools

| Tool | What it does |
|---|---|
| `k8s-cost-allocation.sh` | Cost allocation view. |
| `k8s-idle-waste.sh` | Idle and orphaned resource scan (owned by `k8s-waste-hunter`). |
| `k8s-rightsizing-scan.sh` | Requested-versus-used scan (owned by `k8s-rightsizer`). |

All tools are read-only and already executable in the repository.

## MCP servers

SKILL.md ("MCP SURFACE", line 367) says there is no dedicated server and lists `kubernetes-mcp-server`, a Prometheus MCP, the Azure MCP Server and GitHub or ArgoCD MCP without install commands, so none is copied here.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep kubernetes-finops
ls ~/.claude/agents/ | grep -E "k8s-cost-allocator|k8s-cost-autoscaler|k8s-cost-governor|k8s-rightsizer|k8s-waste-hunter"
ls ~/.agents/skills/kubernetes-finops/tools/
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kubernetes-finops -y
rm ~/.claude/agents/k8s-cost-allocator.md
rm ~/.claude/agents/k8s-cost-autoscaler.md
rm ~/.claude/agents/k8s-cost-governor.md
rm ~/.claude/agents/k8s-rightsizer.md
rm ~/.claude/agents/k8s-waste-hunter.md
```

## References

- [`operations/kubernetes-finops/SKILL.md`](../../../operations/kubernetes-finops/SKILL.md)
- [`operations/kubernetes-finops/AGENTS.md`](../../../operations/kubernetes-finops/AGENTS.md)
- [`operations/kubernetes-finops/tools/AGENTS.md`](../../../operations/kubernetes-finops/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
