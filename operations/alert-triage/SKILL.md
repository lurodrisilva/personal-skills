---
name: alert-triage
description: >-
  MUST USE when a Prometheus / Alertmanager alert fires (or keeps firing and
  resolving) on a Kubernetes platform and you need to find out why before changing
  anything — "why did this page", "alert flapping", "fires every few hours",
  "fired and resolved by itself", "page on node rotation", "absent() alert",
  "series disappeared", "target down", "collector up == 0", "is the pod gone or
  just not scraped". Owns the read-first triage loop — read the alert (labels,
  start/resolve times, cadence) → read the rule from the main branch (`expr`,
  `for:`, comments) → correlate the firing/resolved times with Kubernetes audit-log
  events (evictions, deletes, recreations, and who did them) → separate "pod present
  but the collector cannot reach it" from "pod absent" → find the number that
  explains the duration → write a change table (id, description, repo/file:lines,
  risk, environment) → get the owner's ok per item → open PRs (executor plus
  independent reviewer) → report progress in the alert's channel thread. Fix the
  cause, not the `for:`. Hands rule authoring to `observability-stack`, node
  disruption to `karpenter-operations`, database pods to `cloudnative-pg-operations`,
  and shared-infrastructure changes to `shared-infra-change-control`.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: operations
  platform: kubernetes
  tool: prometheus, alertmanager
  pattern: day2-operations
---

# Alert triage

A disciplined loop for answering "why did this alert fire?" on a Kubernetes platform
before anyone edits a rule, a NodePool or a chart. The output is a short cause
statement with a number in it, a change table the owner approves item by item, and a
progress note in the thread where the alert was posted.

---

## CORE PRINCIPLES

1. **Read before you change.** The alert, the rule, and the events around the firing
   time come first. No PR before the cause is written down.
2. **The rule is the contract.** Read it from the main branch of the repo that deploys
   it, not from memory or from the Alertmanager UI summary. Ask: which cluster state
   makes `expr` true for longer than `for:`?
3. **Every page has a timeline.** Line up firing/resolved times against audit-log
   events (eviction, delete, create) and who caused them (autoscaler, GitOps
   controller, operator, human).
4. **Present vs absent are different problems.** "Pod exists but the collector cannot
   scrape it" and "pod does not exist" need different fixes.
5. **Find the number.** A good cause explains the duration: "the pod is down for
   ~3 min because shutdown waits 180 s, and the rule fires after 2 min".
6. **Fix the cause, not `for:`.** Raising `for:` hides the next real outage.
7. **Owner decides per item.** Each row of the change table gets its own ok; nothing
   rides along with an approved item.

---

## TRIAGE MAP

| Observation | Hypothesis | Check |
|---|---|---|
| Fires at a regular cadence (every N min or h) | A periodic job, a scrape gap, node rotation | Measure the cadence over ≥ 48 h; find the first occurrence |
| Fires, resolves in a few minutes, pod age resets | Pod evicted and recreated | Audit log: eviction + create on that pod |
| Fires while the pod is Running and Ready | Collector cannot reach it | `up` for the target, scrape errors, network policy, the producing `job=` label |
| A "new series" rule fires after an outage | `X unless X offset 10m` sees every series as new after a scrape gap | Check for a gap in the producer's `up` |
| `increase()` shows 0 where you expect a spike | Counter born already at N (no prior sample) | Look at the absolute value, not `increase()` |
| `kubectl` times out | Endpoint allowlist, not cluster down | Compare your egress IP with the endpoint's allowed CIDRs |

---

## PHASE A — Read the alert

- Full labels, `startsAt`, `endsAt`, and how many times it repeated.
- A **regular cadence** is a strong clue; measure it over at least 48 h before naming it.
- Which environment and which cluster. If staging and production share a cluster or a
  rule file, note it now (see `shared-infra-change-control`).

## PHASE B — Read the rule

Open the `PrometheusRule` (or rule file) on the main branch and copy the `expr`, the
`for:` and any comment. Example of a rule that pages on a routine eviction:

```yaml
- alert: DatabaseCollectorDown
  expr: |
    max by (cluster) (cnpg_collector_up) == 0
    or
    (
      max by (cluster) (max_over_time(cnpg_collector_up[6h]))
      unless max by (cluster) (cnpg_collector_up)
    )
  for: 2m
```

The second branch fires when the series existed in the last 6 h but is absent now. An
evicted single-instance database pod has no series while it is down, so the rule fires
whenever the move takes longer than 2 min.

## PHASE C — Correlate with the audit log

When `kubectl` is available, events and pod age give a first view; events expire
quickly, so the control-plane audit log is the durable source. On EKS it is the
CloudWatch log group `/aws/eks/<cluster>/cluster`, streams `kube-apiserver-audit-*`
(audit logging must be enabled):

```
fields @timestamp, objectRef.namespace, objectRef.name, verb, user.username
| filter @logStream like /kube-apiserver-audit/
| filter objectRef.resource = "pods"
| filter objectRef.subresource = "eviction" or verb in ["delete", "create"]
| filter objectRef.name like /<pod-prefix>/
| sort @timestamp asc
```

Read `user.username`: the node autoscaler's service account, the GitOps controller,
an operator, or a person. A pattern like "eviction by the autoscaler, recreation
~3 min later" plus a rule with `for: 2m` is a full explanation. See `aws-cli` for
running the query from the shell.

## PHASE D — Present or absent

| Pod absent (or recreated) | Pod present |
|---|---|
| Node autoscaler consolidation, spot interruption, drift/expiry | Restarts, readiness, container logs |
| PDB or `do-not-disrupt` interplay | `up{job=...}` for the target, scrape errors |
| Zonal volume pinning the pod to a zone without capacity | The series is produced by a different `job=` than the rule expects |
| Events sorted by time, pod age | `increase()` blind to newborn series; read absolute values |

## PHASE E — Find the number

Look for the configuration value that explains the observed duration: a shutdown
timeout, a grace period, a scrape interval, a cache TTL. Write it into the cause
statement. If no number explains the timeline, the hypothesis is not finished.

## PHASE F — Change table, owner ok, PRs

Write one row per change, from the main branch of each repo:

| id | description | repo · file:lines | risk | env | order | proof |
|---|---|---|---|---|---|---|
| M1 | Add passthrough fields to the chart (omitted → identical render) | charts · templates/cluster.yaml:40-48 | low; consumers that do not set them render the same | all | 1 | `helm template` diff empty |
| M2 | Annotate the database pod `do-not-disrupt` | app · values-staging.yaml:12 | low; applied in place, no restart | staging | 2 | annotation on the running pod |
| M3 | Node pool grace period | infra · nodepool.tf:30 | **shared**: every node drifts and is replaced | staging + prod | 3, in a window | plan shows only that field |

Also write the alternative you did not choose and why (for example "2 instances + PDB:
doubles the staging database cost").

- Get the owner's ok **per row**. No PR before the ok.
- One PR per repo; an executor writes it and an **independent reviewer** reviews it in
  its own worktree (see `shared-infra-change-control`).
- Change the alert rule only when the rule itself is wrong; a comment explaining the
  dependency is often the only rule change needed.

## PHASE G — Report in the alert's thread

Post in the thread where the alert landed:

- the cause in one line, with the number;
- the table or links to the PRs;
- what is already applied, and what waits for a window;
- the proof that will close it (for example "48 h without a page and without an
  autoscaler eviction on that pod").

---

## ANTI-PATTERNS

| Violation | Why it hurts | Do instead |
|---|---|---|
| Raising `for:` to stop the page | Hides the next real outage | Fix the cause; keep `for:` |
| Editing in the cluster with `kubectl edit/scale/patch` | The GitOps controller with self-heal reverts it within seconds | Change Git, or pause automated sync explicitly and restore it |
| Treating a `kubectl` timeout as "cluster down" | Often an endpoint allowlist | Check your egress IP against the allowed CIDRs |
| Naming a cadence from a few samples | Periodic noise has many causes | Measure 48 h, find the first occurrence |
| Opening PRs before the owner's ok | Unreviewed scope reaches shared infra | Table first, ok per row |
| "New series" rule `X unless X offset 10m` without a liveness guard | Pages after any scrape gap | Guard with the producer's `up` |
| Trusting `increase()` on a fresh counter | Returns 0 for a series born at N | Read the absolute value |

---

## PRE-DONE CHECKLIST

- [ ] Alert labels, times and cadence recorded.
- [ ] Rule `expr` and `for:` read from the main branch.
- [ ] Firing/resolved times matched to audit-log events with the actor named.
- [ ] Present vs absent decided with evidence.
- [ ] Cause statement contains the number that explains the duration.
- [ ] Change table with risk and environment; owner ok per row.
- [ ] PRs reviewed independently; progress posted in the alert's thread with the closing proof.

## REFERENCE

- Sibling skills: `observability-stack` (rule authoring, `for:` vs restarts), `karpenter-operations` (consolidation, drift, `do-not-disrupt`), `cloudnative-pg-operations` (database pod shutdown), `shared-infra-change-control` (tables, windows, merge discipline), `aws-cli` (Logs Insights from the CLI), `kubernetes-operations` (pod-failure trees).
