# openhack

> Install and operate OpenHack, the local AI security scanner: source-code scans, findings triage, authorized pentests of running web applications, and MCP access to the results.

Skill source: [`security/openhack/SKILL.md`](../../../security/openhack/SKILL.md) · Skill name: `openhack`

## What gets installed

- The skill itself (`SKILL.md`, six phases from installation to MCP).
- Five tools and one brief template under `tools/`, all read-only: none of them starts a scan or a pentest, and none prints a secret value.
- Six companion subagents, one per phase.
- One repo-owned MCP server (`openhack-guard`) and the registration command for the third-party hosted OpenHack MCP server.

The skill does not install OpenHack. Installing it is a step you run yourself, after the skill's installer check.

## Prerequisites

- macOS (arm64 or x64) or glibc Linux (arm64 or x64). OpenHack's installer does not support musl Linux or native Windows; use WSL2 with a glibc distribution.
- `python3` (standard library only) and `bash` for the tools; `curl` and `shasum` or `sha256sum` for the installer check.
- A model provider for OpenHack: an API key in an environment variable, or a signed-in Codex or Claude Code subscription (source scans only).
- Docker, only for pentests.
- For any pentest: written authorization from the owner of the target.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill openhack -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|-------|------|
| `openhack-installer` | Phase A: platform check, installer verification, install, update, removal |
| `openhack-provider-config` | Phase B: provider choice, where the key lives, settings, telemetry, workspace isolation |
| `openhack-scan-operator` | Phase C: scan planning and cost bounds, resume, the CI gate |
| `openhack-findings-triager` | Phase D: reading and verifying findings, triage, fix handoff |
| `openhack-pentest-operator` | Phase E: authorization gate, engagement brief, readiness for a pentest |
| `openhack-mcp-integrator` | Phase F: the local `openhack-guard` server and the hosted OpenHack MCP server |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/openhack-*.md ~/.claude/agents/
# The agents hand off to the 1password and github-actions skills for secret storage and CI workflows.
```

## Tools

| Tool | What it does |
|------|--------------|
| `tools/openhack-doctor.sh` | Readiness snapshot: platform, binary, providers, Docker, dashboard, workspace permissions. Exit `0` ready, `2` CLI missing, `3` no provider, `4` warnings |
| `tools/openhack-installer-verify.sh` | Downloads the OpenHack installer, parses it, prints its SHA-256 and compares it with a trusted copy. Never runs it |
| `tools/openhack_guard.py` | CLI: `doctor`, `workspace`, `summarize`, `gate`, `lint-pentest`, `scan-config` |
| `tools/openhack_mcp_server.py` | The `openhack-guard` MCP server (see below) |
| `tools/openhack-selftest.sh` | Offline self-test of the CLI and the MCP server with synthetic fixtures |
| `tools/pentest-brief.example.json` | Template for a pentest engagement brief, checked by `lint-pentest` |

Set `OPENHACK_GUARD_ROOT=<dir>` to confine the path arguments of the MCP server to one directory tree.

## MCP servers

Repo-owned, read-only — [`openhack-guard`](../../mcp/README.md#openhack-guard-openhack):

```bash
claude mcp add --scope user openhack-guard -- \
  python3 "$HOME/.claude/skills/openhack/tools/openhack_mcp_server.py"
```

Third-party, hosted by OpenHack (OAuth sign-in, read-only, sees the hosted platform and not your local scans):

```bash
claude mcp add --transport http --scope user openhack https://mcp.openhack.com/mcp
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep openhack
ls ~/.claude/agents/openhack-*.md
bash ~/.claude/skills/openhack/tools/openhack-selftest.sh
```

The self-test needs neither OpenHack nor a network connection and ends with `SELFTEST PASSED`.

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s openhack -y
rm ~/.claude/agents/openhack-*.md
claude mcp remove openhack-guard -s user
claude mcp remove openhack -s user
```

Removing the hosted server from Claude Code does not revoke its access grant; disconnect it in the OpenHack platform under Connected MCP apps. Removing the skill does not remove OpenHack or its `~/.openhack` workspace.

## References

- [`security/openhack/SKILL.md`](../../../security/openhack/SKILL.md) — the skill, with its full reference list
- [`security/openhack/AGENTS.md`](../../../security/openhack/AGENTS.md)
- [`security/openhack/tools/AGENTS.md`](../../../security/openhack/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
