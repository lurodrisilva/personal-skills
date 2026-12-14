# vercel-git-cicd

> Wire, operate and debug Git-driven CI/CD on Vercel: provider integrations, branch flow, PR feedback, build gating and external CI.

Skill source: [`platform-engineering/vercel-git-cicd/SKILL.md`](../../../platform-engineering/vercel-git-cicd/SKILL.md) · Skill name: `vercel-git-cicd`

## What gets installed

- The skill `vercel-git-cicd` (`SKILL.md`)
- 5 subagents
- 3 read-only tools
- MCP servers: none repo-owned; 2 third-party named only

## Prerequisites

- A Vercel project and a Git repository
- `VERCEL_TOKEN` and `VERCEL_PROJECT` for the API tools; `curl`, `jq` and `git`

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill vercel-git-cicd -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `vercel-branch-flow-designer` | Production branch, previews, staging, `git.deploymentEnabled` |
| `vercel-build-gatekeeper` | Ignored Build Step, deploy hooks, `VERCEL_GIT_*` variables |
| `vercel-external-ci-operator` | Deploying from GHES, self-managed GitLab, Bitbucket Data Center, Azure DevOps |
| `vercel-git-connector` | Connecting Git, permissions, who may deploy |
| `vercel-pr-status-engineer` | PR comments, commit statuses, `repository_dispatch` |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/vercel-branch-flow-designer.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-build-gatekeeper.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-external-ci-operator.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-git-connector.md ~/.claude/agents/
cp personal-skills/.claude/agents/vercel-pr-status-engineer.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/vercel-git-connection-audit.sh` | `GET /v9/projects/{p}`; env `VERCEL_TOKEN`, `VERCEL_PROJECT` |
| `tools/vercel-git-deployment-trace.sh` | `GET /v6/deployments` filtered by `BRANCH` or `SHA` |
| `tools/vercel-ignore-step-doctor.sh` | Local dry-run of the Ignored Build Step; exit 0 would skip, 1 would build |

## MCP servers

SKILL.md (lines 404-414) names the Vercel MCP server (<https://mcp.vercel.com>, OAuth) and the GitHub MCP server (<https://github.com/github/github-mcp-server>) as read-mostly helpers and gives no install command. For the Vercel server command see the [vercel page](vercel.md).

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep vercel-git-cicd
ls ~/.claude/agents/ | grep -E 'vercel-branch-flow-designer|vercel-build-gatekeeper|vercel-external-ci-operator|vercel-git-connector|vercel-pr-status-engineer'
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s vercel-git-cicd -y
rm ~/.claude/agents/vercel-branch-flow-designer.md
rm ~/.claude/agents/vercel-build-gatekeeper.md
rm ~/.claude/agents/vercel-external-ci-operator.md
rm ~/.claude/agents/vercel-git-connector.md
rm ~/.claude/agents/vercel-pr-status-engineer.md
```

## References

- [SKILL.md](../../../platform-engineering/vercel-git-cicd/SKILL.md)
- [AGENTS.md](../../../platform-engineering/vercel-git-cicd/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/vercel-git-cicd/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
