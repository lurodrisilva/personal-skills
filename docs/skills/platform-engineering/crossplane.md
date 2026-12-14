# crossplane

> Guidance for Crossplane (v2-first): platform APIs with XRDs and Compositions, managed resources, packages, provider development, and operating the control plane.

Skill source: [`platform-engineering/crossplane/SKILL.md`](../../../platform-engineering/crossplane/SKILL.md) · Skill name: `crossplane`

## What gets installed

- The skill: `platform-engineering/crossplane/SKILL.md`, plus its `tools/` directory.
- 6 subagents.
- 4 read-only tools.
- No repo-owned MCP server.

## Prerequisites

- `kubectl` access to a Crossplane cluster for the bundled audit tools.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill crossplane -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
| --- | --- |
| `crossplane-composition-author` | XRDs, Compositions, function pipelines and EnvironmentConfigs. |
| `crossplane-control-plane-operator` | Installing and operating the control plane, providers and credentials. |
| `crossplane-managed-resource-author` | Managed resources, `forProvider`, management policies and imports. |
| `crossplane-package-publisher` | Configuration packages, `xpkg` build and push, ImageConfig and signing. |
| `crossplane-provider-developer` | Building a provider when none covers the API. |
| `crossplane-tester` | `crossplane render`, `validate`, `trace` and CI gating. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/crossplane-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
| --- | --- |
| `crossplane-health-check.sh` | Control plane and package health. |
| `crossplane-resource-audit.sh` | Audit of managed and composite resources. |
| `crossplane-activation-audit.sh` | Audit of managed resource definition activation. |
| `crossplane-package-audit.sh` | Audit of installed packages. |

All tools are read-only. Review a script before running it, for example `bash platform-engineering/crossplane/tools/crossplane-health-check.sh`. See [`tools/AGENTS.md`](../../../platform-engineering/crossplane/tools/AGENTS.md).

## MCP servers

The skill's "MCP SURFACE (read-only)" section (`platform-engineering/crossplane/SKILL.md` line 1049) names containers/kubernetes-mcp-server (`--read-only`), github/github-mcp-server (`--read-only`) and optionally context7. It gives no install commands, so this page does not invent one.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep crossplane
ls ~/.claude/agents/crossplane-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s crossplane -y
rm ~/.claude/agents/crossplane-*.md
```

## References

- [`SKILL.md`](../../../platform-engineering/crossplane/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/crossplane/AGENTS.md)
- [`tools/AGENTS.md`](../../../platform-engineering/crossplane/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
