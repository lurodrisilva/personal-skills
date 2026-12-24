<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-12 | Updated: 2026-12-12 | DEEPINIT: 2026-12-12 -->

# tools

**Parent context:** `../AGENTS.md`

## Purpose
The executable half of the `load-tests` skill: a stdlib Python library and CLI that lints k6
scripts, digests and compares `handleSummary` results, renders k6-operator `TestRun` manifests
for review and reads TestRun status; an MCP stdio server that exposes the same functions to an
agent; a read-only k6-operator readiness check; and an offline self-test. Together they let an
agent **prepare, review and judge** a load test **without ever starting one** — generating load
against a shared environment is always a separate, human-approved action.

## Key Files
| File | Surfaces |
|------|----------|
| `k6_guard.py` | Library + CLI. `lint <script>` (missing thresholds, `open()` inside any function — default, `setup`, `teardown`, scenario `exec` —, hardcoded secrets/bearer tokens, v2-removed `externally-controlled` executor, untagged dynamic URLs, no think time when any closed-model executor is present, no default function; the default export may be `function`, `async function` or an arrow; trailing `//` comments are stripped string-aware) exit `0`/`1`; `summary <json>` threshold verdict + key metrics + warnings (`dropped_iterations`, error rate, checks) exit `0` pass / `1` fail / `2` indeterminate; `compare <base> <cand> [--tolerance 10] [--rate-tolerance 1]` exit `1` on regression; `render-testrun --name --configmap --file [--namespace --parallelism --image --arguments --separate --no-cleanup]` YAML to stdout only; `status --name [--namespace --context]` exit `0` pass / `1` fail / `2` unavailable (no kubectl, or the TestRun or its `k6_cr` pods cannot be listed) / `3` running / `4` error / `5` indeterminate (no runner exit code visible — initializer / starter pods share the label but never count toward the verdict). Usage `64`, missing input `66` |
| `k6_mcp_server.py` | MCP stdio server `k6-guard`: `k6_lint_script`, `k6_summarize`, `k6_compare_summaries`, `k6_render_testrun`, `k6_testrun_status`, `k6_operator_doctor`. All tools annotated `readOnlyHint`. `K6_GUARD_ROOT` confines file arguments to one tree |
| `k6-operator-doctor.sh` | Readiness snapshot — `k6`/`kubectl`/`helm`/`xk6` versions, cluster reachability, CRDs `testruns.k6.io` + `privateloadzones.k6.io` (warns on legacy `k6s.k6.io`), controller Deployment ready, TestRuns and their stage, unhealthy `k6_cr` pods. Exit `0` ready / `2` no kubectl / `3` cluster unreachable / `4` CRDs missing / `5` controller not ready / `64` usage |
| `k6-selftest.sh` | Offline self-test with throw-away fixtures: every `k6_guard.py` subcommand and exit code, an MCP protocol round-trip (initialize, tools/list, each error path), and doctor argument handling. No cluster, network or `k6` binary needed |

## For AI Agents

### Working In This Directory
- **Read-only is a hard invariant.** No tool may run `k6 run`, `k6 cloud run`,
  `kubectl apply|create|delete|patch`, `helm install|upgrade` or anything else that generates
  load or mutates a cluster. `render-testrun` writes YAML to stdout; applying it is the human's
  step, described in `SKILL.md` Phase C.
- **No execution tool.** The MCP server must not grow a "run this test" tool: an agent-callable
  load generator is a denial-of-service primitive pointed at whatever URL the script names.
- **Arguments are data.** Reject string arguments that start with `-` or contain control
  characters; pass arguments to `kubectl` as an argv list, never through a shell.
- **The `handleSummary` JSON is the contract.** `summary`/`compare` expect
  `JSON.stringify(data)` (thresholds as `{expr: {ok: bool}}`). The deprecated
  `--summary-export` format is accepted but its threshold booleans are reported as
  indeterminate rather than guessed.
- **k6 omits zero counters.** A missing `dropped_iterations` means zero, not "unknown".
- **Gate on exit codes, not on `stage`.** A TestRun whose thresholds failed still reaches
  `stage: finished`; the verdict comes from runner pod exit codes (`99` = thresholds failed), and a failed pod
  listing is `unavailable`, never an empty list.
- **Stdlib only**, Python ≥ 3.9 (`from __future__ import annotations`); the server must start on
  a bare `python3`.
- Shell scripts start with `set -euo pipefail` and carry a read-only header.

### Testing Requirements
- `bash k6-selftest.sh` → `failed: 0`. Add a fixture and an assertion for every new lint rule,
  summary warning or MCP tool.
- `bash -n *.sh` and `python3 -m py_compile *.py`.
- With a cluster: `bash k6-operator-doctor.sh` and `python3 k6_guard.py status --name <run>`.

### Common Patterns
- Every CLI subcommand prints one JSON object (except `render-testrun`, which prints YAML) and
  maps its verdict to a documented exit code, so CI can gate on `$?`.
- MCP tool results are JSON objects with stable keys; errors come back as `isError` results,
  not exceptions.

## Dependencies

### External
- `python3` ≥ 3.9 for the library and server; `bash` for the scripts.
- `kubectl` (and a context with read access to `testruns.k6.io`, pods, deployments, CRDs) for
  `status` and the doctor. `k6`, `helm`, `xk6` are reported when present, never required.

## Manual Notes

<!-- MANUAL: -->
