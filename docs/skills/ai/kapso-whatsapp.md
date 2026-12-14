# kapso-whatsapp

> Send, receive and automate WhatsApp through Kapso: messaging, onboarding, webhooks, workflows and agent integrations.

Skill source: [`ai/kapso-whatsapp/SKILL.md`](../../../ai/kapso-whatsapp/SKILL.md) · Skill name: `kapso-whatsapp`

## What gets installed

The `kapso-whatsapp` skill, five phase subagents and three GET-only probes.

## Prerequisites

- Claude Code, Node 18+ and git.
- A Kapso project API key in `KAPSO_API_KEY` (never printed by the tools).
- `curl` and `jq` for the tools.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kapso-whatsapp -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `kapso-messaging-engineer` | Phase A: send messages, 24-hour window, templates, media. |
| `kapso-onboarding-operator` | Phase B: connect numbers, setup links, phone health, sandbox. |
| `kapso-webhook-engineer` | Phase C: webhooks, signature verification, retries, buffering. |
| `kapso-workflow-automation-engineer` | Phase D: workflows, executions, serverless functions, events. |
| `kapso-agent-integrator` | Phase E: Project and Docs MCP, CLI posture, agent runtimes, Kapso Agent API. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/kapso-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
|---|---|
| `kapso-api-probe.sh` | Reachability, auth and project snapshot with rate-limit headers (`KAPSO_API_KEY`, `KAPSO_BASE_URL`). |
| `kapso-webhook-audit.sh` | Webhook posture, flags the auto-pause failure rule. |
| `kapso-workflow-inventory.sh` | Workflows, executions and functions. |

They only issue GET requests to `https://api.kapso.ai/platform/v1`. Without a key they exit 0 with a warning.

## MCP servers

Third-party Project MCP, copied verbatim from `SKILL.md` lines 329-331:

```bash
claude mcp add --transport http kapso https://api.kapso.ai/mcp \
  --header "Authorization: Bearer $KAPSO_API_KEY"
codex mcp add kapso --url https://api.kapso.ai/mcp --bearer-token-env-var KAPSO_API_KEY
```

The Docs MCP is `https://docs.kapso.ai/mcp` (documentation search only, `SKILL.md` line 345). The `send`, `create`, `delete` and `start_setup` actions mutate, so gate them.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep kapso-whatsapp
ls ~/.claude/agents/kapso-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kapso-whatsapp -y
rm ~/.claude/agents/kapso-*.md
claude mcp remove kapso -s user
```

## References

- [`SKILL.md`](../../../ai/kapso-whatsapp/SKILL.md)
- [`AGENTS.md`](../../../ai/kapso-whatsapp/AGENTS.md)
- [`tools/AGENTS.md`](../../../ai/kapso-whatsapp/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
