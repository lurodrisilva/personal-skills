# terraform-iac

> Author, review, test and operate Terraform or OpenTofu infrastructure through a plan, review, gated-apply lifecycle.

Skill source: [`platform-engineering/terraform-iac/SKILL.md`](../../../platform-engineering/terraform-iac/SKILL.md) · Skill name: `terraform-iac`

## What gets installed

- The skill `terraform-iac` (`SKILL.md`)
- 5 subagents
- 3 read-only tools
- MCP servers: none repo-owned; 2 third-party named only

## Prerequisites

- `terraform` or `tofu` on `PATH`; the tools run after a human `terraform init`
- Backend and provider credentials for the target infrastructure

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill terraform-iac -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `terraform-iac-tester` | Validate, lint, scan, `terraform test`, terratest and the CI gate |
| `terraform-module-author` | Reusable modules, variables, `for_each`, `moved` blocks |
| `terraform-plan-reviewer` | Plan review, policy-as-code, gated apply |
| `terraform-provider-config` | Provider pinning, lock file, OIDC auth, aliases |
| `terraform-state-operator` | Backends, locking, import, state operations, drift |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/terraform-*.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/tf-plan-summary.sh` | Validate plus `plan -detailed-exitcode`; add, change, destroy and replace counts |
| `tools/tf-state-inventory.sh` | Version, providers, workspaces, state list; `SHOW_OUTPUTS=1` |
| `tools/tf-drift-check.sh` | `plan -refresh-only -detailed-exitcode`; exit 2 means drift |

## MCP servers

SKILL.md (lines 597-610) says no guardrailed MCP server runs `terraform apply`, and gives no install command. It names two read-only servers: `terraform-mcp-server` (HashiCorp, public registry lookup) and the GitHub MCP server (<https://github.com/github/github-mcp-server>).

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep terraform-iac
ls ~/.claude/agents/ | grep -E 'terraform-'
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s terraform-iac -y
rm ~/.claude/agents/terraform-*.md
```

## References

- [SKILL.md](../../../platform-engineering/terraform-iac/SKILL.md)
- [AGENTS.md](../../../platform-engineering/terraform-iac/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/terraform-iac/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
