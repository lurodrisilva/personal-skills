# platform-architect

> Set platform engineering strategy and design an Internal Developer Platform, then delegate the build to the concrete platform skills.

Skill source: [`platform-engineering/platform-architect/SKILL.md`](../../../platform-engineering/platform-architect/SKILL.md) · Skill name: `platform-architect`

## What gets installed

- The skill `platform-architect` (`SKILL.md`)
- 6 subagents
- 3 read-only tools
- MCP servers: none

## Prerequisites

- A git repository to scan; the tools need only `git` and a POSIX shell

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill platform-architect -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `developer-experience-lead` | DORA, SPACE and adoption metrics |
| `governance-standards-author` | ADRs, RFCs, guardrails and exception process |
| `platform-maturity-assessor` | CNCF maturity model scorecard and roadmap sequencing |
| `platform-reference-architect` | Five-plane IDP reference architecture and golden paths |
| `platform-strategy-advisor` | Platform-as-a-product, build versus buy, technology radar |
| `team-topologies-designer` | Team Topologies and interaction modes |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/developer-experience-lead.md ~/.claude/agents/
cp personal-skills/.claude/agents/governance-standards-author.md ~/.claude/agents/
cp personal-skills/.claude/agents/platform-maturity-assessor.md ~/.claude/agents/
cp personal-skills/.claude/agents/platform-reference-architect.md ~/.claude/agents/
cp personal-skills/.claude/agents/platform-strategy-advisor.md ~/.claude/agents/
cp personal-skills/.claude/agents/team-topologies-designer.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/dora-metrics-report.sh` | DORA proxies from git history |
| `tools/adr-lint.sh` | Lints an ADR or RFC directory against MADR; env `ADR_DIR` |
| `tools/platform-maturity-scan.sh` | Presence scan of IDP building blocks, coarse CNCF scorecard |

## MCP servers

This skill does not use an MCP server. SKILL.md (lines 482-492) states there is none and names the GitHub MCP server in read-only mode only as an optional helper.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep platform-architect
ls ~/.claude/agents/ | grep -E 'developer-experience-lead|governance-standards-author|platform-maturity-assessor|platform-reference-architect|platform-strategy-advisor|team-topologies-designer'
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s platform-architect -y
rm ~/.claude/agents/developer-experience-lead.md
rm ~/.claude/agents/governance-standards-author.md
rm ~/.claude/agents/platform-maturity-assessor.md
rm ~/.claude/agents/platform-reference-architect.md
rm ~/.claude/agents/platform-strategy-advisor.md
rm ~/.claude/agents/team-topologies-designer.md
```

## References

- [SKILL.md](../../../platform-engineering/platform-architect/SKILL.md)
- [AGENTS.md](../../../platform-engineering/platform-architect/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/platform-architect/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
