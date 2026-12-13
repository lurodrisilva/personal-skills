#!/usr/bin/env bash
# k3s-doctor.sh — READ-ONLY health snapshot of a running K3s cluster.
#
# Answers "is this K3s cluster healthy, and what is it running?":
#   1. kubectl + context        (honours KUBECONFIG and --context)
#   2. nodes                    (Ready condition, roles, kubelet version per node)
#   3. version skew             (agent kubelet versions must not be newer than servers;
#                                control-plane and etcd-only nodes both count as servers)
#   4. packaged components      (coredns, local-path-provisioner, metrics-server, traefik, svclb-*)
#   5. HelmChart CRs            (helm.cattle.io) and helm-install-* Jobs with condition Failed=True
#   6. etcd snapshots           (ETCDSnapshotFile count, if the CRD exists)
#   7. k6-operator              (namespace k6-operator-system, CRD testruns.k6.io) — informational
#
# It only runs `kubectl get` / `version` / `config current-context`. It never applies,
# deletes, patches, drains, cordons or execs, never reads Secrets and never prints tokens.
# Remediation (restarting k3s, deleting a failed Job, uncordoning) is a human step.
# A check that cannot run (Forbidden, timeout, ...) is reported as
# "UNKNOWN (check failed: <first stderr line>)" — never as healthy or absent.
#
# Usage:
#   bash k3s-doctor.sh                     # current KUBECONFIG context
#   bash k3s-doctor.sh --context my-k3s    # explicit kube context
# Exit: 0 healthy · 2 kubectl missing · 3 API unreachable · 4 node(s) NotReady
#       · 5 component unhealthy (deployment not ready / helm-install job failed / version skew)
#       · 6 incomplete (no problem found, but some checks could not run) · 64 usage
set -euo pipefail

CTX_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --context) [[ -n "${2:-}" && "${2:0:1}" != "-" ]] || { echo "usage: $0 [--context CTX]" >&2; exit 64; }; CTX_ARGS=(--context "$2"); shift 2 ;;
    -h|--help) sed -n '2,27p' "$0"; exit 0 ;;
    *)         echo "unknown argument: $1" >&2; echo "usage: $0 [--context CTX]" >&2; exit 64 ;;
  esac
done

k() { kubectl "${CTX_ARGS[@]+"${CTX_ARGS[@]}"}" --request-timeout=15s "$@"; }

command -v kubectl >/dev/null 2>&1 || { echo "kubectl is required (K3s ships it as 'k3s kubectl')" >&2; exit 2; }

# kq ARGS... — run `k`, stdout into KOUT; on failure KERR = first stderr line, return 1.
KTMP="$(mktemp "${TMPDIR:-/tmp}/k3s-doctor.XXXXXX")"
trap 'rm -f "$KTMP"' EXIT
KOUT=""; KERR=""; incomplete=0
kq() {
  if KOUT="$(k "$@" 2>"$KTMP")"; then return 0; fi
  KOUT=""; KERR="$(head -n 1 "$KTMP" | cut -c1-200)"; KERR="${KERR:-kubectl exited non-zero}"
  return 1
}
unknown() { printf '  %-24s UNKNOWN (check failed: %s)\n' "$1" "$KERR"; incomplete=1; }
# exists RESOURCE NAME — 0 present, 1 NotFound, 2 check failed (KERR set)
exists() {
  kq get "$@" -o name && return 0
  case "$KERR" in *NotFound*|*"not found"*) return 1 ;; esac
  return 2
}

echo "== Cluster =="
echo "  kubeconfig: ${KUBECONFIG:-~/.kube/config (default)}"
echo "  context:    $(kubectl "${CTX_ARGS[@]+"${CTX_ARGS[@]}"}" config current-context 2>/dev/null || echo none)"
if ! k version >/dev/null 2>&1; then
  echo "  API server unreachable with this context" >&2
  exit 3
fi
server_ver="$(k version -o json 2>/dev/null | sed -nE 's/.*"gitVersion": *"([^"]+)".*/\1/p' | tail -1 || true)"
echo "  api:        reachable (server ${server_ver:-unknown})"

unhealthy=0

echo
echo "== Nodes =="
notready=0; nodes=""
if ! kq get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.conditions[?(@.type=="Ready")].status}{"\t"}{.metadata.labels.node-role\.kubernetes\.io/control-plane}{"\t"}{.status.nodeInfo.kubeletVersion}{"\t"}{.metadata.labels.node-role\.kubernetes\.io/etcd}{"\n"}{end}'; then
  unknown "nodes"
elif [[ -z "$KOUT" ]]; then
  echo "  no nodes listed"
  notready=1
else
  nodes="$KOUT"
  printf '  %-36s %-7s %-14s %s\n' NAME READY ROLE KUBELET
  echo "$nodes" | awk -F'\t' '{printf "  %-36s %-7s %-14s %s\n", $1, $2, ($3=="true"?"control-plane":($5=="true"?"etcd":"agent")), $4}'
  if echo "$nodes" | awk -F'\t' '$2 != "True" {bad = 1} END {exit !bad}'; then notready=1; fi
fi

echo
echo "== Version skew (agents must not be newer than servers) =="
if [[ -n "$nodes" ]]; then
  skew="$(echo "$nodes" | awk -F'\t' '
    function v(s,  a) { sub(/^v/, "", s); sub(/[+-].*/, "", s); split(s, a, "."); return a[1]*1000000 + a[2]*1000 + a[3] }
    $3 == "true" || $5 == "true" { if (min == "" || v($4) < min) { min = v($4); minv = $4 } }
    $3 != "true" && $5 != "true" { ag[$1] = $4 }
    END {
      if (min == "") { print "UNKNOWN no control-plane / etcd label found"; exit }
      for (n in ag) if (v(ag[n]) > min) print "SKEW " n " " ag[n] " > oldest server " minv
      print "OK oldest server " minv
    }')"
  if echo "$skew" | grep -q '^SKEW'; then
    echo "$skew" | sed 's/^/  /'
    unhealthy=1
  else
    echo "$skew" | sed 's/^/  /'
  fi
else
  echo "  skipped (no node list)"
fi

echo
echo "== Packaged components (kube-system) =="
deps_ok=1; deps=""
if kq get deploy -n kube-system -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.readyReplicas}{"\t"}{.spec.replicas}{"\n"}{end}'; then deps="$KOUT"; else deps_ok=0; fi
for comp in coredns local-path-provisioner metrics-server traefik; do
  if [[ $deps_ok -eq 0 ]]; then unknown "$comp"; continue; fi
  line="$(echo "$deps" | awk -F'\t' -v c="$comp" '$1 == c')"
  if [[ -z "$line" ]]; then
    printf '  %-24s disabled or missing\n' "$comp"
    continue
  fi
  ready="$(echo "$line" | cut -f2)"; want="$(echo "$line" | cut -f3)"
  if [[ "${ready:-0}" == "$want" ]]; then
    printf '  %-24s ready %s/%s\n' "$comp" "${ready:-0}" "$want"
  else
    printf '  %-24s NOT READY %s/%s\n' "$comp" "${ready:-0}" "$want"
    unhealthy=1
  fi
done
svclb=""; svclb_ok=1
if kq get ds -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.status.numberReady}{"\t"}{.status.desiredNumberScheduled}{"\n"}{end}'; then
  svclb="$(printf '%s\n' "$KOUT" | awk -F'\t' '$2 ~ /^svclb-/')"
else
  svclb_ok=0
fi
if [[ $svclb_ok -eq 0 ]]; then
  unknown "svclb (ServiceLB)"
elif [[ -z "$svclb" ]]; then
  printf '  %-24s disabled or missing (no LoadBalancer Services, or servicelb disabled)\n' "svclb (ServiceLB)"
else
  echo "$svclb" | awk -F'\t' '{printf "  %-24s %s/%s ready (%s)\n", $2, ($3==""?0:$3), $4, $1}'
  if echo "$svclb" | awk -F'\t' '($3==""?0:$3) != $4 {bad = 1} END {exit !bad}'; then unhealthy=1; fi
fi

echo
echo "== HelmCharts (helm.cattle.io) =="
rc=0; exists crd helmcharts.helm.cattle.io || rc=$?
if [[ $rc -eq 0 ]]; then
  if ! kq get helmcharts.helm.cattle.io -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.spec.chart}{"\t"}{.spec.version}{"\n"}{end}'; then
    unknown "HelmCharts"
  elif [[ -n "$KOUT" ]]; then
    echo "$KOUT" | awk -F'\t' '{printf "  %-14s %-28s %s %s\n", $1, $2, $3, $4}'
  else
    echo "  none"
  fi
  # Only condition Failed=True is terminal; a job still retrying (backoff) is not failed yet.
  if ! kq get jobs -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.status.conditions[?(@.type=="Failed")].status}{"\t"}{.status.failed}{"\n"}{end}'; then
    unknown "helm-install jobs"
  else
    failed="$(printf '%s\n' "$KOUT" | awk -F'\t' '$2 ~ /^helm-(install|delete)-/ && $3 == "True"')"
    if [[ -n "$failed" ]]; then
      echo "  failed helm jobs:"
      echo "$failed" | awk -F'\t' '{printf "    %-14s %-40s failed=%s\n", $1, $2, $4}'
      echo "  next: kubectl logs -n <ns> job/<name> ; kubectl describe helmchart -n <ns> <chart>"
      unhealthy=1
    else
      echo "  no failed helm-install jobs"
    fi
  fi
elif [[ $rc -eq 1 ]]; then
  echo "  CRD helmcharts.helm.cattle.io absent (helm-controller disabled?)"
else
  unknown "HelmChart CRD"
fi

echo
echo "== etcd snapshots =="
rc=0; exists crd etcdsnapshotfiles.k3s.cattle.io || rc=$?
if [[ $rc -eq 0 ]]; then
  if kq get etcdsnapshotfiles.k3s.cattle.io -o name; then
    n=0; [[ -z "$KOUT" ]] || n="$(printf '%s\n' "$KOUT" | wc -l | tr -d ' ')"
    echo "  ETCDSnapshotFile objects: ${n}"
    if [[ "$n" == "0" ]]; then echo "  (zero: SQLite / external datastore, snapshots disabled, or none taken yet)"; fi
  else
    unknown "ETCDSnapshotFiles"
  fi
elif [[ $rc -eq 1 ]]; then
  echo "  CRD etcdsnapshotfiles.k3s.cattle.io absent (not embedded etcd?)"
else
  unknown "ETCDSnapshotFile CRD"
fi

echo
echo "== k6-operator (informational) =="
rc=0; exists namespace k6-operator-system || rc=$?
case $rc in 0) echo "  namespace k6-operator-system present" ;; 1) echo "  namespace k6-operator-system not found" ;; *) unknown "k6 namespace" ;; esac
rc=0; exists crd testruns.k6.io || rc=$?
case $rc in 0) echo "  CRD testruns.k6.io present" ;; 1) echo "  CRD testruns.k6.io not installed" ;; *) unknown "k6 CRD" ;; esac

echo
if [[ $notready -eq 1 ]]; then
  echo "VERDICT: node(s) NotReady — check 'journalctl -u k3s' / 'journalctl -u k3s-agent' on the node."
  exit 4
fi
if [[ $unhealthy -eq 1 ]]; then
  echo "VERDICT: nodes Ready but a component is unhealthy (see above)."
  exit 5
fi
if [[ $incomplete -eq 1 ]]; then
  echo "VERDICT: incomplete — some checks could not run (UNKNOWN above); fix RBAC/connectivity and re-run."
  exit 6
fi
echo "VERDICT: healthy."
