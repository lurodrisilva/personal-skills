<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# operations

**Parent context:** `../AGENTS.md`

## Purpose
Install pages for the skills in the `operations/` domain: one Markdown page per skill, named
after the skill **directory**. Reader-facing documentation only; there is no `SKILL.md` here.

## Key Files
| File | Description |
|------|-------------|
| `agentic-k8s-ops.md` | Install page for the `agentic-k8s-ops` skill; facts come from `../../../operations/agentic-k8s-ops/SKILL.md` |
| `alert-triage.md` | Install page for the `alert-triage` skill; facts come from `../../../operations/alert-triage/SKILL.md` |
| `azure-sre-agent.md` | Install page for the `azure-sre-agent` skill; facts come from `../../../operations/azure-sre-agent/SKILL.md` |
| `cloudnative-pg-operations.md` | Install page for the `cloudnative-pg-operations` skill; facts come from `../../../operations/cloudnative-pg-operations/SKILL.md` |
| `gitops-argocd.md` | Install page for the `gitops-argocd` skill; facts come from `../../../operations/gitops-argocd/SKILL.md` |
| `karpenter-operations.md` | Install page for the `karpenter-operations` skill; facts come from `../../../operations/karpenter-operations/SKILL.md` |
| `kubernetes-finops.md` | Install page for the `kubernetes-finops` skill; facts come from `../../../operations/kubernetes-finops/SKILL.md` |
| `kubernetes-operations.md` | Install page for the `kubernetes-operations` skill; facts come from `../../../operations/kubernetes-operations/SKILL.md` |
| `observability-stack.md` | Install page for the `observability-stack` skill; facts come from `../../../operations/observability-stack/SKILL.md` |

## For AI Agents

### Working In This Directory
- One page per skill directory under `../../../operations/`. Adding, renaming or removing a skill
  there means adding, renaming or removing its page here, and its row in this table.
- Every page uses the fixed heading set described in `../AGENTS.md`.
- Each page is linked from `../../README.md` and from the skill's row in the root `README.md`.

### Testing Requirements
- Run the relative-link check in `../../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../../../operations/<skill>/SKILL.md`, `tools/` and `tools/AGENTS.md`: the source of every fact on these pages
- `../../../.claude/agents/`: the subagent files the pages tell readers to copy

## Manual Notes

<!-- MANUAL: -->
