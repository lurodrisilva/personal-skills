#!/usr/bin/env python3
"""k6_guard — read-only helpers for the `load-tests` skill (Grafana k6 + k6-operator).

Python 3 standard library only. Nothing here generates load, applies a manifest,
or mutates a cluster: every subcommand either reads a file, prints text, or runs
a read-only `kubectl get`.

Subcommands
  lint <script>                         static checks on a k6 script (JSON findings)
  summary <summary.json>                digest a handleSummary JSON.stringify(data) file
  compare <baseline.json> <candidate.json> [--tolerance PCT] [--rate-tolerance PP]
                                        flag latency / error / throughput regressions
  render-testrun --name N --configmap CM --file F [--namespace NS] [--parallelism P]
                 [--image IMG] [--arguments ARGS] [--separate] [--no-cleanup]
                                        print a TestRun (k6.io/v1alpha1) to stdout
  status --name N [--namespace NS] [--context CTX]
                                        TestRun stage + runner pod exit codes

Exit codes
  lint     0 no errors, 1 error-severity findings, 64 usage
  summary  0 thresholds pass, 1 a threshold failed, 2 indeterminate (no threshold data)
  compare  0 no regression, 1 regression
  status   0 pass, 1 fail (a pod exited non-zero, e.g. 99 = thresholds failed),
           3 still running, 4 stage=error, 5 indeterminate (no pods — cleanup: post?),
           2 kubectl missing / call failed
  any      64 usage, 66 unreadable input
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

EXIT_USAGE = 64
EXIT_NOINPUT = 66

# --------------------------------------------------------------------------- lint

_LINT_RULES = [
    # (id, severity, regex, message)
    ("v2-removed-executor", "error", re.compile(r"""executor\s*:\s*['"]externally-controlled['"]"""),
     "The externally-controlled executor was removed in k6 v2.0.0 — use ramping-vus / ramping-arrival-rate."),
    ("experimental-import", "warn", re.compile(r"""from\s+['"]k6/experimental/[^'"]+['"]"""),
     "k6/experimental/* modules graduate or disappear between releases — prefer the stable module (e.g. k6/browser, k6/websockets)."),
    ("hardcoded-secret", "error", re.compile(
        r"""(?i)\b(password|passwd|secret|api[_-]?key|token|authorization)\b\s*[:=]\s*['"`](?!\s*\$\{)[^'"`\s]{6,}['"`]"""),
     "Looks like a hardcoded credential — read it from k6/secrets or __ENV fed by a Kubernetes Secret."),
    ("bearer-literal", "error", re.compile(r"""['"`]Bearer\s+[A-Za-z0-9._\-]{16,}['"`]"""),
     "Literal bearer token in the script — inject it at runtime."),
    ("legacy-cli-in-script", "warn", re.compile(r"""--no-summary|k6\s+login\b|k6\s+cloud\s+(?!run\b|upload\b|login\b)[\w./-]+\.(?:js|ts)"""),
     "Mentions a CLI form removed in k6 v2 (--no-summary → --summary-mode=disabled; `k6 cloud script.js` → `k6 cloud run`)."),
]

_HTTP_TEMPLATE_URL = re.compile(r"""http\.(?:get|post|put|patch|del|head|options|request)\s*\(\s*(?:['"][A-Z]+['"]\s*,\s*)?`[^`]*\$\{""")
_NAME_TAG = re.compile(r"""\bname\s*:""")


def _strip_comments(src: str) -> str:
    src = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), src, flags=re.S)
    out, i, quote = [], 0, None
    while i < len(src):
        c = src[i]
        if quote:
            out.append(c)
            if c == "\\" and i + 1 < len(src):
                out.append(src[i + 1]); i += 2; continue
            if c == quote:
                quote = None
        elif c in "'\"`":
            quote = c; out.append(c)
        elif c == "/" and src[i + 1:i + 2] == "/":
            while i < len(src) and src[i] != "\n":
                i += 1
            continue
        else:
            out.append(c)
        i += 1
    return "".join(out)


_DEFAULT_FN = re.compile(
    r"export\s+default\s+(?:async\s+)?(?:function\b[^{]*|\([^)]*\)\s*=>\s*|[A-Za-z_$][\w$]*\s*=>\s*)\{")
# Any function body (declaration, expression or block arrow). Code inside one is NOT init context.
_ANY_FN = re.compile(r"(?:\bfunction\b[^{;]*|=>\s*)\{")


def _brace_span(src: str, open_idx: int) -> int:
    depth, i = 0, open_idx
    while i < len(src):
        if src[i] == "{":
            depth += 1
        elif src[i] == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return len(src)


def _default_fn_span(src: str) -> tuple[int, int] | None:
    m = _DEFAULT_FN.search(src)
    if not m:
        return None
    return m.start(), _brace_span(src, m.end() - 1)


def _function_spans(src: str) -> list[tuple[int, int]]:
    return [(m.start(), _brace_span(src, m.end() - 1)) for m in _ANY_FN.finditer(src)]



def lint_script(path: Path) -> dict:
    raw = path.read_text(encoding="utf-8", errors="replace")
    src = _strip_comments(raw)
    findings: list[dict] = []

    def add(rule, sev, msg, line=None):
        findings.append({"rule": rule, "severity": sev, "line": line, "message": msg})

    for lineno, line in enumerate(src.splitlines(), 1):
        for rid, sev, rx, msg in _LINT_RULES:
            if rx.search(line):
                add(rid, sev, msg, lineno)
        if _HTTP_TEMPLATE_URL.search(line) and not _NAME_TAG.search(line):
            add("dynamic-url-untagged", "warn",
                "Template-literal URL without a `tags: { name: ... }` — every distinct URL becomes its own "
                "time series (high cardinality, useless per-endpoint stats).", lineno)

    if not re.search(r"export\s+(?:const|let|var)\s+options\b", src):
        add("no-options", "warn", "No exported `options` — load shape and thresholds live only on the CLI.")
    if not re.search(r"\bthresholds\s*:", src):
        add("no-thresholds", "error",
            "No `thresholds` — the test cannot fail, so it is a demo, not a gate. Encode the SLOs "
            "(e.g. http_req_failed: ['rate<0.01'], http_req_duration: ['p(95)<500']).")

    for m in re.finditer(r"\bopen\s*\(", src):
        if any(a <= m.start() <= b for a, b in _function_spans(src)):
            add("open-outside-init", "error",
                "open() inside a function (default, setup, teardown or a scenario exec) — open() only "
                "works in the init context; load data at top level (SharedArray).",
                src[: m.start()].count("\n") + 1)

    span = _default_fn_span(src)
    executors = re.findall(r"""executor\s*:\s*['"]([a-z-]+)['"]""", src)
    # Closed model = VU-driven executors (or none declared, i.e. the default shared-iterations-like run).
    closed_model = not executors or any("arrival-rate" not in e for e in executors)
    if span:
        body = src[span[0]:span[1]]
        if closed_model and not re.search(r"\bsleep\s*\(", body) and "k6/browser" not in src:
            add("no-think-time", "warn",
                "Closed-model iteration without sleep() — each VU hammers in a tight loop; add think time "
                "or switch to an arrival-rate executor.")
    elif "export default" not in src and not re.search(r"\bexec\s*:", src):
        add("no-default-fn", "error", "No `export default function` and no scenario `exec` — k6 has nothing to run.")

    errors = sum(1 for f in findings if f["severity"] == "error")
    return {"script": str(path), "errors": errors,
            "warnings": sum(1 for f in findings if f["severity"] == "warn"),
            "findings": findings, "verdict": "fail" if errors else "pass"}

# ------------------------------------------------------------------------ summary

_KEY_METRICS = ["http_req_duration", "http_req_failed", "http_reqs", "checks", "iterations",
                "dropped_iterations", "iteration_duration", "vus_max", "data_received", "data_sent"]


def _load_json(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise SystemExit(_die(f"cannot read JSON from {path}: {exc}", EXIT_NOINPUT))
    if not isinstance(data, dict) or not isinstance(data.get("metrics"), dict):
        raise SystemExit(_die(f"{path}: no top-level `metrics` object — expected handleSummary "
                              "JSON.stringify(data) output", EXIT_NOINPUT))
    return data


def _values(metric: dict) -> dict:
    # handleSummary: {type, contains, values:{...}, thresholds:{expr:{ok}}}
    # legacy --summary-export: values flattened at the top level
    v = metric.get("values")
    if isinstance(v, dict):
        return v
    return {k: val for k, val in metric.items() if isinstance(val, (int, float)) and not isinstance(val, bool)}


def summarize(data: dict) -> dict:
    metrics = data["metrics"]
    key = {}
    for name in _KEY_METRICS:
        if name in metrics:
            key[name] = _values(metrics[name])

    thresholds, legacy = [], False
    for name, m in sorted(metrics.items()):
        th = m.get("thresholds") if isinstance(m, dict) else None
        if not isinstance(th, dict):
            continue
        for expr, res in th.items():
            if isinstance(res, dict) and "ok" in res:
                thresholds.append({"metric": name, "threshold": expr, "ok": bool(res["ok"])})
            elif isinstance(res, bool):
                legacy = True
                thresholds.append({"metric": name, "threshold": expr, "raw": res, "ok": None})

    warnings = []
    dropped = key.get("dropped_iterations", {}).get("count", 0)
    if dropped:
        warnings.append(f"dropped_iterations={dropped}: the arrival-rate executor ran out of VUs — the "
                        "target rate was NOT achieved; raise preAllocatedVUs/maxVUs or add runners.")
    failed = key.get("http_req_failed", {}).get("rate")
    if failed is not None and failed > 0.01:
        warnings.append(f"http_req_failed rate {failed:.2%} > 1% — check status codes / expected statuses.")
    checks = key.get("checks", {}).get("rate")
    if checks is not None and checks < 0.99:
        warnings.append(f"checks pass rate {checks:.2%} < 99% — functional failures under load.")
    if legacy:
        warnings.append("Legacy --summary-export threshold booleans found; their pass/fail meaning is not "
                        "asserted here — re-run with handleSummary (JSON.stringify(data)).")

    decided = [t for t in thresholds if t["ok"] is not None]
    if any(t["ok"] is False for t in decided):
        verdict = "fail"
    elif decided:
        verdict = "pass"
    else:
        verdict = "indeterminate"
    return {"verdict": verdict, "thresholds": thresholds,
            "failed_thresholds": [t for t in decided if not t["ok"]],
            "key_metrics": key, "warnings": warnings}

# ------------------------------------------------------------------------ compare

_TREND_STATS = ["avg", "med", "p(90)", "p(95)", "p(99)"]
_LOWER_IS_WORSE_RATES = {"checks"}


def compare(base: dict, cand: dict, tol_pct: float = 10.0, rate_tol_pp: float = 1.0) -> dict:
    rows, regressions = [], []
    bm, cm = base["metrics"], cand["metrics"]
    # k6 omits dropped_iterations when it is zero — treat a missing side as count 0.
    if "dropped_iterations" in bm or "dropped_iterations" in cm:
        empty = {"type": "counter", "values": {"count": 0, "rate": 0}}
        bm = {**bm, "dropped_iterations": bm.get("dropped_iterations", empty)}
        cm = {**cm, "dropped_iterations": cm.get("dropped_iterations", empty)}
    for name in sorted(set(bm) & set(cm)):
        b, c = _values(bm[name]), _values(cm[name])
        mtype = (bm[name].get("type") or cm[name].get("type") or "").lower()
        if mtype == "trend" or any(s in b for s in _TREND_STATS):
            for stat in _TREND_STATS:
                if stat in b and stat in c and isinstance(b[stat], (int, float)) and b[stat] > 0:
                    delta = (c[stat] - b[stat]) / b[stat] * 100
                    row = {"metric": name, "stat": stat, "baseline": b[stat], "candidate": c[stat],
                           "delta_pct": round(delta, 2)}
                    rows.append(row)
                    if delta > tol_pct and stat in ("p(95)", "p(99)", "avg"):
                        regressions.append(row)
        elif "rate" in b and "rate" in c and mtype in ("rate", ""):
            dpp = (c["rate"] - b["rate"]) * 100
            row = {"metric": name, "stat": "rate", "baseline": b["rate"], "candidate": c["rate"],
                   "delta_pp": round(dpp, 3)}
            rows.append(row)
            worse = -dpp if name in _LOWER_IS_WORSE_RATES else dpp
            if worse > rate_tol_pp:
                regressions.append(row)
        elif name in ("http_reqs", "iterations") and "rate" in b and "rate" in c and b["rate"] > 0:
            delta = (c["rate"] - b["rate"]) / b["rate"] * 100
            row = {"metric": name, "stat": "rate/s", "baseline": b["rate"], "candidate": c["rate"],
                   "delta_pct": round(delta, 2)}
            rows.append(row)
            if -delta > tol_pct:
                regressions.append(row)
        elif name == "dropped_iterations":
            row = {"metric": name, "stat": "count", "baseline": b.get("count", 0),
                   "candidate": c.get("count", 0)}
            rows.append(row)
            if row["candidate"] > row["baseline"]:
                regressions.append(row)
    return {"tolerance_pct": tol_pct, "rate_tolerance_pp": rate_tol_pp,
            "verdict": "regression" if regressions else "ok",
            "regressions": regressions, "comparisons": rows}

# ----------------------------------------------------------------- render-testrun

_DNS1123 = re.compile(r"^[a-z0-9]([-a-z0-9]*[a-z0-9])?$")


def _yaml_str(s: str) -> str:
    return json.dumps(s)  # JSON strings are valid YAML scalars


def render_testrun(name: str, configmap: str, file: str, namespace: str | None = None,
                   parallelism: int = 1, image: str | None = None, arguments: str | None = None,
                   separate: bool = False, cleanup: bool = True) -> str:
    for label, val in (("name", name), ("configmap", configmap)):
        if not _DNS1123.match(val) or len(val) > 63:
            raise ValueError(f"--{label} must be a DNS-1123 label (lowercase, digits, '-'), got {val!r}")
    if namespace and not _DNS1123.match(namespace):
        raise ValueError(f"--namespace must be a DNS-1123 label, got {namespace!r}")
    if parallelism < 1:
        raise ValueError("--parallelism must be >= 1")
    if any(ch in file for ch in "\n\r\0") or file.startswith("/"):
        raise ValueError("--file is the key inside the ConfigMap (e.g. test.js or archive.tar)")
    out = ["apiVersion: k6.io/v1alpha1", "kind: TestRun", "metadata:", f"  name: {name}"]
    if namespace:
        out.append(f"  namespace: {namespace}")
    out += ["spec:",
            f"  parallelism: {parallelism}   # splits the load across runners — it does NOT multiply it",
            "  script:", "    configMap:", f"      name: {configmap}", f"      file: {_yaml_str(file)}"]
    if arguments:
        out.append(f"  arguments: {_yaml_str(arguments)}")
    if separate:
        out.append("  separate: true   # one runner pod per node (anti-affinity)")
    if cleanup:
        out.append("  cleanup: post   # deletes pods after the run — collect exit codes/logs first in CI")
    else:
        out.append("  # cleanup omitted: runner pods are kept so CI can read exit codes and logs")
    out += ["  runner:",
            f"    image: {_yaml_str(image or 'grafana/k6:2.4.0')}   # pin — docs and code disagree on the default",
            "    resources:", "      requests: {cpu: \"1\", memory: 1Gi}", "      limits: {cpu: \"2\", memory: 2Gi}"]
    return "\n".join(out) + "\n"

# ------------------------------------------------------------------------- status

def _kubectl(args: list[str], context: str | None) -> dict:
    cmd = ["kubectl"] + (["--context", context] if context else []) + args + ["-o", "json"]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or f"kubectl exited {proc.returncode}")
    return json.loads(proc.stdout)


def testrun_status(name: str, namespace: str = "default", context: str | None = None) -> dict:
    if not shutil.which("kubectl"):
        return {"verdict": "unavailable", "exit": 2, "error": "kubectl not on PATH"}
    try:
        tr = _kubectl(["get", "testruns.k6.io", name, "-n", namespace], context)
    except (RuntimeError, ValueError, subprocess.TimeoutExpired) as exc:
        return {"verdict": "unavailable", "exit": 2, "error": str(exc)}
    stage = (tr.get("status") or {}).get("stage", "")
    try:
        pods = _kubectl(["get", "pods", "-n", namespace, "-l", f"k6_cr={name}"], context).get("items", [])
    except (RuntimeError, ValueError, subprocess.TimeoutExpired) as exc:
        return {"testrun": name, "namespace": namespace, "stage": stage, "verdict": "unavailable",
                "exit": 2, "error": f"could not list pods -l k6_cr={name}: {exc}"}
    pod_rows = []
    for p in pods:
        pname = p["metadata"]["name"]
        # initializer / starter pods share the k6_cr label; only runner pods (<name>-<i>-xxxxx) carry
        # the k6 run exit code that encodes the threshold result.
        role = ("initializer" if pname.startswith(f"{name}-initializer")
                else "starter" if pname.startswith(f"{name}-starter") else "runner")
        for cs in (p.get("status") or {}).get("containerStatuses") or []:
            term = (cs.get("state") or {}).get("terminated")
            pod_rows.append({"pod": pname, "role": role, "container": cs.get("name"),
                             "phase": (p.get("status") or {}).get("phase"),
                             "exitCode": term.get("exitCode") if term else None,
                             "reason": term.get("reason") if term else None})
    nonzero = [r for r in pod_rows if r["exitCode"] not in (None, 0)]
    if stage == "error":
        verdict, code = "error", 4
    elif stage != "finished":
        verdict, code = "running", 3
    elif nonzero:
        verdict, code = "fail", 1
    elif not any(r["role"] == "runner" and r["exitCode"] is not None for r in pod_rows):
        verdict, code = "indeterminate", 5
    else:
        verdict, code = "pass", 0
    notes = []
    if any(r["exitCode"] == 99 for r in nonzero):
        notes.append("exit 99 = thresholds failed (ThresholdsHaveFailed).")
    if code == 5:
        notes.append("Stage finished but no runner pods remain — `cleanup: post` deleted them; the "
                     "threshold result is unknowable. Drop cleanup in CI or collect exit codes first.")
    return {"testrun": name, "namespace": namespace, "stage": stage, "verdict": verdict,
            "exit": code, "pods": pod_rows, "notes": notes}

# --------------------------------------------------------------------------- CLI

def _die(msg: str, code: int) -> int:
    print(f"k6_guard: {msg}", file=sys.stderr)
    return code


def _emit(obj) -> None:
    print(json.dumps(obj, indent=2))


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="k6_guard", description="Read-only k6 / k6-operator helpers.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("lint"); p.add_argument("script")
    p = sub.add_parser("summary"); p.add_argument("summary_json")
    p = sub.add_parser("compare"); p.add_argument("baseline"); p.add_argument("candidate")
    p.add_argument("--tolerance", type=float, default=10.0, help="trend regression threshold, percent")
    p.add_argument("--rate-tolerance", type=float, default=1.0, help="rate regression threshold, percentage points")
    p = sub.add_parser("render-testrun")
    p.add_argument("--name", required=True); p.add_argument("--configmap", required=True)
    p.add_argument("--file", required=True); p.add_argument("--namespace")
    p.add_argument("--parallelism", type=int, default=1); p.add_argument("--image")
    p.add_argument("--arguments"); p.add_argument("--separate", action="store_true")
    p.add_argument("--no-cleanup", action="store_true")
    p = sub.add_parser("status")
    p.add_argument("--name", required=True); p.add_argument("--namespace", default="default")
    p.add_argument("--context")
    try:
        a = ap.parse_args(argv)
    except SystemExit as exc:
        return EXIT_USAGE if exc.code else 0

    if a.cmd == "lint":
        path = Path(a.script)
        if not path.is_file():
            return _die(f"no such file: {path}", EXIT_NOINPUT)
        res = lint_script(path); _emit(res)
        return 1 if res["errors"] else 0
    if a.cmd == "summary":
        res = summarize(_load_json(Path(a.summary_json))); _emit(res)
        return {"pass": 0, "fail": 1}.get(res["verdict"], 2)
    if a.cmd == "compare":
        res = compare(_load_json(Path(a.baseline)), _load_json(Path(a.candidate)),
                      a.tolerance, a.rate_tolerance); _emit(res)
        return 1 if res["regressions"] else 0
    if a.cmd == "render-testrun":
        try:
            sys.stdout.write(render_testrun(a.name, a.configmap, a.file, a.namespace, a.parallelism,
                                            a.image, a.arguments, a.separate, not a.no_cleanup))
        except ValueError as exc:
            return _die(str(exc), EXIT_USAGE)
        return 0
    if a.cmd == "status":
        res = testrun_status(a.name, a.namespace, a.context); _emit(res)
        return res["exit"]
    return EXIT_USAGE


if __name__ == "__main__":
    sys.exit(main())
