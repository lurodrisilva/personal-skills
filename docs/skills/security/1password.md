# 1password

> Use 1Password safely with agents: setup, secret references, plaintext migration, SSH and Git, headless identity.

Skill source: [`security/1password/SKILL.md`](../../../security/1password/SKILL.md) · Skill name: `1password`

## What gets installed

The `1password` skill, five subagents and metadata-only tools including an MCP server.

## Prerequisites

- Claude Code, Node 18+ and git.
- The `op` CLI signed in for the guard tools; Python 3 for `op_guard.py`.
- The tools never return a secret value.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill 1password -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `1password-setup-doctor` | Phases A-B: readiness and Claude Code wiring. |
| `1password-secrets-broker` | Phase C: `op run`, `op inject`, secret references. |
| `1password-env-migrator` | Phase D: plaintext inventory and migration. |
| `1password-ssh-git` | Phase E: SSH agent and Git signing. |
| `1password-automation-identity` | Phase F: service accounts, Connect, CI. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/1password-*.md ~/.claude/agents/

# shared skills named in the orchestration table: kubernetes-security, github-actions
```

## Tools

| Tool | What it does |
|---|---|
| `op_guard.py` | CLI: `status`, `whoami`, `vaults`, `items`, `fields`, `check`, `env-names`, `scan-env`, `scan-mcp`, `scan-tree`. |
| `op_mcp_server.py` | MCP stdio server `1password-guard` (9 tools). |
| `op-doctor.sh` | Readiness check (exit 0 ready, 2 no CLI, 4 unauthenticated; `--vaults`). |
| `op-ssh-audit.sh` | SSH agent socket, `agent.toml`, private keys on disk, Git signing. Public material only. |
| `op-selftest.sh` | Offline self-test, expects `SELFTEST PASSED`. |

All are metadata-only; `OP_GUARD_ROOT` confines the scanners.

## MCP servers

Repo-owned `1password-guard` server (see [1password-guard](../../mcp/README.md#1password-guard-1password)):

```bash
claude mcp add --scope user 1password-guard -- python3 "$HOME/.claude/skills/1password/tools/op_mcp_server.py"
```

Third-party 1Password docs MCP, copied verbatim from `SKILL.md` line 180:

```bash
claude mcp add --transport http 1password-dev https://www.1password.dev/mcp
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep 1password
ls ~/.claude/agents/1password-*.md
bash ~/.claude/skills/1password/tools/op-selftest.sh
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s 1password -y
rm ~/.claude/agents/1password-*.md
claude mcp remove 1password-guard -s user
claude mcp remove 1password-dev -s user
```

## References

- [`SKILL.md`](../../../security/1password/SKILL.md)
- [`AGENTS.md`](../../../security/1password/AGENTS.md)
- [`tools/AGENTS.md`](../../../security/1password/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
