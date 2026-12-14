# kubernetes-security

> Harden Kubernetes: control plane, RBAC, supply chain and admission, zero-trust networking, runtime threats.

Skill source: [`security/kubernetes-security/SKILL.md`](../../../security/kubernetes-security/SKILL.md) · Skill name: `kubernetes-security`

## What gets installed

The `kubernetes-security` skill, five subagents and five read-only audit scripts.

## Prerequisites

- Claude Code, Node 18+ and git.
- `bash` and `kubectl` with cluster-reader RBAC for the scripts.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kubernetes-security -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `k8s-cluster-hardener` | Control plane, kubelet, etcd encryption, secrets, CIS and kube-bench. |
| `k8s-rbac-iam-auditor` | Least-privilege RBAC and workload identity. |
| `k8s-supplychain-admission` | Scan, sign, SLSA, Pod Security, admission policy engines. |
| `k8s-network-zerotrust` | Default-deny, Calico and Cilium, mTLS. |
| `k8s-runtime-threat` | Falco, Tetragon, drift, incident response. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cd personal-skills/.claude/agents
cp k8s-cluster-hardener.md k8s-rbac-iam-auditor.md k8s-supplychain-admission.md k8s-network-zerotrust.md k8s-runtime-threat.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
|---|---|
| `rbac-audit.sh` | Cluster-admin bindings, wildcard rules, escalate/bind/impersonate. |
| `psa-coverage.sh` | Namespaces without hardened Pod Security enforcement. |
| `netpol-coverage.sh` | Namespaces with pods but no NetworkPolicy. |
| `privileged-workloads.sh` | Host namespaces, privileged containers, hostPath. |
| `image-provenance.sh` | Mutable tags and `:latest` versus `@sha256` digests. |

All are read-only.

## MCP servers

This skill does not use an MCP server.

## Verify

```bash
npx skills list -g | grep kubernetes-security
ls ~/.claude/agents/k8s-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kubernetes-security -y
rm ~/.claude/agents/k8s-cluster-hardener.md ~/.claude/agents/k8s-rbac-iam-auditor.md ~/.claude/agents/k8s-supplychain-admission.md ~/.claude/agents/k8s-network-zerotrust.md ~/.claude/agents/k8s-runtime-threat.md
```

## References

- [`SKILL.md`](../../../security/kubernetes-security/SKILL.md)
- [`AGENTS.md`](../../../security/kubernetes-security/AGENTS.md)
- [`tools/AGENTS.md`](../../../security/kubernetes-security/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
