# kubernetes-operator-golang

> Author, review, scaffold and package a Kubernetes operator in Go with kubebuilder go/v4, Operator SDK and controller-runtime.

Skill source: [`platform-engineering/kubernetes-operator-golang/SKILL.md`](../../../platform-engineering/kubernetes-operator-golang/SKILL.md) · Skill name: `kubernetes-operator-golang`

## What gets installed

- The skill `kubernetes-operator-golang` (`SKILL.md`)
- 5 subagents
- No tools
- MCP servers: none

## Prerequisites

- Go toolchain and `kubebuilder` (or Operator SDK)
- `kubectl`, `make` and a Kubernetes cluster or `kind` for envtest and e2e
- `opm` and OLM only when packaging bundles

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kubernetes-operator-golang -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `crd-api-designer` | CRD types, validation markers, CEL, status conditions, versioning |
| `olm-packager` | OLM bundle, CSV, catalogs, OLM v0 and v1 install |
| `operator-scaffolder` | kubebuilder and Operator SDK project scaffolding |
| `operator-tester` | envtest, Ginkgo, idempotency and chaos tests |
| `reconciler-author` | Reconcile loop, finalizers, webhooks, manager entrypoint |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/crd-api-designer.md ~/.claude/agents/
cp personal-skills/.claude/agents/olm-packager.md ~/.claude/agents/
cp personal-skills/.claude/agents/operator-scaffolder.md ~/.claude/agents/
cp personal-skills/.claude/agents/operator-tester.md ~/.claude/agents/
cp personal-skills/.claude/agents/reconciler-author.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

This skill ships no tools.

## MCP servers

This skill does not use an MCP server.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep kubernetes-operator-golang
ls ~/.claude/agents/ | grep -E 'crd-api-designer|olm-packager|operator-scaffolder|operator-tester|reconciler-author'
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kubernetes-operator-golang -y
rm ~/.claude/agents/crd-api-designer.md
rm ~/.claude/agents/olm-packager.md
rm ~/.claude/agents/operator-scaffolder.md
rm ~/.claude/agents/operator-tester.md
rm ~/.claude/agents/reconciler-author.md
```

## References

- [SKILL.md](../../../platform-engineering/kubernetes-operator-golang/SKILL.md)
- [AGENTS.md](../../../platform-engineering/kubernetes-operator-golang/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
