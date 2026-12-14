---
name: cloudnative-pg-operations
description: >-
  MUST USE when operating, tuning, restarting, moving, or troubleshooting a
  **CloudNativePG (CNPG)** PostgreSQL `Cluster` on Kubernetes day to day, and
  especially when a database pod is evicted, rescheduled, or stuck during node
  maintenance. Owns the CNPG shutdown and disruption model — `smartShutdownTimeout`
  (default 180 s before operator 1.31.0, 0 from 1.31.0, and existing clusters keep
  the stored value), `stopDelay` (must exceed `smartShutdownTimeout`),
  `inheritedMetadata` (annotations and labels patched onto running pods in place),
  `enablePDB` and why a PodDisruptionBudget on a single instance traps node drain
  and drift, the `karpenter.sh/do-not-disrupt` annotation, and moving a
  single-instance pod by hand (cordon the old nodes in the same availability zone,
  then delete the pod) instead of `kubectl cnpg restart` or `kubectl drain`.
  Use for — "database down for 3 minutes", "CNPG pod evicted", "node stuck
  Drifted", "consolidation evicted postgres", "smartShutdownTimeout",
  "stopDelay", "inheritedMetadata", "enablePDB", "cnpg restart did not move the
  pod", "single instance vs 2 instances", "switchover", "primary moved",
  `kubectl cnpg status`, `kubectl cnpg promote`. Backup/restore and connection
  pooling are covered only as pointers to the upstream docs.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: operations
  platform: kubernetes
  tool: cloudnative-pg
  pattern: day2-operations
  api-versions: postgresql.cnpg.io/v1
---

# CloudNativePG operations

Day-2 operations for PostgreSQL clusters managed by the **CloudNativePG** operator:
how the operator stops and starts an instance, what that means when a node goes away,
and how to keep a single-instance database from being taken down by routine node
lifecycle. Installing the operator and designing a new cluster are out of scope;
read the upstream docs (`cloudnative-pg.io/documentation`) for those.

---

## CORE PRINCIPLES

1. **Instance count decides the disruption model.** With 2+ instances an eviction
   becomes a switchover: the primary moves and clients reconnect in seconds. With one
   instance an eviction is an outage that lasts the whole shutdown plus the start of a
   new pod. Run production with 2+ instances; treat a single instance as a
   staging/dev cost trade-off and protect it explicitly.
2. **Downtime has a number.** A single-instance move costs about
   `smartShutdownTimeout` + volume attach + pod start. If an alert uses a `for:`
   shorter than that, every routine eviction pages. Compute it before you tune alerts.
3. **Do not put a PDB on a single instance.** It protects nothing (the pod still has to
   move eventually) and it blocks node drain, drift and expiry. Use the
   `karpenter.sh/do-not-disrupt` annotation plus a node `terminationGracePeriod`
   instead (Phase B), or go to 2 instances and keep the PDB.
4. **Restart is not move.** `kubectl cnpg restart` restarts PostgreSQL in place: same
   pod, same node. It does not get you off a node that has to go.
5. **Verify on the running object.** Defaults changed between operator versions and
   existing clusters keep the stored value. Read the field from the live `Cluster`,
   not from the chart default or the docs.

---

## TRIAGE MAP

| Symptom | Likely cause | Go to |
|---|---|---|
| Database unreachable for ~3 min, then fine; pod age resets | Node consolidation or drift evicted the single instance; shutdown waited `smartShutdownTimeout` (180 s on the older default) | Phase A, Phase B |
| Node stays `Drifted` / expired for days or weeks | PDB on a single instance, or `do-not-disrupt` with no node `terminationGracePeriod` | Phase B |
| `kubectl cnpg restart` ran but the pod is still on the old node | Restart is in place by design | Phase C |
| Annotation added to `inheritedMetadata` but the pod "did not restart" | It does not need to; the operator patches running pods in place | Phase B |
| An alert fires on every node rotation | Alert `for:` shorter than the real move time | Phase A + `observability-stack` |

---

## PHASE A — Shutdown timing

The operator stops an instance in two steps: a **smart** shutdown (waits for clients
to disconnect) bounded by `smartShutdownTimeout`, then a **fast** shutdown, the whole
stop bounded by `stopDelay`, which also sets the pod's termination grace period.

- `smartShutdownTimeout`: default **180 s before operator 1.31.0**, **0 from 1.31.0**.
  A cluster created under the old default keeps `180` stored in its spec after the
  operator upgrade; nothing rewrites it.
- `stopDelay` must be **greater** than `smartShutdownTimeout`, otherwise the kubelet
  kills the pod before the fast shutdown has time to run.
- For a single instance whose clients reconnect anyway, a short smart shutdown (for
  example 15 s) removes most of the move time.

```bash
# What the live cluster actually uses
kubectl -n <ns> get cluster <name> \
  -o jsonpath='{.spec.instances}{" "}{.spec.smartShutdownTimeout}{" "}{.spec.stopDelay}{"\n"}'
kubectl cnpg status <name> -n <ns>
```

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: app-db
spec:
  instances: 1
  smartShutdownTimeout: 15   # seconds; explicit, do not rely on the version default
  stopDelay: 60              # must exceed smartShutdownTimeout
  enablePDB: false           # single instance: a PDB only traps node maintenance
  inheritedMetadata:
    annotations:
      karpenter.sh/do-not-disrupt: "true"
```

If you package the `Cluster` in a Helm chart, expose `inheritedMetadata` and
`smartShutdownTimeout` as passthrough values and omit them when unset, so existing
consumers render the same manifest (see `helm-chart-packages`).

---

## PHASE B — Living with a node autoscaler (Karpenter)

- **Consolidation evicts a single instance.** A NodePool with
  `consolidationPolicy: WhenEmptyOrUnderutilized` and a short `consolidateAfter`
  (for example `1m`) will move the database pod to pack nodes tighter, and the
  database is down for the whole move.
- **`inheritedMetadata` reaches running pods in place.** Adding
  `karpenter.sh/do-not-disrupt: "true"` there patches the existing pod without a
  restart; check with
  `kubectl -n <ns> get pod <cluster>-1 -o jsonpath='{.metadata.annotations}'`.
  Karpenter then reports the node as not consolidatable because of `do-not-disrupt`.
- **`do-not-disrupt` alone can pin a node forever.** Drift and expiry wait for the pod.
  Pair it with a NodePool `spec.template.spec.terminationGracePeriod` (for example
  `24h`): after that deadline Karpenter drains anyway. Karpenter v1.x reads this field
  from the **NodeClaim**, which copies it only at creation, so existing nodes never get
  it and changing it drifts every node in the pool (see `karpenter-operations`).
- **A PDB on a single instance has the same trap, without the escape hatch.** Keep
  `enablePDB: false` while `instances: 1`; turn it back on when you go to 2+.

---

## PHASE C — Moving a single-instance pod by hand

Use this when a node must go (stuck `Drifted`, maintenance) and you accept a short outage.

1. Find the node and zone: `kubectl -n <ns> get pod <cluster>-1 -o wide`, then the
   node's `topology.kubernetes.io/zone` label. A zonal volume (EBS, for example) pins
   the pod to that zone.
2. Cordon the old node **and the other old nodes in the same zone**, so the pod cannot
   land on another node that is about to go. Leave them cordoned; drift or expiry
   removes them.
3. Delete the pod: `kubectl -n <ns> delete pod <cluster>-1`. The operator recreates it;
   the autoscaler adds a node in that zone if needed.
4. Expect downtime of about `smartShutdownTimeout` + start. Confirm with
   `kubectl cnpg status <cluster> -n <ns>` and the application's own health check.

Do **not**:

- run `kubectl cnpg restart` — it restarts in the same pod on the same node;
- run `kubectl drain` — it fights the PDB or `do-not-disrupt` and can hang, while
  cordon + delete is explicit and bounded;
- uncordon the old nodes "to be tidy" — new pods land there and get evicted again.

---

## PHASE D — Production shape

- `instances: 2` or more with the PDB enabled, so an eviction is a switchover.
- Spread instances across zones and check that the NodePool can provision in each
  volume's zone.
- Keep `smartShutdownTimeout` explicit in the manifest so an operator upgrade does not
  silently change shutdown behaviour.
- Changing instance resources triggers a rolling restart; plan it like a deploy.

---

## Pointers (not covered in depth)

- **Backup and restore** (Barman Cloud or the backup plugin, `ScheduledBackup`,
  point-in-time recovery, recovery bootstrap): follow the upstream docs; rehearse a
  restore into a separate cluster and check the data, not only the green status.
- **Connections** (`Pooler` / PgBouncer, the `-rw` / `-ro` / `-r` services): clients
  should use the `-rw` service, not a pod, so a switchover is transparent.
- **Pod names** are `<cluster>-<n>`; when you search logs or the audit log for the
  database, search for that name, not for the application deployment.

---

## ANTI-PATTERNS

| Violation | Why it hurts | Do instead |
|---|---|---|
| PDB with `instances: 1` | Blocks drain, drift and expiry; the node stays old for weeks | `enablePDB: false` + `do-not-disrupt` + node `terminationGracePeriod`, or 2 instances |
| `do-not-disrupt` without a node `terminationGracePeriod` | The node can never be replaced | Set the grace period on the NodePool and cycle the pod once |
| `kubectl cnpg restart` to move a pod | Restarts in place | Cordon the same-zone old nodes, delete the pod |
| Trusting the documented default of `smartShutdownTimeout` | Existing clusters keep 180 after the upgrade | Read the live spec; set it explicitly |
| `stopDelay` ≤ `smartShutdownTimeout` | The kubelet kills the pod mid-shutdown | `stopDelay` strictly greater |
| Raising an alert's `for:` to hide eviction pages | Also hides real outages | Fix the eviction cause; keep `for:` |

---

## PRE-DONE CHECKLIST

- [ ] `instances`, `smartShutdownTimeout`, `stopDelay` and `enablePDB` read from the live `Cluster`.
- [ ] Single instance: no PDB, `do-not-disrupt` present on the running pod, NodePool has a `terminationGracePeriod`.
- [ ] Production: 2+ instances with a PDB.
- [ ] Any manual move followed Phase C and the old nodes stay cordoned.
- [ ] Downtime estimate compared with the alert `for:` values.

## REFERENCE

- CloudNativePG docs: `cloudnative-pg.io/documentation` (instance manager, shutdown, PDB, `inheritedMetadata`, backup and recovery).
- Sibling skills: `karpenter-operations` (disruption, NodeClaim fields), `observability-stack` (`for:` vs restarts), `alert-triage` (diagnosing the page), `helm-chart-packages` (passthrough values), `kubernetes-operations` (generic pod triage).
