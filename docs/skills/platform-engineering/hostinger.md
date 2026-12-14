# hostinger

> Work with Hostinger programmatically: the `hostinger` CLI (formerly `hapi`), the REST API, the official MCP server, SDKs and Terraform.

Skill source: [`platform-engineering/hostinger/SKILL.md`](../../../platform-engineering/hostinger/SKILL.md) · Skill name: `hostinger`

## What gets installed

- The skill `hostinger` (`SKILL.md`, `templates/`, `tools/`)
- 6 subagents
- 5 read-only tools
- MCP servers: 1 repo-owned plus 2 third-party

## Prerequisites

- `hostinger` CLI (Homebrew tap or `install.sh`); `tools/hostinger-doctor.sh` checks it against the pinned version
- A Hostinger account and API token (`hostinger auth login` or `HOSTINGER_API_TOKEN`)
- Python 3.9+ (standard library only) for `hostinger_guard.py` and the MCP server

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill hostinger -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `hostinger-billing-guard` | Money gate and cost auditor; billing, orders, renewals |
| `hostinger-cli-operator` | Install, authenticate and script the CLI |
| `hostinger-domains-dns-engineer` | Domains and DNS, including the overwrite trap |
| `hostinger-hosting-deployer` | Site deploys, WordPress, mail, preview |
| `hostinger-mcp-api-integrator` | REST API, SDKs and MCP servers |
| `hostinger-vps-operator` | VPS and GPU servers, firewalls, snapshots |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/hostinger-*.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/hostinger-doctor.sh` | CLI on `PATH`, version, credential sources by name; exit 0 ok, 2 CLI missing, 3 no credentials, 4 warnings, 64 usage |
| `tools/hostinger-api-probe.sh` | GET-only curl probes against allow-listed endpoints; `--list` shows them |
| `tools/hostinger_guard.py` | `classify`, `scan-config`, `dns-diff`, `mcp-allowlist` |
| `tools/hostinger_mcp_server.py` | The `hostinger-guard` MCP server (stdio) |
| `tools/hostinger-selftest.sh` | Offline self-test; must end with `FAIL: 0` |

## MCP servers

**Repo-owned: `hostinger-guard`.** Read-only tools: `classify_command`, `scan_config`, `dns_diff`, `mcp_allowlist`, `doctor`. Details in [MCP servers](../../mcp/README.md#hostinger-guard-hostinger). `HOSTINGER_GUARD_ROOT` is required and must be an absolute project directory.

```bash
claude mcp add --scope user -e HOSTINGER_GUARD_ROOT=/abs/project/dir hostinger-guard -- \
  python3 "$HOME/.claude/skills/hostinger/tools/hostinger_mcp_server.py"
```

**Third-party: the official Hostinger MCP server.** Copied verbatim from [SKILL.md](../../../platform-engineering/hostinger/SKILL.md) lines 617 and 621:

```bash
# Hosted, OAuth 2.1 - no token in any file
claude mcp add --transport http hostinger https://mcp.hostinger.com
```

```json
{"mcpServers": {"hostinger": {"command": "npx", "args": ["-y", "@hostinger/mcp"],
  "env": {"HOSTINGER_API_TOKEN": "<from secret manager - never commit>"}}}}
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep hostinger
ls ~/.claude/agents/ | grep -E 'hostinger-'
bash ~/.agents/skills/hostinger/tools/hostinger-selftest.sh
claude mcp list
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s hostinger -y
rm ~/.claude/agents/hostinger-*.md
claude mcp remove hostinger-guard -s user
claude mcp remove hostinger -s user
```

## References

- [SKILL.md](../../../platform-engineering/hostinger/SKILL.md)
- [AGENTS.md](../../../platform-engineering/hostinger/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/hostinger/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
