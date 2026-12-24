<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-12 | Updated: 2026-12-12 | DEEPINIT: 2026-12-12 -->

# load-tests

**Parent context:** `../AGENTS.md`

## Purpose

Skill for **performance and load testing with Grafana k6**, with the **k6-operator on Kubernetes** as the deployment and execution model. It covers the full loop: test strategy and workload modelling (test types, SLO → thresholds, open vs closed model, executor choice), script authoring (JS/TS, checks, tags, `SharedArray`, `k6/secrets`, browser, k6 Studio, xk6 extensions), distributed execution (Helm install, `TestRun` / `PrivateLoadZone`, script delivery via ConfigMap / `k6 archive` / PVC, parallelism, pinned runner images, NetworkPolicy :6565, Istio), observability and results analysis (OpenTelemetry, Prometheus remote write, dashboards 19665 / 18030, `handleSummary`, baseline comparison, bottleneck triage), and CI/CD and scheduling (the operator-in-CI stage-wait + exit-code gate as the default for every load tier, GitLab, `batch/v1` CronJobs; setup-k6 / run-k6 actions and local `k6 run` only for script checks and authoring). Versions pinned: k6 2.4.0, k6-operator 1.8.0, Helm chart 4.8.0, k6 Studio 2.1.3. Neighbours: `operations/observability-stack` (Prometheus / Grafana), `operations/kubernetes-operations` (cluster Day-2), `platform-engineering/github-actions`, `platform-engineering/helm-chart-packages`, `platform-engineering/kafka-load-test` (Kafka via xk6-kafka), `platform-engineering/k3s` (k3s cluster ops; `k3s-loadtest-platform` installs k6-operator via the k3s Helm controller).

## Key Files

| File | Description |
|------|-------------|
| `SKILL.md` | The skill: version gate + k6 v2 breaking changes, CORE PRINCIPLES (gated load, thresholds = SLOs, open model, smoke first, secrets, `name` tags, pinned versions), Phases A–E, MCP surface, Tools, anti-patterns, pre-done checklist, subagent orchestration, References |
| `tools/k6-operator-doctor.sh` | Read-only operator readiness check (tooling, API, CRDs, controller, TestRun stages, unhealthy `k6_cr` pods); exits 0 / 2 / 3 / 4 / 5 / 64 |
| `tools/k6_guard.py` | python3 stdlib CLI: `lint`, `summary`, `compare`, `render-testrun` (prints YAML, never applies), `status` (stage + runner exit codes) |
| `tools/k6_mcp_server.py` | Read-only MCP server `k6-guard` wrapping the guard and the doctor |
| `tools/k6-selftest.sh` | Offline self-test of the guard and the MCP server |

## Subdirectories

| Directory | Purpose |
|-----------|---------|
| `tools/` | Read-only doctor, guard CLI, MCP server and self-test (see `tools/AGENTS.md`) |

## For AI Agents

### Working In This Directory

- Read `SKILL.md` before acting; check `k6 version` / the operator image tag first and apply the version gate (k6 v2 removed `--no-summary`, `k6 cloud script.js`, `k6 login`, `k6 pause/resume/scale/status` and the externally-controlled executor).
- **Load is gated.** Never run `k6 run` against a non-local target, `kubectl apply` a TestRun, `k6 cloud run`, or the mcp-k6 `run_script` / `validate_script` tools against a real target without explicit human approval of target, peak rate / VUs, duration and time window. Rendering, linting, summarising and status checks are free.
- Every fact in `SKILL.md` must trace to an entry in its References. Do not invent flags, CRD fields, versions or URLs; when the docs and the operator source disagree, record the conflict (see "Doc-vs-code conflicts").
- Keep the operator traps intact when editing: no `TestRunFinished` condition (wait on `.status.stage` for `finished` / `error`), gate CI on runner pod exit codes (`-l k6_cr=<name>`, 99 = thresholds failed), no `cleanup: post` in CI, `parallelism` splits load, ConfigMap limit 1,048,576 bytes, pin `runner.image`, NetworkPolicy :6565, native Istio sidecars, `batch/v1` CronJobs, ≤ 20 runners with cloud output.
- Tool names and exit codes in `SKILL.md` must match `tools/`; change both together.
- Tables: escape `|` inside cells as `\|`. Keep code fences balanced.

### Testing Requirements

```bash
bash ../../scripts/validate-skills.sh                          # from this directory; 0 = pass
yq --front-matter=extract '.description | type' SKILL.md       # must print !!str
bash tools/k6-selftest.sh
bash -n tools/*.sh
python3 -m py_compile tools/*.py
```

### Common Patterns

- Phase owners: A `k6-test-strategist`, B `k6-script-author`, C `k6-operator-engineer`, D `k6-results-analyst`, E `k6-pipeline-integrator`.
- Smoke (`parallelism: 1`) before load; arrival-rate executors + `dropped_iterations` threshold for throughput SLOs.
- Multi-file scripts ship as `k6 archive` → one ConfigMap key `archive.tar`.
- New observability work uses `-o opentelemetry`; Prometheus remote write is deprecated in v2.4 but works until v3.
- Results flow: `handleSummary` → `summary.json` → `k6_guard.py summary` / `compare`.

## Companion Subagents

Defined in `../../.claude/agents/`:

| Agent | Phase |
|-------|-------|
| `k6-test-strategist` | A — test strategy & workload model |
| `k6-script-author` | B — script authoring, k6 Studio, extensions |
| `k6-operator-engineer` | C — distributed execution with the k6-operator |
| `k6-results-analyst` | D — observability & results analysis |
| `k6-pipeline-integrator` | E — CI/CD & scheduling |

## Dependencies

### Internal

- `../../scripts/validate-skills.sh` — frontmatter / fence / metadata checks.
- `../../README.md` — skill table entry and badge.
- `../../.claude/agents/k6-*.md` — the five companion agents (see `../../.claude/agents/AGENTS.md`).
- Sibling skills: `../../operations/observability-stack`, `../../operations/kubernetes-operations`, `../../platform-engineering/github-actions`, `../../platform-engineering/helm-chart-packages`, `../../platform-engineering/kafka-load-test`, `../../platform-engineering/k3s` (agent `k3s-loadtest-platform` hands TestRun work to the k6 agents).

### External

- `k6` 2.4.0 (local runs, `k6 archive`, `k6 inspect`), `kubectl`, `helm`, `python3` (stdlib only), optionally `docker` and `xk6` for custom runner images.
- Kubernetes cluster with k6-operator 1.8.0 (Helm chart `grafana/k6-operator` 4.8.0).
- Optional MCP servers: `grafana/mcp-k6`, Context7 (`/grafana/k6-docs`), `mcp-grafana`.

## Manual Notes

<!-- MANUAL: -->
