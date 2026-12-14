# kubernetes-networking

> Kubernetes networking model, CNI mechanics and Calico (dataplanes, IPAM, BGP, policy, troubleshooting).

Skill source: [`networking/kubernetes-networking/SKILL.md`](../../../networking/kubernetes-networking/SKILL.md) · Skill name: `kubernetes-networking`

## What gets installed

The `kubernetes-networking` skill and five subagents.

## Prerequisites

- Claude Code, Node 18+ and git.
- `kubectl` access to a cluster, and `calicoctl` for Calico work.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kubernetes-networking -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `k8s-network-fundamentals` | Network model, CNI, Services and kube-proxy, CoreDNS, dual-stack. |
| `calico-architect` | Felix, BIRD, Typha, dataplanes, Tigera operator. |
| `calico-ipam-bgp` | IP pools, BGP, encapsulation. |
| `calico-policy-author` | NetworkPolicy and GlobalNetworkPolicy, tiers, host endpoints. |
| `calico-troubleshooter` | calicoctl node, BGP and IPAM checks, MTU, eBPF, Typha. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/calico-*.md personal-skills/.claude/agents/k8s-network-fundamentals.md ~/.claude/agents/

# shared skills named in the orchestration table: kubernetes-security (policy strategy), kubernetes-operations (live fault debugging)
```

## Tools

This skill ships no tools.

## MCP servers

This skill does not use an MCP server.

## Verify

```bash
npx skills list -g | grep kubernetes-networking
ls ~/.claude/agents/calico-*.md
ls ~/.claude/agents/k8s-network-fundamentals.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kubernetes-networking -y
rm ~/.claude/agents/calico-*.md
rm ~/.claude/agents/k8s-network-fundamentals.md
```

## References

- [`SKILL.md`](../../../networking/kubernetes-networking/SKILL.md)
- [`AGENTS.md`](../../../networking/kubernetes-networking/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
