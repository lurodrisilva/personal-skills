# github-cli

> Automate GitHub from the `gh` CLI: command grammar, token auth and precedence, `gh api`, Actions, config and extensions, and the GitHub MCP server.

Skill source: [`platform-engineering/github-cli/SKILL.md`](../../../platform-engineering/github-cli/SKILL.md) · Skill name: `github-cli`

## What gets installed

- The skill `github-cli` (`SKILL.md`)
- 6 subagents
- 3 read-only tools
- MCP servers: 1 (third-party, named in SKILL.md)

## Prerequisites

- GitHub CLI (`gh`) on `PATH`
- A GitHub account and a token (`gh auth login` or `GH_TOKEN`)

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill github-cli -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `github-cli-actions-ci` | `gh workflow`, `gh run`, `gh secret`, `gh attestation`, and `gh` inside GitHub Actions |
| `github-cli-api-scripting` | `gh api`, REST and GraphQL, `--json`/`--jq`/`--template`, `gh search` |
| `github-cli-auth-identity` | `gh auth` login methods, token precedence, multi-account |
| `github-cli-config-extensions` | `gh config`, `GH_*` environment, aliases, extensions, install |
| `github-cli-dev-workflow` | `gh repo`, `gh pr`, `gh issue`, `gh release`, `gh label`, `gh project` |
| `github-cli-mcp-discovery` | GitHub MCP server and `gh` command discovery |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/github-cli-*.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/gh-auth-check.sh` | Active account and host, token source, rate limit; never prints the token |
| `tools/gh-config-audit.sh` | `gh` version, config list, extensions, hygiene smells |
| `tools/gh-api-inventory.sh` | Read-only estate inventory and a `--json`/`--jq` demo |

## MCP servers

The skill documents the GitHub MCP server (`github/github-mcp-server`). It ships no install command. The remote hosted client config is copied verbatim from [SKILL.md](../../../platform-engineering/github-cli/SKILL.md) line 638:

```json
{
  "mcpServers": {
    "github": {
      "type": "http",
      "url": "https://api.githubcopilot.com/mcp/"
    }
  }
}
```

Vendor: <https://github.com/github/github-mcp-server>.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep github-cli
ls ~/.claude/agents/ | grep -E 'github-cli-'
bash ~/.agents/skills/github-cli/tools/gh-auth-check.sh
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s github-cli -y
rm ~/.claude/agents/github-cli-*.md
```

## References

- [SKILL.md](../../../platform-engineering/github-cli/SKILL.md)
- [AGENTS.md](../../../platform-engineering/github-cli/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/github-cli/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
