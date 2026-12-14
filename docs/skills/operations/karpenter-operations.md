# karpenter-operations

> Installing, operating, tuning and troubleshooting Karpenter, the just-in-time node autoscaler, on Amazon EKS and Azure AKS (including Node Auto Provisioning).

Skill source: [`operations/karpenter-operations/SKILL.md`](../../../operations/karpenter-operations/SKILL.md) · Skill name: `karpenter-operations`

## What gets installed

- The skill: `SKILL.md` and read-only `tools/` scripts.
- Five subagents under `.claude/agents/`.

## Prerequisites

- Claude Code with skills and subagents support.
- `kubectl` access to an EKS or AKS cluster for the tools to inspect.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill karpenter-operations -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `karpenter-installer` | Install, enable, upgrade and bootstrap on EKS or AKS; migrations. |
| `karpenter-nodepool-designer` | NodePool design: requirements, capacity type, limits, weight. |
| `karpenter-nodeclass-author` | EC2NodeClass and AKSNodeClass authoring. |
| `karpenter-disruption-operator` | Consolidation, drift, budgets, interruption handling. |
| `karpenter-troubleshooter` | Decision trees for provisioning, termination and NAP failures. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/karpenter-installer.md ~/.claude/agents/
cp personal-skills/.claude/agents/karpenter-nodepool-designer.md ~/.claude/agents/
cp personal-skills/.claude/agents/karpenter-nodeclass-author.md ~/.claude/agents/
cp personal-skills/.claude/agents/karpenter-disruption-operator.md ~/.claude/agents/
cp personal-skills/.claude/agents/karpenter-troubleshooter.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead for project scope. Restart Claude Code or run `/agents`.

## Tools

| Tool | What it does |
|---|---|
| `disruption-blockers.sh` | Finds what blocks node disruption. |
| `karpenter-health.sh` | Karpenter health check. |
| `nodepool-capacity.sh` | NodePool capacity view. |

All tools are read-only and already executable in the repository.

## MCP servers

SKILL.md ("MCP SURFACE", line 498) states there is no official Karpenter MCP server and warns not to wire a fabricated one. It lists `kubernetes-mcp-server` (`--read-only`), the AWS MCP Server and the Azure MCP Server without install commands, so none is copied here.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep karpenter-operations
ls ~/.claude/agents/ | grep -E "karpenter-installer|karpenter-nodepool-designer|karpenter-nodeclass-author|karpenter-disruption-operator|karpenter-troubleshooter"
ls ~/.agents/skills/karpenter-operations/tools/
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s karpenter-operations -y
rm ~/.claude/agents/karpenter-installer.md
rm ~/.claude/agents/karpenter-nodepool-designer.md
rm ~/.claude/agents/karpenter-nodeclass-author.md
rm ~/.claude/agents/karpenter-disruption-operator.md
rm ~/.claude/agents/karpenter-troubleshooter.md
```

## References

- [`operations/karpenter-operations/SKILL.md`](../../../operations/karpenter-operations/SKILL.md)
- [`operations/karpenter-operations/AGENTS.md`](../../../operations/karpenter-operations/AGENTS.md)
- [`operations/karpenter-operations/tools/AGENTS.md`](../../../operations/karpenter-operations/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
