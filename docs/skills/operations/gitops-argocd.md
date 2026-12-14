# gitops-argocd

> GitOps continuous delivery on Kubernetes with Argo CD (primary) and Flux (sibling), covering applications, sync, drift and health, and multi-cluster fan-out.

Skill source: [`operations/gitops-argocd/SKILL.md`](../../../operations/gitops-argocd/SKILL.md) · Skill name: `gitops-argocd`

## What gets installed

- The skill: `SKILL.md` and read-only `tools/` scripts.
- Five subagents under `.claude/agents/`.

## Prerequisites

- Claude Code with skills and subagents support.
- `kubectl` access to a cluster running Argo CD (or Flux) for the tools to inspect.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill gitops-argocd -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `argocd-application-author` | Authors Applications, multi-source apps, AppProjects and app-of-apps; Rollouts and Image Updater content. |
| `argocd-sync-operator` | Sync policy, options, waves, hooks and the gated production sync. |
| `argocd-drift-health` | Health and drift triage, `ignoreDifferences`, self-heal reconcile. |
| `argocd-multicluster` | ApplicationSets, generators, cluster registration, RBAC and SSO tenancy. |
| `flux-gitops-operator` | Flux object set and the Argo-versus-Flux decision and migration. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/argocd-application-author.md ~/.claude/agents/
cp personal-skills/.claude/agents/argocd-sync-operator.md ~/.claude/agents/
cp personal-skills/.claude/agents/argocd-drift-health.md ~/.claude/agents/
cp personal-skills/.claude/agents/argocd-multicluster.md ~/.claude/agents/
cp personal-skills/.claude/agents/flux-gitops-operator.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead for project scope. Restart Claude Code or run `/agents`.

## Tools

| Tool | What it does |
|---|---|
| `argocd-app-health.sh` | Application health overview (owned by `argocd-multicluster`). |
| `argocd-drift-check.sh` | Drift check (owned by `argocd-drift-health`). |
| `argocd-sync-status.sh` | Sync status (owned by `argocd-sync-operator`). |

All tools are read-only and already executable in the repository.

## MCP servers

SKILL.md ("MCP SURFACE", line 595) names `argoproj-labs/mcp-for-argocd` (`MCP_READ_ONLY=true`), `kubernetes-mcp-server` (`--read-only`) and `github-mcp-server` (`--read-only`, `--toolsets`) as read-only options, but records no install command, so none is copied here.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep gitops-argocd
ls ~/.claude/agents/ | grep -E "argocd-application-author|argocd-sync-operator|argocd-drift-health|argocd-multicluster|flux-gitops-operator"
ls ~/.agents/skills/gitops-argocd/tools/
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s gitops-argocd -y
rm ~/.claude/agents/argocd-application-author.md
rm ~/.claude/agents/argocd-sync-operator.md
rm ~/.claude/agents/argocd-drift-health.md
rm ~/.claude/agents/argocd-multicluster.md
rm ~/.claude/agents/flux-gitops-operator.md
```

## References

- [`operations/gitops-argocd/SKILL.md`](../../../operations/gitops-argocd/SKILL.md)
- [`operations/gitops-argocd/AGENTS.md`](../../../operations/gitops-argocd/AGENTS.md)
- [`operations/gitops-argocd/tools/AGENTS.md`](../../../operations/gitops-argocd/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
