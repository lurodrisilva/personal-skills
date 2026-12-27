# strix

> Install and use Strix, the AI pentest agent: verified installation, model and key placement, authorized and bounded scans, honest reading of results, CI gates, the hosted platform and MCP.

Skill source: [`security/strix/SKILL.md`](../../../security/strix/SKILL.md) · Skill name: `strix`

**A Strix scan attacks its target.** Test only systems you own or have explicit written permission to test.

## What gets installed

- The `strix` skill and its `tools/` directory (guard CLI, MCP server, doctor, installer check, self-test, two example files).
- Optionally, six subagents and the `strix-guard` MCP server.

Installing the skill does not install Strix itself. The skill guides that step.

## Prerequisites

- Claude Code, and Node.js for `npx`
- Python 3.9+ for the tools
- To scan: Docker running, the Strix CLI, and a model provider. `strix cloud` needs neither Docker nor a model key.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill strix -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `strix-installer` | Install, verify, update, remove |
| `strix-model-config` | Provider, keys, telemetry, prices |
| `strix-pentest-operator` | Authorization, scope, approved runs |
| `strix-findings-triager` | Completeness, verification, fix handoff |
| `strix-ci-gatekeeper` | Pipelines and pull request gates |
| `strix-cloud-mcp-integrator` | Platform, API, connectors, MCP |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/strix-*.md ~/.claude/agents/
```

## Tools

```bash
cd ~/.claude/skills/strix
bash tools/strix-doctor.sh
bash tools/strix-installer-verify.sh
python3 tools/strix_guard.py lint-scope engagement-brief.json
python3 tools/strix_guard.py gate strix_runs/<run> --fail-on high --max-budget 20
```

All are read-only. None starts a scan.

## MCP servers

```bash
claude mcp add --scope user strix-guard -- \
  python3 "$HOME/.claude/skills/strix/tools/strix_mcp_server.py"
```

Tools and limits: [strix-guard](../../mcp/README.md#strix-guard-strix). The skill also covers the other direction, giving MCP servers to Strix agents.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep strix
ls ~/.claude/agents/strix-*.md
bash ~/.claude/skills/strix/tools/strix-selftest.sh
```

The self-test needs neither Strix nor a network connection and ends with `SELFTEST PASSED`.

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s strix -y
rm ~/.claude/agents/strix-*.md
claude mcp remove strix-guard -s user
```

Removing the skill does not remove Strix itself, `~/.strix` or the sandbox image.

## References

- <https://github.com/usestrix/strix>
- <https://docs.strix.ai/>
- <https://docs.app.strix.ai/introduction>
- Full list: [`SKILL.md`](../../../security/strix/SKILL.md#references)
- [`AGENTS.md`](../../../security/strix/AGENTS.md) · [`tools/AGENTS.md`](../../../security/strix/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
