#!/usr/bin/env bash
# k6-operator-doctor.sh — READ-ONLY readiness snapshot for distributed k6 on Kubernetes.
#
# Answers "can this cluster run a TestRun, and what is running right now?":
#   1. local tooling             (k6, kubectl, helm — versions only)
#   2. current kube context      (kubectl config current-context)
#   3. k6-operator CRDs          (testruns.k6.io, privateloadzones.k6.io)
#   4. operator controller       (Deployment in the operator namespace, image tag, ready replicas)
#   5. TestRuns                  (namespace, name, parallelism, stage) across namespaces
#   6. k6 pods not Running/Succeeded (Pending / CrashLoop / Error) with the k6_cr label
#
# It only runs `get`/`version`/`config current-context` verbs. It never applies, deletes,
# patches, scales or execs anything, never reads Secrets, and never starts load. Starting a
# test (`kubectl apply -f testrun.yaml`), installing/upgrading the operator, and deleting a
# TestRun are separate, human-approved actions — load tests hit real systems.
#
# Usage:
#   bash k6-operator-doctor.sh                       # operator namespace k6-operator-system
#   bash k6-operator-doctor.sh -n my-operator-ns     # custom operator namespace
#   bash k6-operator-doctor.sh --context kind-dev    # explicit kube context
# Exit: 0 ready · 2 kubectl missing · 3 cluster unreachable · 4 CRDs missing · 5 controller not ready
set -euo pipefail

OP_NS="k6-operator-system"
CTX_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--namespace) [[ -n "${2:-}" && "${2:0:1}" != "-" ]] || { echo "usage: $0 [-n NS] [--context CTX]" >&2; exit 64; }; OP_NS="$2"; shift 2 ;;
    --context)      [[ -n "${2:-}" && "${2:0:1}" != "-" ]] || { echo "usage: $0 [-n NS] [--context CTX]" >&2; exit 64; }; CTX_ARGS=(--context "$2"); shift 2 ;;
    -h|--help)      sed -n '2,22p' "$0"; exit 0 ;;
    *)              echo "unknown argument: $1" >&2; echo "usage: $0 [-n NS] [--context CTX]" >&2; exit 64 ;;
  esac
done

k() { kubectl "${CTX_ARGS[@]+"${CTX_ARGS[@]}"}" "$@"; }

echo "== Local tooling =="
for bin in k6 kubectl helm xk6; do
  if command -v "$bin" >/dev/null 2>&1; then
    case "$bin" in
      k6)      v="$(k6 version 2>/dev/null | head -1 || true)" ;;
      kubectl) v="$(kubectl version --client 2>/dev/null | head -1 || true)" ;;
      helm)    v="$(helm version --short 2>/dev/null || true)" ;;
      xk6)     v="$(xk6 version 2>/dev/null | head -1 || true)" ;;
    esac
    printf '  %-8s %s\n' "$bin" "${v:-present}"
  else
    printf '  %-8s not found\n' "$bin"
  fi
done
command -v kubectl >/dev/null 2>&1 || { echo "kubectl is required" >&2; exit 2; }

echo
echo "== Cluster =="
echo "  context: $(k config current-context 2>/dev/null || echo none)"
if ! k version --request-timeout=10s >/dev/null 2>&1; then
  echo "  API server unreachable with this context" >&2
  exit 3
fi
echo "  api:     reachable"

echo
echo "== k6-operator CRDs =="
missing=0
for crd in testruns.k6.io privateloadzones.k6.io; do
  if k get crd "$crd" >/dev/null 2>&1; then
    vers="$(k get crd "$crd" -o jsonpath='{.spec.versions[*].name}' 2>/dev/null || true)"
    printf '  %-26s present (versions: %s)\n' "$crd" "${vers:-?}"
  else
    printf '  %-26s MISSING\n' "$crd"
    [[ "$crd" == "testruns.k6.io" ]] && missing=1
  fi
done
if k get crd k6s.k6.io >/dev/null 2>&1; then
  echo "  k6s.k6.io                  present — legacy K6 kind; migrate manifests to TestRun"
fi

echo
echo "== Operator controller (namespace ${OP_NS}) =="
ctrl_ready=0
if k get namespace "$OP_NS" >/dev/null 2>&1; then
  deps="$(k get deploy -n "$OP_NS" -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.readyReplicas}{"/"}{.spec.replicas}{"\t"}{.spec.template.spec.containers[*].image}{"\n"}{end}' 2>/dev/null || true)"
  if [[ -n "$deps" ]]; then
    echo "$deps" | awk -F'\t' '{printf "  %-40s ready %-6s %s\n", $1, $2, $3}'
    echo "$deps" | awk -F'\t' '{split($2,a,"/"); if (a[1]!="" && a[1]==a[2] && a[1]+0>0) found=1} END {exit !found}' && ctrl_ready=1
  else
    echo "  no Deployments found"
  fi
else
  echo "  namespace ${OP_NS} not found (installed elsewhere? pass -n)"
fi

echo
echo "== TestRuns (all namespaces) =="
if [[ $missing -eq 0 ]]; then
  trs="$(k get testruns.k6.io -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.spec.parallelism}{"\t"}{.status.stage}{"\n"}{end}' 2>/dev/null || true)"
  if [[ -n "$trs" ]]; then
    printf '  %-20s %-32s %-11s %s\n' NAMESPACE NAME PARALLELISM STAGE
    echo "$trs" | awk -F'\t' '{printf "  %-20s %-32s %-11s %s\n", $1, $2, $3, ($4==""?"(none)":$4)}'
  else
    echo "  none"
  fi
else
  echo "  skipped (CRD missing)"
fi

echo
echo "== k6 pods not Running/Succeeded (label k6_cr) =="
bad="$(k get pods -A -l k6_cr --field-selector=status.phase!=Running,status.phase!=Succeeded \
        -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.status.phase}{"\n"}{end}' 2>/dev/null || true)"
if [[ -n "$bad" ]]; then
  echo "$bad" | awk -F'\t' '{printf "  %-20s %-48s %s\n", $1, $2, $3}'
  echo "  next: kubectl describe pod <pod> -n <ns> ; kubectl logs <pod> -n <ns>"
else
  echo "  none"
fi

echo
if [[ $missing -eq 1 ]]; then
  echo "VERDICT: k6-operator CRDs missing — install the operator (human-approved; see SKILL.md Phase C)."
  exit 4
fi
if [[ $ctrl_ready -eq 0 ]]; then
  echo "VERDICT: CRDs present but controller not ready in ${OP_NS}."
  exit 5
fi
echo "VERDICT: ready. Applying a TestRun starts real load — get explicit approval first."
