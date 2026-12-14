# observability-stack

> Vendor-neutral open-source observability: Prometheus, Grafana, OpenTelemetry, Loki and Tempo, with SLOs and alert routing.

Skill source: [`operations/observability-stack/SKILL.md`](../../../operations/observability-stack/SKILL.md) · Skill name: `observability-stack`

## What gets installed

- The skill: `SKILL.md` and read-only `tools/` scripts.
- Five subagents under `.claude/agents/`.

## Prerequisites

- Claude Code with skills and subagents support.
- The tools validate local configs and wrap external binaries such as `promtool`; run them where those are installed.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill observability-stack -g -a claude-code -y
```

Omit `-g` to install for the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `prometheus-rules-author` | PromQL, recording and alerting rules, ServiceMonitor, cardinality, long-term storage. |
| `otel-collector-engineer` | OpenTelemetry Collector pipelines, OTLP, sampling, semantic conventions. |
| `loki-tempo-correlation` | Loki and LogQL, Tempo and TraceQL, exemplars, trace-log correlation. |
| `grafana-dashboard-author` | Dashboards as code, RED and USE panels, variables. |
| `slo-alerting-engineer` | SLOs, error budgets, burn-rate alerts, Alertmanager routing. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/prometheus-rules-author.md ~/.claude/agents/
cp personal-skills/.claude/agents/otel-collector-engineer.md ~/.claude/agents/
cp personal-skills/.claude/agents/loki-tempo-correlation.md ~/.claude/agents/
cp personal-skills/.claude/agents/grafana-dashboard-author.md ~/.claude/agents/
cp personal-skills/.claude/agents/slo-alerting-engineer.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead for project scope. Restart Claude Code or run `/agents`.

## Tools

| Tool | What it does |
|---|---|
| `alert-routing-check.sh` | Alert routing check (owned by `slo-alerting-engineer`). |
| `otel-config-validate.sh` | Collector config validation (owned by `otel-collector-engineer`). |
| `promtool-check.sh` | Rule validation with promtool (owned by `prometheus-rules-author`). |

All tools are read-only and already executable in the repository.

## MCP servers

SKILL.md ("MCP SURFACE", line 522) says there is no single official server and lists a community Prometheus MCP, `grafana/mcp-grafana`, `kubernetes-mcp-server` and GitHub MCP without install commands, so none is copied here.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep observability-stack
ls ~/.claude/agents/ | grep -E "prometheus-rules-author|otel-collector-engineer|loki-tempo-correlation|grafana-dashboard-author|slo-alerting-engineer"
ls ~/.agents/skills/observability-stack/tools/
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s observability-stack -y
rm ~/.claude/agents/prometheus-rules-author.md
rm ~/.claude/agents/otel-collector-engineer.md
rm ~/.claude/agents/loki-tempo-correlation.md
rm ~/.claude/agents/grafana-dashboard-author.md
rm ~/.claude/agents/slo-alerting-engineer.md
```

## References

- [`operations/observability-stack/SKILL.md`](../../../operations/observability-stack/SKILL.md)
- [`operations/observability-stack/AGENTS.md`](../../../operations/observability-stack/AGENTS.md)
- [`operations/observability-stack/tools/AGENTS.md`](../../../operations/observability-stack/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
