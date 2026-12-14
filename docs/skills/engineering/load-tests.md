# load-tests

> Plan, script, run, analyse and automate Grafana k6 load tests, including k6-operator on Kubernetes.

Skill source: [`engineering/load-tests/SKILL.md`](../../../engineering/load-tests/SKILL.md) · Skill name: `load-tests`

## What gets installed

The `load-tests` skill, five phase subagents and four tools (a Python CLI, an MCP server and two scripts).

## Prerequisites

- Claude Code, Node 18+ and git.
- Python 3.9+ (standard library only) for the tools. The tools never start load.
- `kubectl` for `k6_testrun_status` and `k6_operator_doctor`; Chrome for k6 Studio (`SKILL.md` line 553).

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill load-tests -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `k6-test-strategist` | Phase A: test type, workload model, SLO thresholds, sizing. |
| `k6-script-author` | Phase B: scripts, scenarios, checks, data, `handleSummary`. |
| `k6-operator-engineer` | Phase C: k6-operator install and `TestRun` execution. |
| `k6-results-analyst` | Phase D: results, baselines, outputs, dashboards. |
| `k6-pipeline-integrator` | Phase E: CI/CD, exit-code gate, schedules. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/k6-*.md ~/.claude/agents/

# shared agents from other skills named in the orchestration table (observability-stack, kubernetes-operations, github-actions, helm-chart-packages, kafka-load-test) come from their own skills
```

## Tools

| Tool | What it does |
|---|---|
| `k6_guard.py` | CLI: `lint`, `summary`, `compare`, `render-testrun`, `status`. |
| `k6_mcp_server.py` | MCP stdio server `k6-guard` wrapping the same checks. |
| `k6-operator-doctor.sh` | Readiness: k6, kubectl, helm, xk6, CRDs, controller, TestRun stages. |
| `k6-selftest.sh` | Offline self-test, expects `failed: 0`. |

Shared agents from other skills (not installed by this page): the sibling skills `observability-stack`, `kubernetes-operations`, `github-actions`, `helm-chart-packages` and `kafka-load-test`.

## MCP servers

Repo-owned `k6-guard` server (see [k6-guard](../../mcp/README.md#k6-guard-load-tests)):

```bash
claude mcp add --scope user k6-guard -- python3 "$HOME/.claude/skills/load-tests/tools/k6_mcp_server.py"
```

Optionally confine it to one project directory by adding `-e K6_GUARD_ROOT=/abs/project/dir` before the `--`. Tools: `k6_lint_script`, `k6_render_testrun`, `k6_testrun_status`, `k6_summarize`, `k6_compare_summaries`, `k6_operator_doctor`.

Third-party servers, copied verbatim from `SKILL.md`:

```bash
# line 1406
claude mcp add --scope=user --transport=stdio k6 -- docker run --rm -i grafana/mcp-k6
# line 1435
claude mcp add --scope user context7 -- npx -y @upstash/context7-mcp --api-key YOUR_API_KEY
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep load-tests
ls ~/.claude/agents/k6-*.md
bash ~/.claude/skills/load-tests/tools/k6-selftest.sh
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s load-tests -y
rm ~/.claude/agents/k6-*.md
claude mcp remove k6-guard -s user
```

## References

- [`SKILL.md`](../../../engineering/load-tests/SKILL.md)
- [`AGENTS.md`](../../../engineering/load-tests/AGENTS.md)
- [`tools/AGENTS.md`](../../../engineering/load-tests/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
