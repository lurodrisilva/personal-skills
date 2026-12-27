---
name: load-tests
description: >-
  MUST USE when planning, writing, running, distributing, analysing or gating
  performance / load tests with **Grafana k6** — and especially when running
  them on Kubernetes with the **k6-operator** (the deployment and execution
  model this skill standardises on). Triggers: "k6", "grafana k6", "load test",
  "load testing", "performance test", "perf test", "stress test", "spike test",
  "soak test", "endurance test", "smoke test" (of an API under load),
  "breakpoint test", "capacity test", "average-load test", "teste de carga",
  "teste de desempenho", "teste de performance", "teste de estresse",
  "TestRun", "kind: TestRun", "k6.io/v1alpha1", "k6-operator", "k6 operator",
  "PrivateLoadZone", "private load zone", "parallelism" (of k6 runners),
  "k6_cr", "xk6", "xk6 build", "k6 extension", "k6/x/", "k6 studio",
  "k6 recorder", "HAR to k6", "handleSummary", "summary.json", "thresholds",
  "abortOnFail", "p(95)", "http_req_duration", "http_req_failed",
  "dropped_iterations", "constant-arrival-rate", "ramping-arrival-rate",
  "ramping-vus", "scenarios", "executor", "SharedArray", "k6/secrets",
  "k6/browser", "k6 cloud run", "Grafana Cloud k6", "k6 archive",
  "archive.tar", "k6 inspect", "k6 x mcp", "mcp-k6", "k6 x agent",
  "experimental-prometheus-rw", "K6_PROMETHEUS_RW_", "-o opentelemetry",
  "K6_OTEL_", "web dashboard", "K6_WEB_DASHBOARD", "grafana dashboard 19665",
  "18030", "setup-k6-action", "run-k6-action", "exit code 99",
  "coordinated omission", "open model", "closed model", "VUs", "RPS",
  "throughput SLO", "latency SLO". File patterns: `*.k6.js`, `*.k6.ts`,
  `k6/**/*.js`, `load-tests/**`, `perf/**`, `testrun*.yaml`, `*-testrun.yaml`,
  `privateloadzone*.yaml`, `summary.json`, `*.har` (for k6 Studio),
  `Dockerfile` that runs `xk6 build`, `.github/workflows/*` using
  `grafana/run-k6-action`. Ships five companion agents, a read-only toolkit
  (`k6-operator-doctor.sh`, `k6_guard.py`) and a read-only MCP server
  (`k6-guard`).
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: performance-engineering
  pattern: load-testing
  platform: kubernetes
  tools: k6, k6-operator, xk6, k6-studio, helm, kubectl, mcp-k6, mcp-grafana, context7
  k6_version: "2.4.0"
  k6_operator_version: "1.8.0"
  k6_operator_chart_version: "4.8.0"
  k6_studio_version: "2.1.3"
  last_verified: "2026-12-12"
---

# Load tests with Grafana k6 and the k6-operator

A load test sends real traffic to a real system. This skill turns that into a repeatable engineering loop: **model the workload → write the script → run it distributed on Kubernetes with the k6-operator → read the results against SLOs → gate CI on them**. Each phase has an owner agent, verbatim commands and a guard tool. Every flag, field, version and URL here comes from the official docs, the k6 / k6-operator source code or release notes listed in [References](#references). Where the docs and the code disagree, the code wins, and the conflict is called out.

Neighbours: Prometheus / Grafana stack operations → `operations/observability-stack`; generic cluster Day-2 → `operations/kubernetes-operations`; workflow authoring → `platform-engineering/github-actions`; chart packaging → `platform-engineering/helm-chart-packages`; Kafka producer/consumer load with xk6-kafka → `platform-engineering/kafka-load-test`; K3s cluster install and operations (installs k6-operator via the k3s Helm controller) → `platform-engineering/k3s`.

---

## CORE PRINCIPLES (non-negotiable)

1. **Load is never started without explicit human approval.** Any of these generates real traffic: `k6 run` against a non-local target, `k6 cloud run`, `kubectl apply` of a `TestRun`, `helm`/CronJob that creates one, `run_script` of the mcp-k6 server. Before running, state and get a "yes" for: **target (base URL / host), peak rate or VUs, duration, and when**. Unapproved load on production is an incident; on shared staging it ruins someone else's test. Validation (`k6 inspect`, `k6 archive`, `k6_guard.py lint`, `validate_script` against a local mock) is not load.
2. **Thresholds encode SLOs. A test without thresholds is a demo.** With no thresholds k6 always exits 0. Every script that may run in CI has `options.thresholds` for at least error rate (`http_req_failed`) and latency (`http_req_duration` p95/p99), plus `checks` if checks exist. A failed threshold exits **99**.
3. **Use the open model (arrival-rate executors) for throughput SLOs.** Closed-model VU loops slow down when the system slows down (coordinated omission) and hide the problem. "Must serve 300 req/s at p95 < 400 ms" ⇒ `constant-arrival-rate` / `ramping-arrival-rate`, and watch `dropped_iterations`.
4. **Smoke before load.** Every script runs first as a smoke test (1–5 VUs, 30 s–3 min). Then average-load, then stress / spike / soak / breakpoint. On the operator, run `parallelism: 1` before scaling out.
5. **Secrets never live in scripts, ConfigMaps or `arguments`.** Use `k6/secrets` (`--secret-source`) or env injected from a Kubernetes `Secret` (`runner.env[].valueFrom.secretKeyRef` / `envFrom`). Scripts in a ConfigMap are readable by anyone with `get configmaps`.
6. **Tag dynamic URLs with `name`.** `/users/123`, `/users/124`, … each become a time series and blow up metric cardinality on the load generator and in Prometheus. Use `{ tags: { name: 'GET /users/:id' } }` or the `http.url` template tag.
7. **Pin versions.** Pin `k6` in CI (`setup-k6-action` `k6-version`), the operator chart (`--version 4.8.0`), and **always set `runner.image`** in a TestRun. The docs and the code disagree on the default runner image, and `grafana/k6:latest` drifts.
8. **Measure the load generator too.** A saturated runner (CPU > 80 %, memory > 90 %, NIC full) produces latency that belongs to the client, not the system under test.
9. **The CI gate is the runner exit code, not the TestRun stage.** A TestRun whose thresholds failed still reaches stage `finished`.
10. **Test pre-production that looks like production.** Breakpoint tests do not belong in autoscaling environments unless autoscaling is what you test.

---

## Scope and version gate (do this before any phase)

Run these before writing or reviewing anything. The answers decide which syntax is valid.

```bash
k6 version                                   # local binary; expect v2.x (latest 2.4.0)
kubectl get crd testruns.k6.io privateloadzones.k6.io
kubectl -n k6-operator-system get deploy k6-operator-controller-manager \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="manager")].image}{"\n"}'
# expect ghcr.io/grafana/k6-operator:controller-v1.8.0
helm -n k6-operator-system list              # chart k6-operator-4.8.0 if installed via Helm
bash engineering/load-tests/tools/k6-operator-doctor.sh   # full read-only readiness check
```

Pinned versions this skill was verified against (2026-12-12):

| Component | Version | Note |
|---|---|---|
| k6 | **v2.4.0** (2026-11-12) | v1.x line still patched (v1.8.3) |
| k6-operator | **v1.8.0** (2026-12-10) | SemVer since v1.0.0, minor release about every 8 weeks |
| Helm chart `grafana/k6-operator` | **4.8.0** | appVersion `1.8.0` |
| Runner image | pin `grafana/k6:2.4.0` (what `k6_guard.py render-testrun` emits) | the operator falls back to `grafana/k6:latest` when `runner.image` is unset — never rely on that |
| k6 Studio | **v2.1.3** (2026-11-12) | desktop app |

### k6 v2 breaking changes (v2.0.0, 2026-05-11)

Old snippets on the web break silently against v2. Rewrite them:

| Removed / changed in v2 | Use instead |
|---|---|
| `k6 pause`, `k6 resume`, `k6 scale`, `k6 status` | Nothing; stop with Ctrl-C / `exec.test.abort()` |
| `externally-controlled` executor | Any of the six remaining executors |
| `k6 login` (cloud and influxdb) | `k6 cloud login --token <TOKEN> --stack <STACK>`; `K6_INFLUXDB_*` env vars |
| `k6 cloud script.js` | `k6 cloud run script.js` |
| `k6 cloud --upload-only` | `k6 cloud upload script.js` |
| `--no-summary` (and the `legacy` summary mode) | `--summary-mode=disabled` |
| `options.ext.loadimpact` | `options.cloud` |
| Implicit cloud stack | Stack is mandatory: `K6_CLOUD_STACK_ID` or `options.cloud.stackID` |
| `k6/experimental/redis` | `k6/x/redis` (auto-resolved extension) |
| OTel `exporterType` option | `K6_OTEL_EXPORTER_PROTOCOL` |
| `K6_BINARY_PROVISIONING`, `K6_ENABLE_COMMUNITY_EXTENSIONS` | Removed (auto extension resolution is the default) |
| `browser_web_vital_fid` | `browser_web_vital_inp` |
| REST API server always on | Needs `--address` |
| Go module `go.k6.io/k6` | `go.k6.io/k6/v2` (extension authors) |
| — | New: `--out web-dashboard`, exit code 97 for non-threshold cloud aborts |

Later minors: v2.2.0 streams cloud logs by default (`--no-cloud-logs` to opt out); v2.3.0 adds `--scenario <name>` (not combinable with `--vus` / `--duration`), `--once`, `K6_PROMETHEUS_RW_LABELS`, `--log-ns-timestamps`; **v2.4.0 deprecates the built-in `influxdb` and `experimental-prometheus-rw` outputs (removal planned for v3) — migrate to `-o opentelemetry`**. Both still work in v2.x. v2.4.0 also adds `--http-debug-redact` and `http.query()`.

---

## Capability map

| Phase | Question it answers | Owner agent | Tools |
|---|---|---|---|
| A. Strategy & workload model | What load, what shape, which SLOs? | `k6-test-strategist` | Context7 `/grafana/k6-docs`, mcp-k6 `get_documentation` |
| B. Script authoring | Does the script model the users correctly? | `k6-script-author` | k6 Studio, `k6_guard.py lint`, mcp-k6 `validate_script`, `k6 inspect` |
| C. Distributed execution | How does it run on the cluster? | `k6-operator-engineer` | `k6-operator-doctor.sh`, `k6_guard.py render-testrun`, `k6 archive`, Helm |
| D. Observability & analysis | Did it meet the SLOs? Where is the bottleneck? | `k6-results-analyst` | `k6_guard.py summary` / `compare`, mcp-grafana, dashboards 19665 / 18030 |
| E. CI/CD & scheduling | How is it gated and repeated? | `k6-pipeline-integrator` | `k6_guard.py status`, run-k6-action, CronJob |

---

## Phase A — Test strategy & workload model

Owner: **`k6-test-strategist`**. Output: a one-page test plan (goal, SLOs → thresholds, test type, executor, profile, target environment, approval) that the script author can implement without guessing.

### A.1 Test types and their stage shapes

Reuse the same script for every type and change only `options`.

| Type | Purpose | Typical shape (docs) |
|---|---|---|
| Smoke | Script works, system answers under minimal load | `vus: 3, duration: '1m'` (2–5 VUs, 30 s–3 min) |
| Average-load | Behaviour under normal production load | 5 m ramp to 100 → 30 m at 100 → 5 m ramp down |
| Stress | Behaviour above normal load | 10 m ramp to 200 → 30 m at 200 → 5 m ramp down |
| Soak | Degradation over time (leaks, pools, disk) | 5 m ramp to 100 → 8 h at 100 → 5 m down (3–72 h) |
| Spike | Sudden surge, no plateau | 2 m ramp to 2000 → 1 m down to 0 |
| Breakpoint | Find the limit | `ramping-arrival-rate`, one 2 h stage to a very high target, `abortOnFail` thresholds |

```javascript
// smoke
export const options = { vus: 3, duration: '1m' };
// average-load
export const options = { stages: [{ duration: '5m', target: 100 }, { duration: '30m', target: 100 }, { duration: '5m', target: 0 }] };
// stress
export const options = { stages: [{ duration: '10m', target: 200 }, { duration: '30m', target: 200 }, { duration: '5m', target: 0 }] };
// soak
export const options = { stages: [{ duration: '5m', target: 100 }, { duration: '8h', target: 100 }, { duration: '5m', target: 0 }] };
// spike
export const options = { stages: [{ duration: '2m', target: 2000 }, { duration: '1m', target: 0 }] };

// breakpoint (open model, stops itself when the SLO breaks)
export const options = {
  scenarios: {
    breakpoint: {
      executor: 'ramping-arrival-rate',
      preAllocatedVUs: 100,
      maxVUs: 5000,
      stages: [{ duration: '2h', target: 20000 }],
    },
  },
  thresholds: {
    http_req_failed: [{ threshold: 'rate<0.05', abortOnFail: true, delayAbortEval: '30s' }],
    http_req_duration: [{ threshold: 'p(95)<2000', abortOnFail: true, delayAbortEval: '30s' }],
  },
};
```

Order: smoke → average-load → (stress | spike | soak | breakpoint). Never jump straight to stress.

### A.2 From SLO to thresholds

| SLO statement | Threshold |
|---|---|
| "99 % of requests succeed" | `http_req_failed: ['rate<0.01']` |
| "p95 latency under 400 ms, p99 under 1 s" | `http_req_duration: ['p(95)<400', 'p(99)<1000']` |
| "Checkout API p95 < 300 ms" (one endpoint) | `'http_req_duration{name:checkout}': ['p(95)<300']` |
| "Functional checks pass 99 % of the time" | `checks: ['rate>0.99']` |
| "We really sent the planned rate" | `dropped_iterations: ['count<10']` |
| "Whole checkout flow < 2 s on average" | `'group_duration{group:::checkout}': ['avg<2000']` |
| "Stop burning the system once broken" | `{ threshold: 'p(99)<1000', abortOnFail: true, delayAbortEval: '10s' }` |

Aggregations per metric type: Counter → `count`, `rate`; Gauge → `value`; Rate → `rate`; Trend → `avg`, `min`, `max`, `med`, `p(N)`. Duplicate threshold keys in the object: the last one wins. Checks never fail a test on their own; only thresholds do.

```javascript
export const options = {
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<400', 'p(99)<1000'],
    'http_req_duration{type:API}': ['p(95)<300'],
    checks: ['rate>0.99'],
    dropped_iterations: ['count<10'],
  },
};
```

### A.3 Open vs closed model

| | Closed model | Open model |
|---|---|---|
| Executors | `shared-iterations`, `per-vu-iterations`, `constant-vus`, `ramping-vus` | `constant-arrival-rate`, `ramping-arrival-rate` |
| You control | Concurrent users (VUs) | Iterations started per time unit |
| When the system slows down | Throughput drops with it (coordinated omission) | Rate holds; k6 adds VUs up to `maxVUs`, then drops iterations |
| Think time | `sleep()` inside the iteration models pacing | **No trailing `sleep()`**; the rate is the pacing |
| Use for | User-journey realism, browser tests, session-bound flows | Throughput / latency SLOs, APIs, capacity |

### A.4 Executor selection

| Executor | Model | Required | Defaults / notes | Pick when |
|---|---|---|---|---|
| `shared-iterations` | closed | — | `vus: 1`, `iterations: 1`, `maxDuration: '10m'` | Fixed amount of work, finish as fast as possible |
| `per-vu-iterations` | closed | — | each VU runs `iterations` | Each VU must do exactly N iterations (data partitioning) |
| `constant-vus` | closed | `duration` | | Steady concurrency |
| `ramping-vus` | closed | `stages` | `startVUs: 1`, `gracefulRampDown: '30s'` | Classic ramp profiles (the test-type shapes above) |
| `constant-arrival-rate` | open | `duration`, `rate`, `preAllocatedVUs` | `timeUnit: '1s'`, `maxVUs` | Steady throughput SLO |
| `ramping-arrival-rate` | open | `stages`, `preAllocatedVUs` | `startRate: 0`, `timeUnit: '1s'`, `maxVUs` | Throughput ramps, breakpoint |

Common scenario options: `executor`, `startTime` (`'0s'`), `gracefulStop` (`'30s'`), `exec` (`'default'`), `env`, `tags`, `options` (e.g. `{ browser: { type: 'chromium' } }`). Run only one scenario with `k6 run --scenario <name>` (v2.3+).

```javascript
export const options = {
  scenarios: {
    browse: {
      executor: 'ramping-vus',
      stages: [
        { duration: '2m', target: 50 },
        { duration: '10m', target: 50 },
        { duration: '1m', target: 0 },
      ],
      exec: 'browse',
    },
    checkout: {
      executor: 'constant-arrival-rate',
      rate: 50,
      timeUnit: '1s',
      duration: '10m',
      preAllocatedVUs: 50,
      maxVUs: 200,
      startTime: '1m',
      exec: 'checkout',
      tags: { flow: 'checkout' },
    },
  },
  thresholds: {
    'http_req_duration{flow:checkout}': ['p(95)<400'],
    http_req_failed: ['rate<0.01'],
    dropped_iterations: ['count<10'],
  },
};
```

Sizing VUs for an arrival-rate scenario (Little's law): `preAllocatedVUs ≈ rate × expected iteration duration (s)`; set `maxVUs` to 2–4× that as headroom.

### A.5 `dropped_iterations`

`dropped_iterations` counts iterations an arrival-rate executor could not start because no VU was free.

| When it appears | Meaning | Action |
|---|---|---|
| Early in the test | `preAllocatedVUs` / `maxVUs` too low for the rate | Raise them; re-run |
| Late, growing with load | The system under test is slowing down; VUs are stuck waiting | This is a finding: latency SLO is breaking |
| Any time with a busy runner | Load generator saturated | Check runner CPU; add runners / resources |

Always threshold it (`dropped_iterations: ['count<N']`) — otherwise a test can "pass" while sending a fraction of the planned load.

### A.6 Test plan template (strategist hand-off)

```markdown
## Load test plan: <service> <test type>
- Goal: <question this run answers>
- Target: <base URL> in <environment>   (NOT production unless signed off by <owner>)
- SLOs → thresholds: <table>
- Model: open (constant-arrival-rate 120 it/s) / closed (ramping-vus 0→200)
- Profile: <stages>, total duration <X>
- Data: <users.csv, 5k rows, unique per VU>
- Execution: k6-operator TestRun, parallelism <N>, runner image grafana/k6:2.4.0
- Observability: -o opentelemetry → <collector>; dashboards; handleSummary → summary.json
- Approval: <name>, <date/time window>, peak <rate>, duration <X>
```

---

## Phase B — Script authoring

Owner: **`k6-script-author`**. Output: a script that passes `k6_guard.py lint` with no `error` findings, runs green as a smoke test, and carries the thresholds from Phase A.

### B.1 Lifecycle

| Stage | Runs | Can do | Cannot do |
|---|---|---|---|
| init (top-level code) | Once per VU (plus once for options) | `import`, `open()`, `SharedArray`, create custom metrics, `options` | HTTP requests |
| `setup()` | Once | HTTP, return JSON-serialisable data | — |
| `default(data)` / scenario `exec` functions | Every iteration | Everything VU code can do | `open()` |
| `teardown(data)` | Once at the end (skipped if `setup()` throws) | HTTP, clean-up | — |
| `handleSummary(data)` | Once after the run | Return a map of outputs | — |

`setupTimeout` defaults to `60s`. The cookie jar is reset each iteration. Skip with `--no-setup` / `--no-teardown`.

```javascript
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  vus: 3,
  duration: '1m',
  thresholds: { http_req_failed: ['rate<0.01'], http_req_duration: ['p(95)<500'] },
};

const BASE_URL = __ENV.BASE_URL || 'https://quickpizza.grafana.com';   // init

export function setup() {
  const res = http.post(`${BASE_URL}/api/users/token/login`,
    JSON.stringify({ username: __ENV.USERNAME, password: __ENV.PASSWORD }),
    { headers: { 'Content-Type': 'application/json' }, tags: { name: 'login' } });
  return { token: res.json('token') };
}

export default function (data) {
  const res = http.get(`${BASE_URL}/api/tools`, {
    headers: { Authorization: `Token ${data.token}` },
    tags: { name: 'GET /api/tools' },
  });
  check(res, { 'status is 200': (r) => r.status === 200 });
  sleep(1);
}

export function teardown(data) {}
```

### B.2 JavaScript and TypeScript

- k6 v1+ runs `.ts` natively: `k6 run script.ts`. esbuild strips the types; **there is no type-check**, so run `tsc --noEmit` separately if you need it.
- `--compatibility-mode=extended` (default) or `base`. The old `experimental_enhanced` mode is gone; do not copy it from old READMEs.
- ES modules only (`import`); remote modules from `https://jslib.k6.io/...` work.

### B.3 Modules at a glance

| Import | Use |
|---|---|
| `k6` | `check`, `fail`, `group`, `randomSeed`, `sleep` |
| `k6/http` | `get`, `post`, `put`, `patch`, `del`, `head`, `options`, `request`, `asyncRequest`, `batch`, `query` (v2.4), `cookieJar`, `file`, `url`, `expectedStatuses`, `setResponseCallback` |
| `k6/metrics` | `Counter`, `Gauge`, `Rate`, `Trend` |
| `k6/data` | `SharedArray` |
| `k6/execution` | `exec` (instance / scenario / test / vu info, `exec.test.abort()`) |
| `k6/secrets` | `secrets.get()`, `secrets.source(name).get()` |
| `k6/browser` | Chromium-based browser tests |
| `k6/net/grpc` | gRPC `Client`, `Stream` |
| `k6/websockets` | Event-loop WebSocket API (`k6/ws` is the legacy blocking API) |
| `k6/html` | `parseHTML` |
| `k6/crypto` | Legacy hashing / HMAC (global WebCrypto `crypto` also available) |
| `k6/experimental/*` | `csv`, `fs`, `streams` — experimental; may change without notice |

### B.4 HTTP, checks, groups, tags

```javascript
import http from 'k6/http';
import { check, group } from 'k6';

const params = {
  headers: { 'Content-Type': 'application/json' },
  tags: { name: 'login' },
  timeout: '60s',                 // default request timeout is 60s
};

export default function () {
  group('checkout', function () {
    const res = http.post('https://quickpizza.grafana.com/api/users/token/login',
      JSON.stringify({ username: 'u', password: 'p' }), params);
    check(res, {
      'status 200': (r) => r.status === 200,
      'has token': (r) => r.json('token') !== undefined,
    });

    const responses = http.batch([
      ['GET', 'https://quickpizza.grafana.com/'],
      ['GET', 'https://quickpizza.grafana.com/api/tools', null, { tags: { ctype: 'json' } }],
    ]);
  });
}
```

Expected statuses (what counts towards `http_req_failed`; default 200–399):

```javascript
http.setResponseCallback(http.expectedStatuses({ min: 200, max: 300 }));            // global
http.get(url, { responseCallback: http.expectedStatuses(404, { min: 200, max: 299 }) }); // per request
http.get(url, { responseCallback: null });   // this request does not emit http_req_failed
```

URL grouping — mandatory for dynamic URLs:

```javascript
// Option 1: explicit name tag
http.get(`${BASE_URL}/posts/${id}`, { tags: { name: 'PostsItemURL' } });

// Option 2: http.url template tag (sets name to the template automatically)
http.get(http.url`${BASE_URL}/posts/${id}`);
```

System tags emitted by default: `proto`, `subproto`, `status`, `method`, `url`, `name`, `group`, `check`, `error`, `error_code`, `tls_version`, `scenario`, `service`, `expected_response` (`vu`, `iter`, `ip`, `ocsp_status` are off by default). Groups produce `group_duration` with paths like `::parent::child`; do not wrap every request in a group (cardinality and CPU). For per-stage tagging use `tagWithCurrentStageIndex()` / `tagWithCurrentStageProfile()` from `https://jslib.k6.io/k6-utils/1.2.0/index.js`. High-cardinality data (request IDs) goes to `exec.vu.metrics.metadata`, which cannot be used in thresholds.

### B.5 Custom metrics

Create them in the init context only:

```javascript
import http from 'k6/http';
import { Counter, Gauge, Rate, Trend } from 'k6/metrics';

const waitingTime = new Trend('waiting_time', true);   // true = display as time
const ordersCreated = new Counter('orders_created');
const cartErrors = new Rate('cart_errors');

export const options = {
  thresholds: {
    waiting_time: ['p(95)<300'],
    cart_errors: ['rate<0.01'],
  },
};

export default function () {
  const r = http.get('https://quickpizza.grafana.com');
  waitingTime.add(r.timings.waiting, { my_tag: 'x' });
  cartErrors.add(r.status >= 400);
  ordersCreated.add(1);
}
```

Built-in HTTP timings: `http_req_duration` = `http_req_sending` + `http_req_waiting` (TTFB) + `http_req_receiving`; connection set-up is in `http_req_blocked`, `http_req_connecting`, `http_req_tls_handshaking`.

### B.6 Correlation (dynamic data)

```javascript
import { findBetween } from 'https://jslib.k6.io/k6-utils/1.2.0/index.js';

let res = http.get(`${BASE_URL}/login`);
const token = res.json().access;                                    // JSON body
const redir = res.html().find('input[name=redir]').attr('value');   // HTML (needs the body)
res = res.submitForm({ formSelector: 'form', fields: { login: 'x' } });
const id = findBetween(res.body, '"id":"', '"');                     // free text
```

With `discardResponseBodies: true`, opt back in per request with `{ responseType: 'text' }` wherever you correlate.

### B.7 Parameterization with SharedArray

`SharedArray` is read-only, built once and shared by all VUs; plain arrays are copied into every VU (memory × VUs).

```javascript
import { SharedArray } from 'k6/data';
import exec from 'k6/execution';
import papaparse from 'https://jslib.k6.io/papaparse/5.1.1/index.js';

const users = new SharedArray('users', function () {
  return JSON.parse(open('./data.json')).users;   // must return an array; runs once
});

const csvData = new SharedArray('csv', function () {
  return papaparse.parse(open('./data.csv'), { header: true }).data;
});

export default function () {
  const perIteration = csvData[exec.scenario.iterationInTest % csvData.length];  // unique per iteration
  const perVU = users[(exec.vu.idInTest - 1) % users.length];                     // unique per VU
}
```

Environment variables: `__ENV.NAME` (set with `-e NAME=value`, or from the runner pod env), `__VU`, `__ITER`. Always give env-driven values a default (`__ENV.TEST_VUS || 10`).

### B.8 Secrets

```javascript
import http from 'k6/http';
import secrets from 'k6/secrets';

export default async function () {
  const apiKey = await secrets.get('api_key');                    // default source
  const other = await secrets.source('another').get('key');       // named source
  http.get(`${__ENV.BASE_URL}/me`, { headers: { 'X-Api-Key': apiKey } });
}
```

```bash
k6 run --secret-source=file=file.secret script.js           # key=value lines
k6 run --secret-source=mock=default,api_key="fake" script.js # local testing only
```

Source types: `file`, `mock`, `url`, `cloud`. Secret values are redacted in logs as `***SECRET_REDACTED***`. In the operator, mount the secret file from a Kubernetes `Secret` (or use `runner.env[].valueFrom.secretKeyRef`) — never put values in the ConfigMap or `arguments`.

### B.9 Think time

```javascript
import { sleep } from 'k6';
sleep(Math.random() * 3 + 1);   // closed model only: random 1–4 s user pacing
```

Arrival-rate iterations must not end in `sleep()`; the rate already paces them, and the sleep only ties up VUs.

### B.10 Browser tests (`k6/browser`)

```javascript
import { browser } from 'k6/browser';
import { check } from 'k6';

export const options = {
  scenarios: {
    ui: {
      executor: 'shared-iterations',
      options: { browser: { type: 'chromium' } },
    },
  },
  thresholds: { browser_web_vital_lcp: ['p(75)<2500'], checks: ['rate>0.99'] },
};

export default async function () {
  const page = await browser.newPage();
  try {
    await page.goto('https://quickpizza.grafana.com/');
  } finally {
    await page.close();
  }
}
```

Env vars: `K6_BROWSER_HEADLESS` (default `true`), `K6_BROWSER_ARGS` (no `--` prefix), `K6_BROWSER_EXECUTABLE_PATH`, `K6_BROWSER_TIMEOUT` (`30s`), `K6_BROWSER_DEBUG`, `K6_BROWSER_IGNORE_DEFAULT_ARGS`, `K6_BROWSER_TRACES_METADATA`. Metrics: `browser_web_vital_{cls,inp,lcp,fcp,ttfb}` (FID removed in v2), `browser_http_req_duration`, `browser_http_req_failed`, `browser_data_received` / `_sent`. Docker image: `grafana/k6:master-with-browser` (runs without sandbox — trusted sites only). Browser VUs are expensive: mix a few browser VUs with protocol-level load rather than running thousands of browsers.

### B.11 gRPC and WebSocket (briefly)

```javascript
import grpc from 'k6/net/grpc';
const client = new grpc.Client();
client.load(['definitions'], 'hello.proto');          // init context only

export default () => {
  client.connect('grpc.example.internal:443');
  const res = client.invoke('hello.HelloService/SayHello', { greeting: 'k6' });
  client.close();
};
```

gRPC metrics: `grpc_req_duration` (threshold it like `http_req_duration`); `response.error.details` is available since v2.4. For WebSockets prefer `k6/websockets` (event loop) over legacy `k6/ws`; metrics are `ws_connecting`, `ws_msgs_received`, `ws_msgs_sent`, `ws_ping`, `ws_session_duration`, `ws_sessions`.

### B.12 k6 Studio (record → generate → debug → export)

k6 Studio is a free, open-source desktop app (macOS, Windows, Linux) that records a user flow and generates a k6 script. Requires Google Chrome (Chromium on ARM64 Linux). Install from the GitHub releases: `k6.Studio-{VERSION}-arm64.dmg` / `-x64.dmg`, `-Setup.exe`, `-amd64.deb` (`sudo dpkg -i ...`), `-x86_64.rpm`. macOS / Windows auto-update; Linux updates are manual. Latest: v2.1.3 (security update); v2.0.0 made browser recording and autocorrelation GA.

1. **Recorder.** Opens a browser whose traffic goes through a mitmproxy-based proxy and saves a **HAR**. Static assets are hidden by default. Browser events (navigation, clicks, input, selects, form submit) are captured by default; the in-browser toolbox adds assertions and "Wait for element". "Create test" → **HTTP test** (Generator) or **Browser test** (browser test editor).
2. **Generator** (HAR → protocol script). Rules, applied in order:
   - **Verification** (on by default): a check that each response status equals the recorded one.
   - **Correlation**: Extractor + Replacer, filtered by path (text or regex), targeting headers / body / URL; selectors Begin-End (`/products/` … `/details`), Regex with a capture group (`Bearer (.+)`), JSON dot path (`details.id`, `tags.0`).
   - **Parameterization**: replace matched values with text, a variable, a data-file property, or custom code (must `return`).
   - **Custom code**: a JS snippet before / after matched requests.
   - **Autocorrelate**: AI rule creation via Grafana Assistant (needs a Grafana Cloud account, a recording and the proxy running).
   - Test options: load profile (Ramping VUs or Shared iterations), thresholds (with stop-on-fail), think time, load zones (cloud only → `options.cloud.distribution`).
   - Test data: variables (`VARS["NAME"]` in custom code); data files CSV (header row) or JSON (flat arrays), up to 10 MB each, one unique item per iteration.
   - **Allowed hosts**: drop third-party and static hosts from the HAR before export.
3. **Debugger / Validator**: runs one iteration, shows requests, logs, checks and the script. Works with any k6 script.
4. **Export** the script, then treat it as a draft: convert the load profile to the Phase A executor (Studio offers only ramping-vus / shared-iterations), add `name` tags, move credentials to `k6/secrets`, add SLO thresholds, and run `k6_guard.py lint`.

### B.13 Extensions and xk6

Extension types: JavaScript (`k6/x/...`), Output (`--out`), Secret source, Subcommand (`k6 x <name>`).

**Automatic extension resolution** (default since k6 v1.2): importing `k6/x/<name>` makes k6 fetch a matching build.

```javascript
'use k6 = 1.0.0';                          // optional version directives, top of file
'use k6 with k6/x/faker <= 0.4.3';
import faker from 'k6/x/faker';
```

Limits: only official and community-tier extensions; output extensions are **not** resolved; does not work with scripts from stdin (only `.js`, `.ts`, `.tar`); ESM `import` only. Disable with `K6_AUTO_EXTENSION_RESOLUTION=false`. Known issue grafana/k6#6622: every run contacts the build service, so parallel runs get HTTP 429 — run `k6 inspect` once, keep the cached binary, and set `K6_AUTO_EXTENSION_RESOLUTION=false`. `k6 x explore` lists resolvable extensions. **On the operator, bake extensions into the runner image** (§C.6) instead of relying on resolution from every pod.

**Custom binary with xk6:**

```bash
go install go.k6.io/xk6/cmd/xk6@v1.5.3
xk6 build --with github.com/grafana/xk6-sql@v0.0.1
# xk6 build [<k6_version>] [--output <file>] [--with <module>[@<version>][=<replacement>]] [--replace <module>=<replacement>]
./k6 run script.js

# Docker (Linux host); macOS: add -e GOOS=darwin; Windows: -e GOOS=windows and --output k6.exe
docker run --rm -u "$(id -u):$(id -g)" -v "${PWD}:/xk6" \
  grafana/xk6:1.5.3@sha256:b2bd5cc79adfd1c3327987ef8f27d2d5c96522ec68bdb1ebb3b94214e6aa1c6c build v0.45.1 \
  --with github.com/mostafa/xk6-kafka@v0.19.1
```

Extensions built for k6 v2 must use the module path `go.k6.io/k6/v2`. Official: xk6-faker, xk6-redis (`k6/x/redis`), xk6-mqtt, xk6-ssh, xk6-sql (+ drivers), xk6-dns, xk6-icmp, xk6-tcp, xk6-subcommand-agent (`k6 x agent`). Community: xk6-kafka, xk6-disruptor (fault injection), xk6-sse, xk6-kubernetes, xk6-loki. The old xk6-dashboard is now the built-in web dashboard.

### B.14 Authoring loop

```bash
python3 engineering/load-tests/tools/k6_guard.py lint script.js   # static checks, JSON findings
k6 inspect script.js                                              # options resolve? syntax ok?
k6 run --vus 1 --iterations 1 -e BASE_URL=http://localhost:8080 script.js   # local / mock only
# after approval only: smoke against the real target
k6 run -e BASE_URL=https://staging.example.com script.js
```

Useful debug flags: `--http-debug` / `--http-debug=full` (with `--http-debug-redact` in v2.4 to hide sensitive headers), `--verbose`, `--once` (v2.3).

---

## Phase C — Distributed execution with the k6-operator

Owner: **`k6-operator-engineer`**. Output: an installed, verified operator and a pinned, reviewed `TestRun` manifest. Applying it is gated by Core Principle 1.

### C.1 The operator is the execution model

Every load-generating run in this skill — smoke, average, stress, spike, soak, breakpoint, scheduled or CI-gated — is a `TestRun` executed by the k6-operator in the cluster. Local `k6 run` exists only for authoring and debugging the script (Phase B), never as the evidence for an SLO verdict.

| Case | How to run it |
|---|---|
| Targets reachable through cluster DNS; nightly staging regressions; runs where k8s events and logs are evidence | `TestRun`, `parallelism` sized per §C.7 |
| Load above one machine (~30–40k VUs / ~300k RPS per instance) | `TestRun` with `parallelism > 1` |
| Post-deploy smoke | `TestRun` with `parallelism: 1` and a 1–2 VU smoke profile (§A.1) |
| Browser-heavy tests | `TestRun` with a browser runner image and more memory per runner — each runner starts its own Chromium |
| Multi-region load | One `TestRun` per regional cluster, started together; aggregate by `testrun_name` / `instance_id` in the backend (the operator coordinates one cluster — multi-cluster is issue #240). `PrivateLoadZone` (§C.12) is only for teams already on Grafana Cloud k6 |

Migration path: make the script deterministic locally → run it as a TestRun with `parallelism: 1` and compare with the local run (this catches DNS, env, egress and image problems) → only then raise `parallelism`.

### C.2 Install

**Helm (preferred — release history, pinned version, CRDs upgraded with the chart):**

```bash
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update
helm upgrade --install k6-operator grafana/k6-operator \
  --namespace k6-operator-system --create-namespace \
  --version 4.8.0 -f values.yaml
```

```yaml
# values.yaml — production-leaning overrides (keys from charts/k6-operator/values.yaml, chart 4.8.0)
installCRDs: true                       # CRDs are templated, so helm upgrade updates them
manager:
  replicas: 1
  image:
    registry: ghcr.io
    repository: grafana/k6-operator
    tag: controller-v1.8.0
  logging:
    development: false                  # JSON logs instead of console format
  env:
    - name: WATCH_NAMESPACES            # narrow the watch on shared clusters
      value: "qa-load,perf"
  resources:
    limits: { cpu: 100m, memory: 100Mi }
    requests: { cpu: 100m, memory: 50Mi }
metrics:
  serviceMonitor:
    enabled: true                       # needs the Prometheus Operator CRDs
# rbac:
#   namespaced: true                    # skip cluster-wide RBAC
```

Other values: `global.image.registry`, `global.image.pullSecrets`, `customAnnotations` / `customLabels`, `podAnnotations` / `podLabels`, `nodeSelector` / `affinity` / `tolerations` (controller pod), `namespace.create`, `service.enabled` (default **`true`** — the inline comment saying false is wrong), `service.portName` (`https`), `manager.serviceAccount.{name,create}`, `manager.containerSecurityContext`, `manager.podSecurityContext`. The chart configures only the controller; it creates no TestRun or PrivateLoadZone.

**Bundle (labs; pinned to the commit of v1.8.0, checked, and committed to your repo — never pipe a URL into `kubectl`):**

```bash
curl -fsSL https://raw.githubusercontent.com/grafana/k6-operator/02ec6f55013f71c59268f9837f76200eb086f899/bundle.yaml -o k6-operator-bundle.yaml
echo "bac7df48f15aa1179cb792f28ed3b9c04a474916330aab068d2890143e995b58  k6-operator-bundle.yaml" | shasum -a 256 -c - \
  && kubectl apply -f k6-operator-bundle.yaml
```

The bundle creates the `k6-operator-system` namespace, CRDs, RBAC, the `k6-operator-controller-manager` Deployment (container `manager`, ServiceAccount `k6-operator-controller`) and the metrics Service.

**Makefile (contributors):** `git clone https://github.com/grafana/k6-operator && cd k6-operator && git checkout v1.8.0 && make deploy` (`make install` installs CRDs only). The doc's `git checkout v0.0.22` is stale; `main` is not guaranteed stable.

**Watch namespaces.** The default is all namespaces. Set `WATCH_NAMESPACE` (one) or `WATCH_NAMESPACES` (comma list) on the `manager` container — never both (`WATCH_NAMESPACE` is then ignored).

### C.3 Verify the install

```bash
bash engineering/load-tests/tools/k6-operator-doctor.sh                 # default namespace k6-operator-system
bash engineering/load-tests/tools/k6-operator-doctor.sh -n qa-load --context staging
# manual equivalent
kubectl get crd testruns.k6.io privateloadzones.k6.io
kubectl -n k6-operator-system rollout status deploy/k6-operator-controller-manager
kubectl -n k6-operator-system logs deploy/k6-operator-controller-manager -c manager --tail=50
```

Doctor exit codes: `0` ready, `2` no kubectl, `3` cluster unreachable, `4` CRDs missing, `5` controller not ready, `64` usage error.

### C.4 How a TestRun executes (from the v1.8.0 source)

1. **Validate.** `spec.Validate()`; failure → stage `error`. Deprecated fields emit a `DeprecatedField` Warning event. Stage → `initialization`.
2. **Initializer Job `<name>-initializer`.** Same image and pod settings as the runner unless `.spec.initializer` is set. Runs `k6 inspect --execution-requirements <script>` then `k6 archive ... -O /tmp/<file>.archived.tar`, and the operator reads the JSON from the pod log. Stage → `initialized`.
3. **Runner Jobs `<name>-1 … <name>-N`** plus Services `<name>-service-<i>` on port **6565**. `BackoffLimit: 0`, `RestartPolicy: Never`, container `k6`, labels `app: k6` and **`k6_cr: <name>`**. Command:
   `k6 run [--quiet] [--execution-segment=<(i-1)/n>:<i/n> --execution-segment-sequence=0,1/n,...,1] <args> <script> --address=0.0.0.0:6565 [--paused] --tag instance_id=<i> --tag testrun_name=<name>`. Stage → `created`.
4. **Start.** When all runners are ready, the test is resumed via the k6 REST API (`PATCH http://<runner>:6565/v1/status` with `{"data":{"attributes":{"paused":false},"id":"default","type":"status"}}`). **Since v1.8.0 the controller does this itself** unless `.spec.starter` is set (then a `<name>-starter` pod, container `k6-curl`, does it; PLZ runs still use a starter pod). Stage → `started`, condition `TestRunRunning=True`.
5. **Stop** (abort): a `<name>-stopper` Job PATCHes the status. Stage → `stopped`.
6. **Finish.** When every runner Job has `Active==0` → stage **`finished`** and `TestRunRunning=False`. Failed runner Jobs are only counted in the controller log (`"%d/%d jobs complete, %d failed"`). **Failed thresholds do NOT set stage `error`.**
7. **Cleanup.** With `cleanup: post`, in stage `finished` or `error` the TestRun and everything it owns (Jobs, Pods, Services) is deleted.

Stages: `initialization` → `initialized` → `created` → `started` → (`stopped`) → `finished`, or `error`. Conditions: `TestRunRunning`, `CloudTestRun`, `CloudTestRunCreated`, `CloudTestRunFinalized`, and PLZ-only `SetupExecuted`, `TeardownExecuted`, `CloudPLZTestRun`, `CloudTestRunAborted`. **There is no `TestRunFinished` condition.** `kubectl get testrun` prints `Stage`, `Age`, `TestRunID`.

### C.5 TestRun anatomy (annotated)

```yaml
apiVersion: k6.io/v1alpha1             # the only API version; kind K6 was removed in v0.0.19
kind: TestRun
metadata:
  name: checkout-average               # unique per namespace; delete before re-applying the same name
  namespace: qa-load
spec:
  parallelism: 4                       # REQUIRED, > 0. Number of runner pods. SPLITS the load (execution segments)
  script:                              # REQUIRED: exactly one of configMap / volumeClaim / localFile
    configMap:
      name: checkout-test              # same namespace as the TestRun
      file: archive.tar                # a .js or .tar key in the ConfigMap
  separate: true                       # one runner per node via podAntiAffinity (overwrites runner.affinity)
  # cleanup: post                      # deletes pods BEFORE CI can read exit codes/logs — leave off in CI
  args:                                # v1.6.0+; exact argv, overrides `arguments`; $(VAR) expands from env, $$ escapes
    - --tag
    - testid=checkout-average
    - --summary-trend-stats
    - avg,min,med,p(90),p(95),p(99),max
    - -o
    - opentelemetry
  # arguments: --tag testid=checkout-average   # legacy space-separated string; breaks on quotes (issue #211)
  # quiet: "true"                      # default "true" → --quiet
  # paused: "true"                     # default "true"; "false" skips --paused (can skew results)
  runner:
    image: grafana/k6:2.4.0            # ALWAYS pin; docs and code disagree on the default image
    imagePullPolicy: IfNotPresent
    metadata:
      labels: { team: payments }       # Istio sidecar labels go here, too
    env:
      - name: BASE_URL
        value: https://checkout.staging.svc.cluster.local
      - name: API_KEY
        valueFrom:
          secretKeyRef: { name: checkout-load-secrets, key: api-key }
      - name: K6_OTEL_EXPORTER_PROTOCOL
        value: http/protobuf
      - name: K6_OTEL_HTTP_EXPORTER_ENDPOINT
        value: otel-collector.observability.svc.cluster.local:4318
    resources:
      requests: { cpu: 500m, memory: 512Mi }
      limits: { cpu: "1", memory: 1Gi }
    securityContext: { runAsUser: 1000, runAsGroup: 1000, runAsNonRoot: true }
    nodeSelector: { workload: load-generators }
    # serviceAccountName: k6-runner    # must exist, or the operator waits forever (issue #260)
  # initializer: { disabled: true }    # skip inspection; only when the script is known-good; ignored for cloud output
  # starter: {}                        # force a starter pod (pre-v1.8 behaviour); also configures the stopper
```

Other pod-spec fields accepted by `runner`, `starter` and `initializer`: `affinity`, `automountServiceAccountToken`, `containerSecurityContext`, `envFrom`, `imagePullSecrets`, `initContainers`, `livenessProbe`, `readinessProbe`, `priorityClassName`, `schedulerName` (v1.5.0), `tolerations`, `topologySpreadConstraints`, `volumeMounts`, `volumes`. Extra container ports: `.spec.ports` (6565 is always configured). `.spec.testRunId` and `.spec.token` are reserved for Grafana Cloud k6 — never set them. `.spec.scuttle` is deprecated since v1.5.0. All pods get `terminationGracePeriodSeconds: 30` since v1.5.0.

Render instead of hand-writing:

```bash
python3 engineering/load-tests/tools/k6_guard.py render-testrun \
  --name checkout-average --configmap checkout-test --file archive.tar \
  --namespace qa-load --parallelism 4 --image grafana/k6:2.4.0 \
  --arguments "--tag testid=checkout-average" --separate --no-cleanup > testrun.yaml
# prints YAML only — review it, get approval, then apply
```

### C.6 Script delivery

| Source | Best for | Pitfalls |
|---|---|---|
| ConfigMap (`script.configMap`) | Small scripts, the default | **1,048,576-byte limit**; stale keys after edits |
| ConfigMap holding a `k6 archive` tar | Multi-file scripts, data files | Options and env frozen at archive time |
| PVC (`script.volumeClaim`) | Big archives, large data | Mounted at `/test/`; imports must live under it; wrong path / access mode |
| Image (`script.localFile`) | Pinned artifacts, extensions | Tag drift, missing file |

```bash
# single file — idempotent create-or-update
kubectl -n qa-load create configmap checkout-test --from-file=test.js \
  --dry-run=client -o yaml | kubectl apply -f -

# multi-file: always ship an archive (one self-contained tar, modules + open() files resolved)
k6 archive test.js                              # -> archive.tar
ls -l archive.tar                               # must be < 1048576 bytes for a ConfigMap
kubectl -n qa-load create configmap checkout-test --from-file=archive.tar \
  --dry-run=client -o yaml | kubectl apply -f -
# spec.script.configMap: { name: checkout-test, file: archive.tar }
```

**Archive gotcha.** `k6 archive` freezes options at archive time. `TEST_VUS=4 k6 archive --include-system-env-vars test.js` runs 4 VUs even with `runner.env TEST_VUS=42` (although `__ENV.TEST_VUS` reads 42 inside the script). Without `--include-system-env-vars` the script's own default applies. Rule: give every env-driven option a default (`__ENV.TEST_VUS || 10`), and do not archive with `--include-system-env-vars` unless you mean to freeze values.

PVC:

```yaml
spec:
  script:
    volumeClaim:
      name: stress-test-volumeclaim
      file: test.js            # resolved under /test/ (subdir/test.js allowed)
      readOnly: true
```

Debug a PVC path with a busybox pod that mounts the claim at `/test` and runs `ls /test`.

Image (`localFile`):

```yaml
spec:
  parallelism: 4
  script:
    localFile: /test/test.js
  runner:
    image: registry.example.com/perf/checkout-k6:1.4.0
```

### C.7 Parallelism and sizing

- `parallelism: N` creates N runners, each with an equal **execution segment** (`0:1/4`, `1/4:2/4`, `2/4:3/4`, `3/4:1` for N=4). **It splits the load; it does not multiply it.** `vus: 200` with `parallelism: 4` → 4 × 50 VUs. `constant-arrival-rate` 120 it/s stays 120 it/s in total. Env-driven VUs (`TEST_VUS=42`, 2 runners) → 42 in total.
- Raise `parallelism` when one runner cannot generate the load (CPU-bound runner, `dropped_iterations` at the start, NIC saturation), not to "add load".
- Thresholds are evaluated **per runner** (per execution segment); each runner exits 99 on its own. Gate on all runner exit codes (§E.2) and aggregate metrics across `instance_id` in the backend.
- Starting points: runner requests `500m`/`512Mi`, limits `1`/`1Gi` (each VU uses roughly 1–5 MB); browser runners about 4 CPU / 8G each. The initializer inherits runner resources unless `.spec.initializer` is set.
- Keep runner CPU ≤ 80 % and memory ≤ 90 %: `kubectl -n qa-load top pods -l k6_cr=<name>`.
- `separate: true` spreads runners across nodes ("a hint, not a capacity guarantee") — confirm with `kubectl get pods -l k6_cr=<name> -o wide`.
- "4 pods, same throughput": CPU throttled → raise `limits.cpu` or lower VUs per runner; only one runner active → check the initializer / start; all active and rate unchanged → expected with arrival-rate partitioning.
- Use a PodDisruptionBudget / less aggressive autoscaler for the runner node pool: an evicted runner skews or stalls the test.

### C.8 Runner image: pin it, extend it with xk6

The code default is `grafana/k6:latest` (`pkg/resources/jobs/runner.go`); the extensions doc claims `ghcr.io/grafana/k6-operator:latest-runner`. Do not depend on either. Pin one of:

| Image | k6 | Note |
|---|---|---|
| `grafana/k6:2.4.0` | 2.4.0 | Upstream k6 image |
| `ghcr.io/grafana/k6-operator:runner-v1.8.0` | 2.4.0 | Operator-published runner (table in `docs/versioning.md`) |
| `grafana/k6:2.4.0-with-browser` | — | Browser runners (k6 + Chromium, SwiftShader) |

Custom image with extensions (docs pattern, with every version pinned). `xk6-output-influxdb` v0.7.0 is built for k6 v1, so this image stays on k6 1.8.3; a k6 v2 image needs an extension that imports `go.k6.io/k6/v2`:

```dockerfile
# Build the k6 binary with the extension
FROM golang:1.26.12@sha256:32e4116251cf38ec753a68834050bf4c973d3fd6678ffc02a0d932d1bcd4b0f3 AS builder
RUN go install go.k6.io/xk6/cmd/xk6@v1.5.3
RUN xk6 build v1.8.3 \
    --with github.com/grafana/xk6-output-influxdb@v0.7.0 \
    --output /k6

# Use the k6 image as the base and override the k6 binary (keeps sh for the initializer)
FROM grafana/k6:1.8.3@sha256:2cd9cd09e4119340a122aaf06f30cf3009c19db23b87954909fba0d3eda58e08
COPY --from=builder /k6 /usr/bin/k6
```

```bash
docker build -t registry.example.com/perf/k6-extended:1.8.3-influx1 .
docker run --rm --entrypoint sh registry.example.com/perf/k6-extended:1.8.3-influx1 -c "ls -l && k6 version"
docker push registry.example.com/perf/k6-extended:1.8.3-influx1
```

```yaml
spec:
  runner:
    image: registry.example.com/perf/k6-extended:1.8.3-influx1
    env:
      - name: K6_OUT
        value: xk6-influxdb=http://influxdb.somewhere:8086/demo
```

The initializer uses the runner image by default, so the extension and a shell (`sh`) must be in it. Extensions must target `go.k6.io/k6/v2` when the runner is k6 ≥ 2.0.

### C.9 Environment and Secrets

```bash
kubectl -n qa-load create secret generic checkout-load-secrets \
  --from-literal=api-key="$(op read 'op://perf/checkout-load/api-key')"   # or any secret manager
```

```yaml
spec:
  runner:
    envFrom:
      - secretRef: { name: checkout-load-secrets }      # every key becomes an env var
    env:
      - name: BASE_URL
        value: https://checkout.staging.svc.cluster.local
    volumes:
      - name: k6-secrets
        secret: { secretName: checkout-k6-secret-file }
    volumeMounts:
      - { name: k6-secrets, mountPath: /secrets, readOnly: true }
  args: [--secret-source=file=/secrets/file.secret, --tag, testid=checkout]
```

`args` supports `$(VAR)` expansion from the pod env, so `-e BASE_URL=$(BASE_URL)` works; write `$$` for a literal `$`. Never place secret values in `args`/`arguments` (they appear in `kubectl get testrun -o yaml` and pod specs).

### C.10 NetworkPolicy: allow port 6565

Since v1.8.0 the controller (namespace `k6-operator-system`) calls the runners' REST API on TCP **6565** to start the test (before v1.8, or with `.spec.starter`, the starter pod in the test namespace does). A default-deny namespace makes TestRuns hang at `created`, with "Service not ready" logs (info for 5 minutes, then error).

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-k6-operator-to-runners
  namespace: qa-load
spec:
  podSelector:
    matchLabels: { app: k6 }
  policyTypes: [Ingress]
  ingress:
    - from:
        - namespaceSelector:
            matchLabels: { kubernetes.io/metadata.name: k6-operator-system }
        - podSelector: {}               # same-namespace starter/stopper pods
      ports:
        - { protocol: TCP, port: 6565 }
```

Runners also need **egress** to the target, DNS, the metrics backend (OTel collector / Prometheus) and, for cloud output, Grafana Cloud.

### C.11 Istio

- **Sidecar mode** needs **native sidecars**: Istio ≥ 1.19, Kubernetes ≥ 1.28 (native sidecars default from 1.29; on 1.28 enable the `SidecarContainers` feature gate), and Istio `ENABLE_NATIVE_SIDECARS`. Without them `istio-proxy` never exits, runner Jobs never complete and stay `NotReady` (istio/istio#11045).
- The operator adds no Istio labels: set them in `.spec.runner.metadata.labels` (TestRun) or on the Namespace (PLZ).
- **Ambient mode** works out of the box.
- `.spec.scuttle` is deprecated since v1.5.0 — do not use it for new work.

### C.12 PrivateLoadZone (Grafana Cloud k6 orchestrates, your cluster generates load)

Use a PLZ when Grafana Cloud k6 owns orchestration and results but traffic must come from inside your network. Use a TestRun with `--out cloud` when Kubernetes owns execution and Grafana Cloud only stores results.

```yaml
apiVersion: k6.io/v1alpha1
kind: PrivateLoadZone
metadata:
  name: plz-staging
  namespace: plz-ns
spec:
  token: <GCk6 token>                    # REQUIRED (prefer templating it from a Secret in GitOps)
  resources:                             # REQUIRED: limits.cpu AND limits.memory (CEL-validated)
    limits: { cpu: 200m, memory: 512Mi }
  image: grafana/k6:2.4.0                # optional; default grafana/k6:latest set by GCk6
  serviceAccountName: plz-sa             # optional; must exist
  nodeSelector: { workload: load-generators }
  config:
    secrets:
      - secretRef: { name: plz-runner-env }   # repacked into the TestRun envFrom
```

The repo sample uses a flat `resources: {cpu, memory}`, which the CRD validation rejects — use `resources.limits`. Lifecycle: the operator registers the PLZ with GCk6 and polls every 10 s; `k6 cloud run` uploads an archive; the operator creates a TestRun whose runners download it in an init container and stream metrics to GCk6; deleting the PLZ deregisters it. PLZ TestRuns always clean up and still use a starter pod; runners get `--no-setup --no-teardown --linger`. v1.7.0+ issues a short-lived per-test `K6_CLOUD_TOKEN`.

TestRun with cloud output (no PLZ):

```bash
kubectl -n k6-operator-system create secret generic my-cloud-token \
  --from-literal=token=<TOKEN> && \
kubectl -n k6-operator-system label secret my-cloud-token "k6cloud=token"
```

```yaml
spec:
  parallelism: 10                        # cloud output supports at most 20
  script:
    configMap: { name: checkout-test, file: test.js }
  arguments: --out cloud
```

`projectID` and `name` come from `options.cloud` in the script. Cloud runs cannot disable the initializer.

### C.13 Cleanup, upgrade, uninstall

```bash
kubectl -n qa-load delete testrun checkout-average          # deletes its Jobs, Pods, Services
helm repo update && helm upgrade k6-operator grafana/k6-operator -n k6-operator-system --version 4.8.0 -f values.yaml
# bundle upgrade: re-applying does NOT delete removed objects
# download the new version by commit SHA to new-bundle.yaml, check its sha256 and review the diff first
kubectl delete -f k6-operator-bundle.yaml                 # the file that was applied
kubectl apply -f new-bundle.yaml && mv new-bundle.yaml k6-operator-bundle.yaml
# uninstall
helm uninstall k6-operator -n k6-operator-system
kubectl delete -f k6-operator-bundle.yaml                 # bundle install: the same pinned file, never a URL
```

Read release notes before upgrading. After upgrading to ≥ 1.6.0 make sure the CRDs were updated, or `.spec.args` is pruned/rejected (Helm upgrades the templated CRDs; bundle / kustomize users must re-apply them). Historical breaks: v0.0.19 removed `kind: K6`; v0.0.21 renamed Helm `prometheus.enabled` → `metrics.serviceMonitor.enabled`; v0.0.22 removed `authProxy` and changed RBAC; v1.6.0 trims Helm resource names to 63 characters.

### C.14 Troubleshooting

```bash
kubectl -n qa-load describe testrun checkout-average        # spec, Stage, conditions, events
kubectl -n qa-load get jobs,pods -l k6_cr=checkout-average -o wide
kubectl -n qa-load logs job/checkout-average-initializer
kubectl -n qa-load get pods -w                              # watch live when cleanup is on
kubectl -n k6-operator-system logs deploy/k6-operator-controller-manager -c manager --tail=200
python3 engineering/load-tests/tools/k6_guard.py status --name checkout-average --namespace qa-load
```

Expect **N+1 Jobs** in v1.8.0 (initializer + N runners); the docs' "n + 2" predates the built-in starter. Add `--verbose` to `args` for more k6 output.

| Symptom / message | Cause | Fix |
|---|---|---|
| Stage `error` right after apply | Spec validation failed (`parallelism` ≤ 0, invalid arguments) | Read operator logs and events; fix the spec |
| `invalid argument "product_id=\"Test" for "--tag" flag: parse error ... bare " in non-quoted-field` | Quotes inside `arguments` (issue #211) | Use `.spec.args` (v1.6.0+) |
| Operator log `unable to marshal` | Initializer log is not pure JSON (a log decorator injects text), unreachable multi-file import, env / extension problems | Disable log decoration for k6 pods; ship a `k6 archive`; run `k6 inspect --execution-requirements script.js` locally |
| ``The moduleSpecifier "/test/utils.js" couldn't be found on local disk.`` | PVC content / path | busybox pod mounting the PVC at `/test`; `ls /test` |
| Operator log `Waiting for initializing pod to finish` | Initializer never started / finished | `kubectl describe job <name>-initializer`; fix; delete and re-apply |
| `error looking up service account ...: serviceaccount "..." not found` | `runner.serviceAccountName` missing; the operator waits forever (issue #260) | Create the SA; delete and re-apply |
| `FailedScheduling ... didn't match Pod's node affinity/selector` | Bad `nodeSelector` / affinity | Fix; re-apply |
| Pods Pending, insufficient resources | Requests too big, constraints too strict, autoscaler max | Add nodes or shrink requests; the operator continues once pods schedule |
| One runner OOMKilled, test stuck (issue #251) | Memory limit too low | `kubectl delete testrun <name>`; raise `runner.resources` (PLZ: `spec.resources`) |
| Stuck at `created`, "Service not ready" | NetworkPolicy blocks :6565 from the controller | §C.10 |
| Jobs stuck `NotReady` with Istio | Non-native `istio-proxy` never exits | Native sidecars (§C.11) |
| Initializer fails with a custom image | Broken extension build or no `sh` | `docker run --entrypoint sh <img> -c "ls -l && k6 version"` |
| `making browser data directory "/tmp/k6browser-data-...": read-only file system` | Read-only root FS | `emptyDir` volume + `TMPDIR=/var/tmp` |
| `Missing X server or $DISPLAY` | Non-headless browser | Keep `K6_BROWSER_HEADLESS=true` |
| Chromium crashes | Restrictive securityContext / `capabilities.drop: all`, wrong arch | Relax for browser runners; check image arch |
| `socket: too many open files` | File-descriptor limit on the generator | Raise `ulimit -n` (VMs); more runners |
| `context deadline exceeded` | 60 s request timeout hit | SUT overloaded or `timeout` too low — a finding, not a k6 bug |
| `read: connection reset by peer` / `dial tcp ...: i/o timeout` | SUT / load balancer overloaded; TCP connect failed | Correlate with server-side metrics |
| Old snippet with `kind: K6` | Removed in v0.0.19 | `kind: TestRun`, same spec |

---

## Phase D — Observability & results analysis

Owner: **`k6-results-analyst`**. Output: a verdict (pass / fail per SLO), the evidence (summary, dashboards, queries), a comparison with the baseline, and the most likely bottleneck.

### D.1 Choosing outputs

| Output | Flag | Status | Use |
|---|---|---|---|
| OpenTelemetry | `-o opentelemetry` | **Recommended going forward** | Any OTLP backend (Collector → Prometheus / Mimir / vendor) |
| Prometheus remote write | `-o experimental-prometheus-rw` | Deprecated in v2.4, works until v3 | Existing Prometheus + dashboards 19665 / 18030 |
| InfluxDB | `-o influxdb=...` | Deprecated in v2.4, removal planned v3 | Legacy only |
| JSON / CSV | `--out json=results.json` | Stable | Raw points for offline analysis |
| Web dashboard | `K6_WEB_DASHBOARD=true` / `--out web-dashboard` | Built in | Live view + HTML report |
| End-of-test summary | `handleSummary` | Stable | The CI artefact (`summary.json`) |
| Grafana Cloud k6 | `k6 cloud run` / `--out cloud` (operator) | — | Managed results |

Several `--out` flags can be combined.

### D.2 OpenTelemetry (recommended)

```bash
K6_OTEL_EXPORTER_PROTOCOL=http/protobuf \
K6_OTEL_HTTP_EXPORTER_ENDPOINT=localhost:4318 \
K6_OTEL_SERVICE_NAME=k6-checkout \
k6 run -o opentelemetry script.js
```

| Variable | Default |
|---|---|
| `K6_OTEL_EXPORTER_PROTOCOL` | `grpc` (or `http/protobuf`) |
| `K6_OTEL_GRPC_EXPORTER_ENDPOINT` | `localhost:4317` |
| `K6_OTEL_HTTP_EXPORTER_ENDPOINT` | `localhost:4318` (no scheme) |
| `K6_OTEL_HTTP_EXPORTER_URL_PATH` | `/v1/metrics` |
| `K6_OTEL_SERVICE_NAME` | `k6` |
| `K6_OTEL_METRIC_PREFIX` | — |
| `K6_OTEL_FLUSH_INTERVAL` / `K6_OTEL_EXPORT_INTERVAL` | `1s` / `10s` |
| `K6_OTEL_*_INSECURE`, `K6_OTEL_HEADERS` | TLS / auth settings |

Mapping: Trend → Float64Histogram; Rate → Int64Counter with a `condition` attribute (zero / nonzero). On the operator, set these in `runner.env` and add `-o opentelemetry` to `args`.

### D.3 Prometheus remote write (still works until v3)

```bash
K6_PROMETHEUS_RW_SERVER_URL=http://localhost:9090/api/v1/write \
K6_PROMETHEUS_RW_TREND_STATS="p(95),p(99),min,max" \
k6 run -o experimental-prometheus-rw script.js
```

| Variable | Default / note |
|---|---|
| `K6_PROMETHEUS_RW_SERVER_URL` | `http://localhost:9090/api/v1/write` |
| `K6_PROMETHEUS_RW_TREND_STATS` | `p(99)` — set `p(95),p(99),avg,max` (or more) for dashboard 19665 |
| `K6_PROMETHEUS_RW_TREND_AS_NATIVE_HISTOGRAM` | `true` → native histograms; Prometheus needs `--enable-feature=native-histograms` (2.40+) |
| `K6_PROMETHEUS_RW_PUSH_INTERVAL` | `5s` |
| `K6_PROMETHEUS_RW_USERNAME` / `_PASSWORD`, `K6_PROMETHEUS_RW_HEADERS_<name>` | Auth |
| `K6_PROMETHEUS_RW_STALE_MARKERS`, `K6_PROMETHEUS_RW_INSECURE_SKIP_TLS_VERIFY` | |
| `K6_PROMETHEUS_RW_LABELS` | v2.3+ extra labels |

Prometheus must run with `--web.enable-remote-write-receiver`, or writes are rejected. Series names: prefix `k6_`; counters get `_total` (`k6_http_reqs_total`), rates `_rate` (`k6_http_req_failed_rate`), trend stats a suffix (`k6_http_req_duration_p95`).

Operator form:

```yaml
spec:
  args: [--tag, testid=checkout, -o, experimental-prometheus-rw]
  runner:
    env:
      - name: K6_PROMETHEUS_RW_SERVER_URL
        value: http://prometheus.monitoring.svc.cluster.local:9090/api/v1/write
      - name: K6_PROMETHEUS_RW_TREND_STATS
        value: "p(95),p(99),avg,max"
```

Each runner adds `instance_id=<i>` and `testrun_name=<name>` to every series. Aggregate across runners, e.g. `sum by (testrun_name) (rate(k6_http_reqs_total{testrun_name="checkout-average"}[1m]))`. Averaging per-runner p95 series is only an approximation; for percentiles across runners export native histograms (dashboard 18030) or read the per-runner end-of-test summaries.

### D.4 Grafana dashboards

| ID | Name | Use when |
|---|---|---|
| **19665** | k6 Prometheus | Trend stats exported as regular series (`K6_PROMETHEUS_RW_TREND_STATS`) |
| **18030** | k6 Prometheus (Native Histograms) | `K6_PROMETHEUS_RW_TREND_AS_NATIVE_HISTOGRAM=true` |

Dashboard JSON is in `grafana/xk6-output-prometheus-remote` (`grafana/dashboards/`). Filter by `testid` (your `--tag`) or `testrun_name`. Operator self-metrics: Helm `metrics.serviceMonitor.enabled: true`. For the Prometheus / Grafana stack itself hand off to `operations/observability-stack`.

### D.5 Web dashboard and raw JSON

```bash
K6_WEB_DASHBOARD=true k6 run script.js                                       # http://localhost:5665
K6_WEB_DASHBOARD=true K6_WEB_DASHBOARD_EXPORT=html-report.html \
  K6_WEB_DASHBOARD_PORT=-1 k6 run script.js                                  # CI: no server, still export
k6 run --out json=results.json script.js                                     # NDJSON (.gz compresses)
jq '. | select(.type=="Point" and .metric=="http_req_duration")' results.json
```

Other dashboard vars: `K6_WEB_DASHBOARD_HOST` (`localhost`), `K6_WEB_DASHBOARD_PERIOD` (`10s`), `K6_WEB_DASHBOARD_OPEN`.

### D.6 `handleSummary` → `summary.json`

`handleSummary` replaces the default stdout summary; return a map of `stdout` / `stderr` / file path → string.

```javascript
import { textSummary, jUnit } from 'https://jslib.k6.io/k6-summary/0.0.2/index.js';

export function handleSummary(data) {
  return {
    stdout: textSummary(data, { indent: ' ', enableColors: true }),
    'junit.xml': jUnit(data),
    'summary.json': JSON.stringify(data),        // input for k6_guard.py summary / compare
  };
}
```

Shape: `data.metrics.<name>.values` (e.g. `values['p(95)']`, `values.rate`, `values.count`) and `data.metrics.<name>.thresholds['<expr>'].ok`. Get the percentiles you need into the summary with `--summary-trend-stats "avg,min,med,max,p(90),p(95),p(99)"`. Summary modes: `--summary-mode=compact` (default), `full`, `disabled`. `--summary-export` still exists but is discouraged — use `handleSummary`. On the operator each runner writes its own summary to its own filesystem; capture it via stdout in the logs (`kubectl logs`) or ship metrics to a backend.

```bash
python3 engineering/load-tests/tools/k6_guard.py summary summary.json            # exit 0 pass, 1 thresholds failed
python3 engineering/load-tests/tools/k6_guard.py compare baseline.json summary.json --tolerance 10   # exit 1 on regression
```

### D.7 Reading the results

Read in this order; stop at the first red flag:

1. **Did the test do what was planned?** `iterations`, `http_reqs` rate vs the plan; `dropped_iterations` (should be ~0); `vus_max` vs `maxVUs` (pinned at max ⇒ the rate could not be sustained).
2. **Errors.** `http_req_failed` rate, then the breakdown by `status` / `error_code` / `name`. A 5 % error rate with fast responses is usually a failure, not a performance result (fast 5xx/429s make latency look great).
3. **Checks.** `checks` rate; which check names failed.
4. **Latency.** p95 and p99 of `http_req_duration` per `name` tag, not just the global value. Averages hide tails; max is mostly noise.
5. **Latency composition.** High `http_req_waiting` (TTFB) ⇒ server time. High `http_req_blocked` / `http_req_connecting` / `http_req_tls_handshaking` ⇒ connection set-up (pool exhaustion, TLS, DNS, load balancer). High `http_req_receiving` ⇒ payload size / bandwidth.
6. **Trend over time.** Latency rising while the rate is flat ⇒ saturation or a leak (soak); errors starting at a specific stage ⇒ the capacity edge (use `tagWithCurrentStageIndex`).
7. **Thresholds.** Which ones failed, and by how much.

### D.8 Baseline comparison

- Keep a `summary.json` from an approved run of the same script, profile, environment size and data as the **baseline** (commit it or store it as a CI artefact).
- Compare with `k6_guard.py compare` (trend p95 / p99 / avg and rate regressions beyond `--tolerance` percent). Re-run before calling a single regression real: load tests are noisy.
- Only compare like with like: same executor and rate, same runner image / k6 version, same parallelism, same target size.

### D.9 Bottleneck triage: client side or server side?

| Signal | Points to | Check |
|---|---|---|
| Runner CPU ≥ 80 % or throttled, `dropped_iterations` from the start, latency grows on all endpoints equally | **Load generator** saturated | `kubectl top pods -l k6_cr=<name>`; add runners / CPU, `discardResponseBodies: true`, fewer groups, `name` tags |
| `vus_max` at `maxVUs`, `dropped_iterations` growing late, TTFB rising | **System under test** saturated | Server CPU, DB, thread / connection pools, queue depth |
| `http_req_connecting` / `blocked` high, `connection reset by peer`, `i/o timeout` | Network path, LB, conntrack, ephemeral ports | LB metrics; generator OS limits; service mesh |
| Many 429 | Rate limiter is the bottleneck by design | Agree a test exemption or test the limiter |
| Errors only on one `name` | One endpoint / dependency | Server-side traces for that route |
| Steady latency rise over hours at constant load | Leak / growth (soak) | Memory, GC, connection counts, disk over time |

Pull server-side evidence for the same time window (Prometheus, traces, logs) with **mcp-grafana** (`query_prometheus`, `query_loki_logs`, dashboards). Report findings as "at X req/s, p95 of `<name>` rose from A to B ms while DB CPU hit 95 %", not "the test failed".

### D.10 Large-test hygiene

On VM / bare-metal generators: `sysctl -w net.ipv4.ip_local_port_range="1024 65535"`, `sysctl -w net.ipv4.tcp_tw_reuse=1`, `sysctl -w net.ipv4.tcp_timestamps=1`, `ulimit -n 250000` (not persistent), disable swap. In scripts: `discardResponseBodies: true`, `SharedArray`, URL grouping, few `group`s; `--summary-mode=disabled` and `--no-thresholds` only on pure load-generation runs that are not gated.

---

## Phase E — CI/CD & scheduling

Owner: **`k6-pipeline-integrator`**. Output: a pipeline whose job fails when the SLOs fail, that collects evidence even on failure, and that never starts load without the approval the team has agreed for that environment (protected environment, manual job, or an agreed schedule).

### E.1 Exit codes

| Code | Meaning |
|---|---|
| 0 | Success (also: no thresholds defined) |
| **99** | **Thresholds failed** (`ThresholdsHaveFailed`) |
| 97 | Cloud test run failed (non-threshold abort, v2) |
| 98 | Could not get cloud test progress |
| 100 / 101 / 102 | `setup()` timeout / `teardown()` timeout / generic timeout |
| 103 | Stopped from the REST API |
| 108 | `exec.test.abort()` |
| 110 | `exec.test.fail()` (test keeps running, marked failed) |

Let the k6 exit code fail the step; a wrapper that ends with `echo` hides it.

### E.2 The operator-in-CI pattern (default)

This is the default CI path: the gate test runs as a `TestRun` in the cluster, the same way it runs everywhere else.

apply → wait on **stage** → gate on **runner exit codes** → collect logs → delete. Never `kubectl wait --for=condition=TestRunFinished` (that condition does not exist; the wait hangs to its timeout). Never use `cleanup: post` in CI (pods vanish before you can read exit codes and logs).

```bash
#!/usr/bin/env bash
set -euo pipefail
NS=qa-load; NAME=checkout-average; TIMEOUT_POLLS=360   # 360 x 5s = 30 min

kubectl -n "$NS" create configmap checkout-test --from-file=archive.tar \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "$NS" delete testrun "$NAME" --ignore-not-found --wait=true
kubectl -n "$NS" apply -f testrun.yaml                       # no cleanup: post

# wait for finished OR error (kubectl wait cannot express OR)
for i in $(seq 1 "$TIMEOUT_POLLS"); do
  s=$(kubectl -n "$NS" get testrun "$NAME" -o jsonpath='{.status.stage}')
  case "$s" in finished|error) break;; esac
  sleep 5
done
echo "stage=$s"

# evidence first, always
kubectl -n "$NS" get testrun,jobs,pods -l k6_cr="$NAME" -o wide || true
kubectl -n "$NS" logs -l k6_cr="$NAME" --all-containers=true --prefix=true --tail=-1 > k6-runners.log || true

[ "$s" = finished ] || { echo "TestRun did not finish (stage=$s)"; exit 1; }

# gate: every runner pod must have exited 0 (99 = thresholds failed)
codes=$(kubectl -n "$NS" get pods -l k6_cr="$NAME" -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.containerStatuses[0].state.terminated.exitCode}{"\n"}{end}')
echo "$codes"
echo "$codes" | awk 'NF==2 && $2!=0 {bad=1} END {exit bad}' || { echo "runner(s) failed"; exit 1; }

kubectl -n "$NS" delete testrun "$NAME"
```

Notes: runner pods are selected by `k6_cr=<name>`; if any other pod in your output carries that label, restrict the gate to the runner pods `<name>-<i>-*`. Single-condition waits also work when you only need one outcome: `kubectl -n "$NS" wait --for=jsonpath='{.status.stage}'=finished testrun/"$NAME" --timeout=30m` (kubectl ≥ 1.23; hangs on `error`) or `kubectl -n "$NS" wait --for=condition=TestRunRunning=False testrun/"$NAME" --timeout=30m`. The guard does the same in one call:

```bash
python3 engineering/load-tests/tools/k6_guard.py status --name "$NAME" --namespace "$NS"
# exit 0 pass, 1 fail (a runner exited non-zero), 3 still running, 4 stage error
```

GitHub Actions job using it:

```yaml
  operator-load:
    runs-on: [self-hosted, k8s-staging]
    environment: staging-load          # approval gate
    steps:
      - uses: actions/checkout@v4
      - run: bash engineering/load-tests/tools/k6-operator-doctor.sh -n qa-load
      - run: bash ci/run-testrun.sh                     # the script above
      - if: always()
        uses: actions/upload-artifact@v4
        with:
          name: k6-runner-logs
          path: k6-runners.log
```

The CI identity needs RBAC on `k6.io/testruns` (create, delete, get, list, patch, update, watch), `configmaps` (create / patch), and `pods`, `pods/log`, `jobs` (get, list).

### E.3 k6 on the CI runner (script checks only)

Use this only for script-level checks that generate no real load: `k6 inspect`, `only-verify-scripts`, or a 1-VU smoke against an ephemeral preview environment. Load and SLO gates go through §E.2.

`grafana/setup-k6-action@v1` installs k6 (`k6-version`, default latest; `browser: true` adds Chrome). `grafana/run-k6-action@v1` runs scripts (it does not install k6). Inputs: `path` (required; globs, one per line), `cloud-run-locally` (`true`), `parallel` (`false`), `fail-fast` (`false`), `flags`, `inspect-flags`, `cloud-comment-on-pr` (`true`), `only-verify-scripts` (`false`), `debug`, `disable-analytics`. Output: `testRunIds`.

```yaml
name: performance-test
on:
  workflow_dispatch:
  pull_request:
    branches: [main]
jobs:
  smoke:
    runs-on: ubuntu-latest
    environment: staging-load          # protected environment = human approval for load
    steps:
      - uses: actions/checkout@v4
      - uses: grafana/setup-k6-action@v1
        with:
          k6-version: '2.4.0'
      - uses: grafana/run-k6-action@v1
        with:
          path: |
            ./tests/smoke-*.js
          flags: --env BASE_URL=https://staging.example.com
          parallel: true
          fail-fast: false
      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: k6-summary
          path: summary.json
```

For Grafana Cloud add `K6_CLOUD_TOKEN`, `K6_CLOUD_PROJECT_ID` and `K6_CLOUD_STACK_ID` (required by k6 v2 for any cloud command) as secrets in `env:`. Do not copy the README's `--compatibility-mode experimental_enhanced` (removed). For workflow mechanics hand off to `platform-engineering/github-actions`.

### E.4 GitLab CI

The load job runs the §E.2 operator script from a `kubectl` image; the k6 image is used only to check the script.

```yaml
k6-script-check:
  stage: test
  image:
    name: grafana/k6:2.4.0
    entrypoint: ['']                   # the image's entrypoint is k6
  script:
    - k6 inspect tests/performance/test.js
    - k6 archive tests/performance/test.js -O archive.tar
  artifacts:
    paths: [archive.tar]

k6-operator-load:
  stage: performance
  image:
    name: bitnami/kubectl:1.31        # pin; any image with kubectl + bash
    entrypoint: ['']
  needs: [k6-script-check]
  script:
    - bash ci/k6-operator-run.sh       # the §E.2 script: apply → wait stage → gate exit codes → logs → delete
  artifacts:
    when: always
    paths: [k6-runners.log]
  rules:
    - if: $CI_PIPELINE_SOURCE == "web"
      when: manual                     # human approval to start load
```

Give the job a kube context through the GitLab agent for Kubernetes or a `KUBECONFIG` file variable scoped to the RBAC in §E.2. Any other CI (Jenkins included) follows the same shape: `k6 inspect` / `k6 archive` in a `grafana/k6:2.4.0` container, then the §E.2 script with `kubectl`.

### E.5 Scheduled TestRuns (CronJob `batch/v1`)

The operator does not schedule tests; a CronJob deletes and re-creates the TestRun. The docs' example uses `batch/v1beta1` (removed in Kubernetes 1.25) and `serviceAccount: k6`, which does not match its own RBAC — use `batch/v1` and `serviceAccountName`.

```bash
kubectl -n qa-load create configmap nightly-checkout-config --from-file=nightly-checkout.yaml   # the TestRun manifest
```

```yaml
apiVersion: v1
kind: ServiceAccount
metadata: { name: k6-qa-load, namespace: qa-load }
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata: { name: k6-qa-load, namespace: qa-load }
rules:
  - apiGroups: [k6.io]
    resources: [testruns]
    verbs: [create, delete, get, list, patch, update, watch]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: { name: k6-qa-load, namespace: qa-load }
roleRef: { kind: Role, name: k6-qa-load, apiGroup: rbac.authorization.k8s.io }
subjects: [{ kind: ServiceAccount, name: k6-qa-load, namespace: qa-load }]
---
apiVersion: batch/v1
kind: CronJob
metadata: { name: nightly-checkout-cron, namespace: qa-load }
spec:
  schedule: '30 2 * * *'
  concurrencyPolicy: Forbid
  jobTemplate:
    spec:
      template:
        spec:
          serviceAccountName: k6-qa-load
          containers:
            - name: kubectl
              image: bitnami/kubectl            # pin a tag matching your cluster version
              volumeMounts: [{ name: k6-yaml, mountPath: /tmp/ }]
              command: [/bin/bash]
              args: [-c, 'kubectl delete -f /tmp/nightly-checkout.yaml; kubectl apply -f /tmp/nightly-checkout.yaml']
          restartPolicy: OnFailure
          volumes: [{ name: k6-yaml, configMap: { name: nightly-checkout-config } }]
```

The schedule itself is the standing approval: record who approved target, rate, duration and time window. A CronJob only starts the test; results still need a gate — alert on the runner exit codes or on SLO metrics in the backend. Alternative: a GitHub Actions `schedule` (`cron: '30 2 * * *'`) plus `workflow_dispatch` that runs the §E.2 script.

---

## Phase F — Running against production

Production runs are rare, signed off and wrapped in a script that refuses more than it allows. Everything in Phases A–E still applies; this phase adds the guard rails that make a production window safe for real customers. Treat the list as the minimum, not a menu.

### F.1 Refuse by default: target flag plus a signed window file

- Production needs an **explicit flag** on the wrapper (`--target production`). An environment variable alone is not enough — it leaks from one shell into the next run.
- The wrapper also requires a **window file** signed by the system owner, kept out of git:

```bash
# window-production.env  (chmod 600; one per window)
APPROVED_BY="<owner>"
WINDOW_START="2026-12-15T02:00:00-03:00"   # ISO 8601 WITH timezone
WINDOW_END="2026-12-15T04:00:00-03:00"
MAX_FACTOR="1"                             # (0, 2]; multiplier of the target rate
SCENARIOS="login,read_dashboard"           # allowlist for THIS window
```

- Refuse when: now is outside the window; `now + planned duration + 5 min` passes `WINDOW_END`; the requested factor exceeds `MAX_FACTOR`; a scenario is not in `SCENARIOS` or not in the wrapper's own production allowlist (read-only flows; anything that moves money or sends messages stays out, with the business kill switch on).
- Refuse heavy profiles in production — **ramp-to-peak, stress, breakpoint** — and allow soak only when the step test of the same window was green. A first soak in production is short (2 h, not 4 h).
- Without `--apply` the wrapper only **renders** the TestRun and the commands for review. Raising the factor means a new signed window, never an edited one mid-run.
- Write numbers with a dot. A factor written as `0,5` reaches k6 as a string and becomes `NaN` in the stage targets.

### F.2 Step the load and put brakes on it

Steps, each with a 1-minute ramp: **0.25× for 10 min → 0.5× for 10 min → 1× for 20 min** of the agreed target. A brake that trips at 0.25× is a cheap finding; the same fault at 1× is an incident.

```javascript
const brake = (threshold) => ({ threshold, abortOnFail: true, delayAbortEval: '60s' });

export const options = {
  thresholds: {
    // brakes: abort the run while it is happening
    server_errors: [brake('rate<0.02')],                       // 5xx + timeouts only
    http_req_duration: [brake(`p(95)<${2 * SLO_P95_MS}`), `p(95)<${SLO_P95_MS}`],
    server_errors_count: [brake(`count<${Math.max(100, Math.ceil(PLANNED_REQUESTS * 0.01))}`)],
    token_missing: [brake('count<50')],
    dropped_iterations: ['count<10'],
    checks: ['rate>0.99'],
    // SLO thresholds without abortOnFail fail the run only at the end
  },
};
```

- **Count only server-side failures in the brakes.** Expected "no work" answers (nothing to approve, empty queue → 404/409 by design) go to a separate counter with no threshold, except in the smoke profile where `count==0` proves the data is right.
- A rate brake is **cumulative**: after an hour of soak, a total outage takes minutes to push the overall rate past 2 %. Add an **absolute cap** on the count of server errors that scales with the planned duration (`max(100, 1 % of planned requests)`).
- Brakes are not the only stop. A human stops the run on a P1/P2 alert, a customer complaint, application CPU above ~85 % or database connections above ~80 % of the maximum. The stop command is `kubectl -n <ns> delete testrun <name>` and takes seconds; print it before the run starts.

### F.3 Authentication that survives parallel runners

- Use a **dedicated OAuth client** for the test with **non-rotating refresh tokens**. A typical web client uses rotating refresh tokens with reuse leeway 0: when several VUs or runners refresh the same token, the second refresh is treated as reuse and the identity provider **revokes the whole token family** — the run turns into a 401 storm that looks like an application outage. The wrapper should refuse the web client's ID.
- Prove the client before the window: refresh twice with the same refresh token; both must return 200.
- Use synthetic users only. Keep the tokens file `chmod 600`, outside git. After the window, delete the client (revokes every refresh token it issued), delete the tokens file and check the identity provider's log.

### F.4 Credentials, exit codes and cleanup

- Check that the cloud/cluster credentials last until **end of run + ~20 min** (collection and cleanup). Long polls outlive short sessions; when credentials expire mid-run the wrapper loses the ability to delete the TestRun. If the wrapper hits its own deadline, it deletes the TestRun first and collects later — save the runner logs by hand when you see that path.
- Keep the outcomes apart. A useful contract: `0` ok · `99` threshold failed (including a brake) · `1` error (a runner exited with another code, fewer runners finished than `parallelism` — spot interruption — or stage `error`) · `3` cleanup incomplete, which **wins over 0 and 99** so nobody walks away from a TestRun still generating load. Gate on each runner pod's exit code (§E.1), never on stage `finished`.
- Delete Secret, ConfigMap and TestRun item by item after collecting logs and `summary.json`; do not use `cleanup: post`.

### F.5 Where the load comes from and who hears about it

- **Runners must not land on production nodes.** Run them in the test namespace on the general pool, never with tolerations for the production taint. Annotate runner pods with `karpenter.sh/do-not-disrupt: "true"` so consolidation does not kill a runner mid-step (spot interruption still can — that is what the "fewer runners than parallelism" exit code catches).
- **Egress through a shared NAT.** If the cluster leaves through one NAT IP that production also uses, a rate-based rule on the public edge / WAF throttles the whole cluster, not just the test. Read the rate-based rules (limit, window, scope) before choosing the factor, and decide whether the test should hit the edge at all.
- **Announce** the window in the production-deploy channel ~24 h ahead: when, target, scenarios, what users may notice, the `testid` tag, stop criteria and the stop command. Post the result in the same thread.

### F.6 Operator-version constraints

- **k6-operator < 1.6 has no `.spec.args`**: keep the legacy `arguments` string, and do not upgrade the operator just before a window. `arguments` goes through a shell, so `p(90)` in `--summary-trend-stats` breaks the runner — set trend stats in `options` instead.
- Do not set `cleanup: post` (it removes runner pods and their exit codes before collection).

---

## MCP surface

| Server | Use it for | Gate |
|---|---|---|
| **grafana/mcp-k6** (official) | Validate scripts, run tiny local runs, browse k6 docs | `run_script` starts real load → approval required |
| `k6 x agent` | Bootstrap k6 skills + MCP config into a repo | Writes files → ask first |
| **Context7** `/grafana/k6-docs` | Version-accurate doc lookups while authoring | Read-only |
| **mcp-grafana** | Read results from Prometheus / Loki / dashboards | Use `--disable-write` for analysis |
| **k6-guard** (this skill) | Lint, summarise, compare, render TestRuns, read TestRun status, doctor | Read-only by design |

### grafana/mcp-k6

Experimental Go server; stdio by default; HTTP mode has **no built-in auth** (bind to localhost only). The repo shows conflicting licence metadata (AGPL-3.0 sidebar vs MIT README).

```bash
docker pull grafana/mcp-k6:0.7.2@sha256:52c121a3903843a087c85ce170141be6e73d7986675fc03c66d6592adb788831  # recommended; bundles k6
# Homebrew (tap grafana/grafana) always installs the latest version, so it cannot be pinned: use the image.
k6 x mcp                                                  # bundled subcommand (k6 v2)
k6 x mcp --transport=http --addr=127.0.0.1:8080
# register with Claude Code
claude mcp add --scope=user --transport=stdio k6 -- docker run --rm -i grafana/mcp-k6:0.7.2@sha256:52c121a3903843a087c85ce170141be6e73d7986675fc03c66d6592adb788831
```

```json
{"mcpServers":{"k6":{"command":"docker","args":["run","--rm","-i","grafana/mcp-k6:0.7.2@sha256:52c121a3903843a087c85ce170141be6e73d7986675fc03c66d6592adb788831"]}}}
```

| Tool | Parameters | Notes |
|---|---|---|
| `validate_script` | `script` | 1 VU, 1 iteration — **this still sends one real iteration to the script's target**; point it at a local mock or get approval |
| `run_script` | `script`, `vus`, `duration` (max 5m), `iterations` | **Starts real load. Gated by Core Principle 1.** |
| `list_sections` | `version`, `category`, `depth` (1–5), `root_slug` | Browse docs |
| `get_documentation` | `slug`, `version` | Fetch a docs page |

Also exposes a best-practices resource and the prompt `generate_script`.

### `k6 x agent`

```bash
k6 x agent init claude-code          # also: init --all, init --dry-run <target>, --force
k6 x agent status
k6 x agent skills list
```

For `claude-code` it writes `.claude/skills/<name>/`, `.mcp.json` and `.claude/settings.local.json` (only the `k6` entry), never touches `AGENTS.md` / `README.md`, and is idempotent. Bundled skills: `k6-test-planner`, `k6-load-test`, `k6-smoke-test`, `k6-browser-test`, `k6-playwright-converter`. Targets: `claude-code`, `opencode`, `codex-cli`, `vscode-copilot`, `cursor`, `cline`. Run `--dry-run` first and ask before writing.

### Context7

```bash
claude mcp add --scope user context7 -- npx -y @upstash/context7-mcp@4.9.20 --api-key YOUR_API_KEY
```

Library ID **`/grafana/k6-docs`** (indexes the v2.4.x docs): `query-docs(libraryId="/grafana/k6-docs", query="ramping-arrival-rate preAllocatedVUs")`. Use it before asserting any option the skill does not list.

### mcp-grafana

```bash
uvx mcp-grafana@2.10.0                                     # env: GRAFANA_URL, GRAFANA_SERVICE_ACCOUNT_TOKEN
# keep the token out of process arguments: read it, export it, and pass only its name to docker
read -rs GRAFANA_SERVICE_ACCOUNT_TOKEN && export GRAFANA_SERVICE_ACCOUNT_TOKEN
docker run --rm -i -e GRAFANA_URL=http://localhost:3000 -e GRAFANA_SERVICE_ACCOUNT_TOKEN \
  grafana/mcp-grafana:2.10.0@sha256:9386f8f1779b6bdbe25e50b54754348bbea39f1e37894f4e1601c18e2cef983d -t stdio  # image defaults to SSE; -t stdio for stdio clients
```

No k6-specific tools: analyse via `query_prometheus`, `query_prometheus_histogram`, `list_prometheus_metric_names` (look for `k6_*`), `search_dashboards`, `get_dashboard_panel_queries`, `query_loki_logs`. Start it with `--disable-write` for analysis sessions. Grafana 9.0+.

### k6-guard (this skill's server)

```bash
claude mcp add --scope user k6-guard -- python3 /abs/path/engineering/load-tests/tools/k6_mcp_server.py
# optional: confine file reads to one directory tree
claude mcp add --scope user k6-guard -e K6_GUARD_ROOT=/abs/dir -- python3 /abs/path/engineering/load-tests/tools/k6_mcp_server.py
```

| Tool | Wraps | Effect |
|---|---|---|
| `k6_lint_script` | `k6_guard.py lint` | Reads a script |
| `k6_summarize` | `k6_guard.py summary` | Reads `summary.json` |
| `k6_compare_summaries` | `k6_guard.py compare` | Reads two summaries |
| `k6_render_testrun` | `k6_guard.py render-testrun` | Returns YAML; never applies |
| `k6_testrun_status` | `k6_guard.py status` | `kubectl get` only |
| `k6_operator_doctor` | `k6-operator-doctor.sh` | `kubectl get` only |

None of these start load or mutate the cluster.

---

## Tools

All tools live in `engineering/load-tests/tools/`, are read-only, and need nothing beyond `bash`, `kubectl` and `python3` (stdlib only).

### `tools/k6-operator-doctor.sh [-n NS] [--context CTX]`

Read-only readiness check: tooling present, API reachable, CRDs `testruns.k6.io` / `privateloadzones.k6.io`, controller Deployment ready, TestRuns with their stage, and `k6_cr` pods that are not Running / Succeeded.

| Exit | Meaning |
|---|---|
| 0 | Ready |
| 2 | `kubectl` not found |
| 3 | Cluster unreachable |
| 4 | CRDs missing |
| 5 | Controller not ready |
| 64 | Usage error |

### `tools/k6_guard.py` (python3 stdlib only)

```bash
python3 engineering/load-tests/tools/k6_guard.py lint script.js
python3 engineering/load-tests/tools/k6_guard.py summary summary.json
python3 engineering/load-tests/tools/k6_guard.py compare baseline.json candidate.json --tolerance 10 --rate-tolerance 1
python3 engineering/load-tests/tools/k6_guard.py render-testrun --name N --configmap CM --file F \
  [--namespace NS] [--parallelism P] [--image IMG] [--arguments ARGS] [--separate] [--no-cleanup]
python3 engineering/load-tests/tools/k6_guard.py status --name N [--namespace NS] [--context CTX]
```

| Subcommand | What it does | Exit |
|---|---|---|
| `lint <script>` | Static checks; JSON findings with severity `error` / `warn`: v2-removed APIs, `open()` outside the init context, missing `options.thresholds`, hard-coded credentials, template-literal URLs without a `name` tag, closed-model loop without `sleep`, `k6/experimental/*` imports | 0 no errors, 1 error findings |
| `summary <summary.json>` | Parses the `handleSummary` `JSON.stringify(data)` output into key metrics, threshold pass / fail, warnings and a verdict | 0 pass, 1 thresholds failed, 2 indeterminate (no threshold data) |
| `compare <baseline> <candidate> [--tolerance PCT] [--rate-tolerance PP]` | Trend p95 / p99 / avg (percent) and rate (percentage points) regressions | 0 ok, 1 regression |
| `render-testrun ...` | Prints TestRun YAML to stdout; never applies | — |
| `status --name N ...` | `kubectl get` of the TestRun stage plus runner pod exit codes (initializer / starter pods are labelled but ignored for the verdict) → verdict `pass` / `fail` / `running` / `error`; `indeterminate` when no runner exit code is visible; `unavailable` when the TestRun or its pods cannot be listed | 0 pass, 1 fail, 2 kubectl unavailable, 3 running, 4 error, 5 indeterminate (no pods) |
| any | Bad usage / unreadable input | 64 usage, 66 unreadable input |

### `tools/k6_mcp_server.py`

MCP server `k6-guard`, read-only. Tools: `k6_lint_script`, `k6_summarize`, `k6_compare_summaries`, `k6_render_testrun`, `k6_testrun_status`, `k6_operator_doctor`. `K6_GUARD_ROOT=/abs/dir` confines file reads.

### `tools/k6-selftest.sh`

Offline self-test of `k6_guard.py` and the MCP server (no cluster, no network, no load).

```bash
bash engineering/load-tests/tools/k6-selftest.sh
```

---

## Anti-patterns

| Anti-pattern | Why it hurts | Do instead |
|---|---|---|
| Running `k6 run` / applying a TestRun against a shared or production target without sign-off | Unplanned outage; someone else's test ruined | State target, peak, duration, window; get explicit approval |
| No `thresholds` | Exit code is always 0; CI gate is fake | Encode SLOs as thresholds (§A.2) |
| `ramping-vus` for a throughput SLO | Coordinated omission hides slowdowns | `constant-arrival-rate` / `ramping-arrival-rate` + `dropped_iterations` threshold |
| `sleep()` at the end of arrival-rate iterations | Wastes VUs, causes dropped iterations | Let the rate pace; `sleep` only in closed models |
| Skipping the smoke test | Broken scripts burn an hour of load and a test window | Smoke first; `parallelism: 1` first on the operator |
| Raw dynamic URLs without `name` | Metric cardinality explosion, OOM on generator and Prometheus | `tags: { name }` or `http.url` |
| Credentials in the script, ConfigMap or `arguments` | Leaked to anyone with read access to the namespace / repo | `k6/secrets`, `secretKeyRef`, `envFrom` |
| `kubectl wait --for=condition=TestRunFinished` (qaskills) | Condition does not exist; CI hangs to timeout | Poll `.status.stage` for `finished` / `error` |
| Gating CI on stage `finished` | Failed thresholds still reach `finished` | Gate on runner pod exit codes (`-l k6_cr=<name>`) |
| `cleanup: post` in CI | Pods deleted before exit codes / logs are read | Leave cleanup off; delete after collecting evidence |
| Treating `parallelism` as a multiplier | 4 runners × "100 VUs" is still 100 VUs | Size total load in the script; parallelism only splits it |
| Multi-file script as separate ConfigMap keys / > 1 MiB ConfigMap | Imports not found; apply fails at 1,048,576 bytes | `k6 archive` → one `archive.tar`; PVC or image when bigger |
| Unpinned `runner.image` / `grafana/k6:latest` | k6 version drifts between runs; docs and code disagree on the default | Pin `grafana/k6:2.4.0` or `runner-v1.8.0` |
| Quoted values in `arguments` | `bare " in non-quoted-field` parse error | `.spec.args` list |
| `kind: K6` from old blog posts | CRD removed in v0.0.19 | `kind: TestRun` |
| Default-deny NetworkPolicy without a :6565 rule | v1.8 controller cannot start runners; stuck at `created` | Allow `k6-operator-system` → `app: k6` TCP 6565 |
| Istio sidecars without native sidecars | `istio-proxy` never exits; Jobs hang | Native sidecars or ambient mode |
| `batch/v1beta1` CronJob from the docs | Removed in Kubernetes 1.25 | `batch/v1`, `serviceAccountName` |
| `--no-summary`, `k6 cloud script.js`, `k6 login`, externally-controlled executor | Removed in k6 v2 | `--summary-mode=disabled`, `k6 cloud run`, `k6 cloud login`, arrival-rate executors |
| New pipelines on `influxdb` / `experimental-prometheus-rw` | Deprecated in v2.4, removal planned in v3 | `-o opentelemetry` (remote write still works until v3) |
| `--out cloud` with `parallelism` > 20 | Unsupported in cloud output mode | ≤ 20 runners, or use a PLZ |
| Blaming the SUT while runners are CPU-throttled | Client-side latency reported as server latency | Check runner CPU / `dropped_iterations` first (§D.9) |
| Judging by averages or max | Averages hide tails; max is noise | p95 / p99 per `name`, plus error rate |
| Comparing runs with different profiles / images / parallelism | False regressions and false passes | Like-for-like baseline; `k6_guard.py compare` |
| Plain arrays for large test data | Copied into every VU — memory × VUs | `SharedArray` |
| Production run started from an env var, without a signed window file | A leftover variable aims the next run at production | Explicit `--target production` flag + window file with approver, start/end, max factor, scenario allowlist (§F.1) |
| Sharing a rotating-refresh-token web client across runners | Second refresh of the same token revokes the token family; looks like an outage | Dedicated client with non-rotating refresh tokens (§F.3) |
| Counting expected "no work" responses in the brakes | The brake aborts a healthy run | Separate counter, no threshold outside smoke (§F.2) |
| Only a rate brake on a long soak | Cumulative rate hides a total outage for minutes | Absolute server-error cap scaled to planned requests (§F.2) |
| Reporting "cleanup failed" as success or as a threshold failure | Load may still be running and nobody looks | Distinct exit code that wins over 0 and 99 (§F.4) |

---

## Pre-done verification checklist

- [ ] `k6 version` / operator image tag checked; no v2-removed syntax (`k6_guard.py lint` shows no `error` findings).
- [ ] Test plan exists: goal, SLOs, model, profile, environment.
- [ ] Every SLO is a threshold; `http_req_failed` and `http_req_duration` p95/p99 at minimum; `dropped_iterations` thresholded for arrival-rate scenarios.
- [ ] Executor matches the SLO (open model for throughput); no trailing `sleep()` in arrival-rate code.
- [ ] Dynamic URLs carry `name` tags; no credentials in the script, ConfigMap or `args`.
- [ ] Test data loaded with `SharedArray`; env-driven options have defaults.
- [ ] Smoke run passed (locally or `parallelism: 1`).
- [ ] Multi-file scripts shipped as `k6 archive`; ConfigMap < 1,048,576 bytes.
- [ ] `runner.image` pinned; custom images contain `sh` and the extension (`k6 version` inside the image).
- [ ] `k6-operator-doctor.sh` exits 0; NetworkPolicy allows :6565 from the controller; Istio uses native sidecars or ambient mode.
- [ ] Rendered TestRun reviewed; `parallelism` understood as a split; no `cleanup: post` in CI.
- [ ] **Human approval recorded for target, peak rate / VUs, duration and time window before any load started.**
- [ ] Production only: signed window file, explicit target flag, steps 0.25→0.5→1×, brakes with `delayAbortEval`, dedicated non-rotating OAuth client, credentials valid past the end, runners off production nodes, window announced with the stop command (Phase F).
- [ ] Outputs configured (OpenTelemetry preferred) and `handleSummary` writes `summary.json`.
- [ ] CI waits on `.status.stage` (`finished` / `error`) and gates on runner exit codes; logs collected with `if: always()` (or equivalent).
- [ ] Results read in order (load achieved → errors → checks → latency → composition); compared with the baseline; client vs server saturation ruled out.
- [ ] `./scripts/validate-skills.sh` passes after editing this skill.

---

## Subagent orchestration

Agents live in `.claude/agents/`.

| Agent | Phase | Owns | Hands off to |
|---|---|---|---|
| `k6-test-strategist` | A | Test plan, SLO → threshold mapping, test type, executor choice, approval request | `k6-script-author` |
| `k6-script-author` | B | Scripts, k6 Studio exports, data / secrets wiring, `lint` clean, smoke run (after approval) | `k6-operator-engineer` (distributed) or `k6-pipeline-integrator` (single-runner CI) |
| `k6-operator-engineer` | C | Operator install / upgrade, doctor, TestRun / PLZ manifests, runner images, NetworkPolicy, Istio, troubleshooting | `k6-results-analyst`, `k6-pipeline-integrator` |
| `k6-results-analyst` | D | Outputs, dashboards, summary / compare verdicts, bottleneck triage, report | `k6-test-strategist` (next iteration) |
| `k6-pipeline-integrator` | E | CI jobs, approval gates, stage wait + exit-code gate, artefacts, CronJobs + RBAC | `k6-results-analyst` |

Sibling skills:

| Need | Skill |
|---|---|
| Prometheus (remote-write receiver, native histograms), Grafana, OTel Collector | `operations/observability-stack` |
| Cluster Day-2: nodes, quotas, PDBs, autoscaler, events | `operations/kubernetes-operations` |
| Workflow syntax, environments, runners, OIDC | `platform-engineering/github-actions` |
| Packaging / upgrading the operator chart or wrapping TestRuns in a chart | `platform-engineering/helm-chart-packages` |
| Kafka producer / consumer load with xk6-kafka | `platform-engineering/kafka-load-test` |

---

## References

### k6 documentation (grafana.com)
- https://grafana.com/docs/k6/latest/
- https://grafana.com/docs/k6/latest/get-started/
- https://grafana.com/docs/k6/latest/get-started/running-k6/
- https://grafana.com/docs/k6/latest/set-up/install-k6/
- https://grafana.com/docs/k6/latest/using-k6/k6-options/reference/
- https://grafana.com/docs/k6/latest/using-k6/test-lifecycle/
- https://grafana.com/docs/k6/latest/using-k6/environment-variables/
- https://grafana.com/docs/k6/latest/using-k6/javascript-typescript-compatibility-mode/
- https://grafana.com/docs/k6/latest/using-k6/scenarios/ (executors, concepts/open-vs-closed, concepts/dropped-iterations)
- https://grafana.com/docs/k6/latest/using-k6/checks/
- https://grafana.com/docs/k6/latest/using-k6/thresholds/
- https://grafana.com/docs/k6/latest/using-k6/tags-and-groups/
- https://grafana.com/docs/k6/latest/using-k6/metrics/ (reference, create-custom-metrics)
- https://grafana.com/docs/k6/latest/javascript-api/ (k6-http, k6-execution, k6-secrets, k6-data/sharedarray)
- https://grafana.com/docs/k6/latest/javascript-api/k6-http/set-response-callback/
- https://grafana.com/docs/k6/latest/using-k6-browser/
- https://grafana.com/docs/k6/latest/testing-guides/test-types/
- https://grafana.com/docs/k6/latest/testing-guides/running-large-tests/
- https://grafana.com/docs/k6/latest/testing-guides/load-testing-websites/
- https://grafana.com/docs/k6/latest/examples/data-parameterization/
- https://grafana.com/docs/k6/latest/examples/correlation-and-dynamic-data/
- https://grafana.com/docs/k6/latest/results-output/ (end-of-test, custom-summary, real-time/json, prometheus-remote-write, opentelemetry, web-dashboard, cloud)
- https://grafana.com/docs/k6/latest/extensions/ (explore, run, build-k6-binary-using-go, build-k6-binary-using-docker)
- https://grafana.com/docs/k6/latest/set-up/configure-ai-assistant/
- https://grafana.com/docs/k6/latest/set-up/configure-ai-assistant/bootstrap-with-k6-x-agent/

### k6-operator documentation (grafana.com)
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/install-k6-operator/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/upgrade-k6-operator/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/troubleshooting/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/browser-tests/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/executing-k6-scripts-with-testrun-crd/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/configure-testrun-crd/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/extensions/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/istio/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/k6-operator-to-gck6/
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/usage/scheduling-tests/
- https://grafana.com/docs/grafana-cloud/testing/k6/author-run/private-load-zone-v2/ (referenced, not fetched)

### k6-docs source
- https://github.com/grafana/k6-docs
- https://api.github.com/repos/grafana/k6-docs/git/trees/main?recursive=1
- https://raw.githubusercontent.com/grafana/k6-docs/main/docs/sources/k6/next/shared/k6-operator/troubleshooting-how-to.md
- https://raw.githubusercontent.com/grafana/k6-docs/main/docs/sources/k6/next/shared/k6-operator/troubleshooting-common-scenarios.md

### k6 source and releases
- https://github.com/grafana/k6/releases
- https://github.com/grafana/k6/releases/tag/v2.0.0
- https://github.com/grafana/k6/releases/tag/v1.0.0
- https://github.com/grafana/k6/blob/master/errext/exitcodes/codes.go

### k6-operator source, releases and chart
- https://github.com/grafana/k6-operator
- https://api.github.com/repos/grafana/k6-operator/releases
- https://github.com/grafana/k6-operator/releases
- https://api.github.com/repos/grafana/k6-operator/git/trees/main?recursive=1
- https://github.com/grafana/k6-operator/blob/main/docs/crd-generated.md
- https://github.com/grafana/k6-operator/blob/main/docs/plz.md
- https://github.com/grafana/k6-operator/blob/main/docs/env-vars.md
- https://github.com/grafana/k6-operator/blob/main/docs/versioning.md
- https://github.com/grafana/k6-operator/blob/main/docs/on-native-distributed-execution.md
- https://github.com/grafana/k6-operator/blob/main/charts/k6-operator/values.yaml
- https://github.com/grafana/k6-operator/blob/main/charts/k6-operator/Chart.yaml
- https://github.com/grafana/k6-operator/tree/main/config/samples
- https://github.com/grafana/k6-operator/tree/main/e2e
- https://github.com/grafana/k6-operator/blob/main/pkg/resources/jobs/ (initializer.go, runner.go, starter.go, stopper.go, helpers.go)
- https://github.com/grafana/k6-operator/blob/main/pkg/resources/containers/ (curl.go, curl_start.go)
- https://github.com/grafana/k6-operator/blob/main/pkg/segmentation/segmentation.go
- https://github.com/grafana/k6-operator/blob/main/api/v1alpha1/ (k6conditions.go, testrun_types.go)
- https://github.com/grafana/k6-operator/blob/main/internal/controller/ (k6_finish.go, testrun_controller.go, k6_stop.go)
- https://grafana.github.io/helm-charts/index.yaml

### k6 Studio
- https://grafana.com/docs/k6-studio/
- https://grafana.com/docs/k6-studio/set-up/install/
- https://grafana.com/docs/k6-studio/components/generator/
- https://grafana.com/docs/k6-studio/components/test-recorder/
- https://github.com/grafana/k6-studio/releases

### Dashboards and outputs
- https://grafana.com/grafana/dashboards/19665-k6-prometheus/
- https://grafana.com/grafana/dashboards/18030
- https://github.com/grafana/xk6-output-prometheus-remote

### CI/CD
- https://github.com/grafana/setup-k6-action
- https://github.com/grafana/run-k6-action
- https://grafana.com/docs/learning-paths/automate-k6-cicd/add-pipeline-step/
- https://grafana.com/docs/learning-paths/automate-k6-cicd/handle-exit-code/
- https://grafana.com/docs/learning-paths/automate-k6-cicd/stream-results-cloud/
- https://grafana.com/blog/load-testing-with-gitlab/

### MCP servers and AI tooling
- https://github.com/grafana/mcp-k6
- https://github.com/grafana/xk6-subcommand-agent
- https://github.com/grafana/mcp-grafana
- https://context7.com/grafana/k6-docs
- https://context7.com/docs
- https://context7.com/docs/clients/claude-code
- https://context7.com/docs/resources/all-clients

### Secondary sources
- https://qaskills.sh/blog/k6-operator-kubernetes-distributed-load-testing (2026-09-24). Useful: the fit / no-fit guidance, the `parallelism: 1` migration path, idempotent ConfigMaps, `if: always()` artefact collection, the "parallelism splits load" warning and its list of common agent mistakes. **Found wrong or incomplete:** (1) its CI step `kubectl wait --for=condition=TestRunFinished` — the operator has no such condition, so the wait hangs until timeout; wait on `.status.stage` instead; (2) it treats a finished TestRun as the result, but a TestRun with failed thresholds still reaches `finished` — gate on runner exit codes; (3) it cites no dashboard IDs (use 19665 / 18030). Its Prometheus remote-write pattern is valid but that output is deprecated since k6 v2.4.
- https://loadfocus.com/blog/k6-grafana-dashboard/ (search result while confirming dashboard IDs)

### Doc-vs-code conflicts recorded in this skill
- Default runner image: extensions doc says `ghcr.io/grafana/k6-operator:latest-runner`; code (`runner.go`) and `versioning.md` say `grafana/k6:latest` → pin `runner.image`.
- Scheduling doc uses `batch/v1beta1` and `serviceAccount: k6` → `batch/v1` and `serviceAccountName` matching the RBAC.
- Troubleshooting doc says `n + 2` Jobs → `n + 1` since the v1.8.0 built-in starter.
- PLZ sample uses flat `resources` → CRD requires `resources.limits.{cpu,memory}`.
- Helm `service.enabled` comment says default false → actual default `true`.
- Install doc's `git checkout v0.0.22` → use the latest tag (v1.8.0).
- run-k6-action README uses `--compatibility-mode experimental_enhanced` → removed; TypeScript is native.
