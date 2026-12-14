# dynatrace

> Guidance for using Dynatrace programmatically: the Classic and Platform API planes, tokens, DQL on Grail, OpenTelemetry ingest, the AWS connector and configuration as code.

Skill source: [`platform-engineering/dynatrace/SKILL.md`](../../../platform-engineering/dynatrace/SKILL.md) · Skill name: `dynatrace`

## What gets installed

- The skill: `platform-engineering/dynatrace/SKILL.md`.
- 5 subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A Dynatrace environment and tokens with the scopes the task needs.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill dynatrace -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
| --- | --- |
| `dynatrace-api-client` | API plane and credential choice, tokens, Settings 2.0 and pagination. |
| `dynatrace-cloud-integrator` | The agentless `da-aws` AWS connector. |
| `dynatrace-dql-author` | DQL queries and the Grail query API. |
| `dynatrace-monitoring-as-code` | Terraform provider and Monaco configuration as code. |
| `dynatrace-otel-ingest-engineer` | OTLP ingest and the Dynatrace OpenTelemetry Collector. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/dynatrace-*.md ~/.claude/agents/
```

## Tools

This skill ships no tools.

## MCP servers

The skill's "PHASE F - MCP SERVER SURFACE" section (`platform-engineering/dynatrace/SKILL.md` line 472) describes a hosted remote gateway at `https://{env}.apps.dynatrace.com/platform-reserved/mcp-gateway/v0.1/servers/dynatrace-mcp/mcp` (Streamable HTTP, platform token as Bearer, scopes `mcp-gateway:servers:read` and `mcp-gateway:servers:invoke` plus per-tool scopes) and the open-source local `dynatrace-oss/dynatrace-mcp` server over stdio. It gives no install command, so this page does not invent one. For observe-only use, do not register the write-side tools (`send_slack_message`, `send_email`, `send_event`).

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep dynatrace
ls ~/.claude/agents/dynatrace-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s dynatrace -y
rm ~/.claude/agents/dynatrace-*.md
```

## References

- [`SKILL.md`](../../../platform-engineering/dynatrace/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/dynatrace/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
