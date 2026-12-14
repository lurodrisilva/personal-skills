# agentic-k8s-ops

> Cross-tool Detect, Decide, Act playbook for AI-assisted (agentic) SRE on Kubernetes on Azure, with a read-mostly MCP tool-belt and a blast-radius doctrine.

Skill source: [`operations/agentic-k8s-ops/SKILL.md`](../../../operations/agentic-k8s-ops/SKILL.md) · Skill name: `agentic-k8s-ops`

## What gets installed

- The skill: `SKILL.md` only (an umbrella playbook, no subdirectories and no tools).
- No subagents: it coordinates teams owned by other skills.

## Prerequisites

- Claude Code with skills support.
- A Kubernetes cluster on Azure you can operate, plus the tool-belt servers you choose to wire (see the MCP section).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill agentic-k8s-ops -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

This skill has no subagents.

Shared agents from other skills: the orchestration section (SKILL.md line 264) points at agents shipped by other skills: the `dynatrace` team (Detect), the `azure-sre-agent` team (Decide, see [azure-sre-agent](azure-sre-agent.md)) and `kubernetes-operations` triage (see [kubernetes-operations](kubernetes-operations.md)). Install those subagents from their own pages.

## Tools

This skill ships no tools.

## MCP servers

This skill is an umbrella over third-party MCP servers. SKILL.md ("THE MCP TOOL-BELT", line 128) names them and their read-only guardrails, but records no install command, so none is copied here:

- `containers/kubernetes-mcp-server` (`--read-only` / `--disable-destructive`)
- `argoproj-labs/mcp-for-argocd` (`MCP_READ_ONLY=true`)
- `github/github-mcp-server` (`--read-only`, `--toolsets`, `--tools`)
- Azure MCP Server (RBAC plus Entra or managed identity)
- `k8sgpt` (`serve --mcp`, read-only)
- `trivy-mcp`

Follow each project's own documentation for installation.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep agentic-k8s-ops
grep -n "MCP TOOL-BELT" ~/.agents/skills/agentic-k8s-ops/SKILL.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s agentic-k8s-ops -y
```

## References

- [`operations/agentic-k8s-ops/SKILL.md`](../../../operations/agentic-k8s-ops/SKILL.md)
- [`operations/agentic-k8s-ops/AGENTS.md`](../../../operations/agentic-k8s-ops/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
