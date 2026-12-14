# kubernetes-operations

> Day-2 / SRE operation of Kubernetes clusters and workloads: triage, rollouts, scheduling, autoscaling, networking, storage and security operations.

Skill source: [`operations/kubernetes-operations/SKILL.md`](../../../operations/kubernetes-operations/SKILL.md) · Skill name: `kubernetes-operations`

## What gets installed

- The skill: `SKILL.md` (no tools).
- Five subagents under `.claude/agents/`.

## Prerequisites

- Claude Code with skills and subagents support.
- `metrics-server` is a prerequisite for `kubectl top` and CPU or memory HPA (SKILL.md line 295).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kubernetes-operations -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `k8s-autoscaling-engineer` | HPA, VPA, Cluster Autoscaler versus Karpenter, KEDA, metrics-server. |
| `k8s-cluster-operator` | Requests and QoS, quotas, scheduling, PDBs, drains, upgrades. |
| `k8s-network-storage` | Services, DNS, NetworkPolicy, Ingress and Gateway API; PV, PVC, StorageClass. |
| `k8s-security-rbac` | RBAC, ServiceAccount tokens, Pod Security Admission, securityContext. |
| `k8s-workload-troubleshooter` | CrashLoopBackOff, OOMKilled, rollouts, probes and similar pod failures. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/k8s-autoscaling-engineer.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-cluster-operator.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-network-storage.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-security-rbac.md ~/.claude/agents/
cp personal-skills/.claude/agents/k8s-workload-troubleshooter.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead for project scope. Restart Claude Code or run `/agents`.

## Tools

This skill ships no tools.

## MCP servers

This skill does not use an MCP server.

## Verify

```bash
npx skills list -g | grep kubernetes-operations
ls ~/.claude/agents/ | grep -E "k8s-autoscaling-engineer|k8s-cluster-operator|k8s-network-storage|k8s-security-rbac|k8s-workload-troubleshooter"
grep -n "metrics-server" ~/.agents/skills/kubernetes-operations/SKILL.md | head -3
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kubernetes-operations -y
rm ~/.claude/agents/k8s-autoscaling-engineer.md
rm ~/.claude/agents/k8s-cluster-operator.md
rm ~/.claude/agents/k8s-network-storage.md
rm ~/.claude/agents/k8s-security-rbac.md
rm ~/.claude/agents/k8s-workload-troubleshooter.md
```

## References

- [`operations/kubernetes-operations/SKILL.md`](../../../operations/kubernetes-operations/SKILL.md)
- [`operations/kubernetes-operations/AGENTS.md`](../../../operations/kubernetes-operations/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
