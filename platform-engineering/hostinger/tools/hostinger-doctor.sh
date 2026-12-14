#!/usr/bin/env bash
# hostinger-doctor.sh — READ-ONLY health check for the Hostinger CLI and its credentials.
#
# Checks:
#   1. `hostinger` on PATH, and `hostinger version` vs the pinned 9.5.1 (warn if it differs).
#   2. Credential sources — presence only, values are never read into output. CLI credentials:
#      HOSTINGER_API_TOKEN, legacy HAPI_API_TOKEN (warn), `api_token` key in ~/.hostinger.yaml or
#      legacy ~/.hapi.yaml, OAuth file ~/.config/hostinger/api-cli/credentials.json. `API_TOKEN`
#      is read by the Hostinger MCP server, not the CLI: warned about, never counted.
#   3. ~/.hostinger.yaml / ~/.hapi.yaml / OAuth file permissions (warn if group/other can read).
#   4. `hostinger auth status` — ONLY when a static token is configured or the OAuth file has an
#      unexpired expiry field, ONLY under the timeout (whole process group killed), output reduced
#      to its labels (`Label: [redacted]`). With no usable credential v9.5.1 API commands can block
#      waiting for a browser sign-in, so no API command is ever run here.
# Nothing is written outside a private temp file, no API request is made by this script itself.
#
# Usage: hostinger-doctor.sh [-h|--help]
#   HOSTINGER_DOCTOR_TIMEOUT  seconds for each CLI call, integer 1-300 (default 15)
#
# Exit: 0 ok · 2 CLI missing · 3 no credentials · 4 warnings · 64 usage
set -euo pipefail

PIN="9.5.1"
TIMEOUT_S="${HOSTINGER_DOCTOR_TIMEOUT:-15}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "hostinger-doctor: unknown argument: $1" >&2; echo "usage: $0 [-h|--help]" >&2; exit 64 ;;
  esac
done
case "$TIMEOUT_S" in ''|*[!0-9]*) echo "hostinger-doctor: HOSTINGER_DOCTOR_TIMEOUT must be an integer 1-300" >&2; exit 64 ;; esac
if [[ ${#TIMEOUT_S} -gt 3 ]] || (( 10#$TIMEOUT_S < 1 || 10#$TIMEOUT_S > 300 )); then
  echo "hostinger-doctor: HOSTINGER_DOCTOR_TIMEOUT must be an integer 1-300 (0 would disable the timeout)" >&2; exit 64
fi
TIMEOUT_S=$((10#$TIMEOUT_S))

warn=0; cli_missing=0; have_cred=0; can_call=0
ok()   { printf '  ok    %s\n' "$1"; }
wrn()  { warn=$((warn + 1)); printf '  WARN  %s\n' "$1"; }
info() { printf '  info  %s\n' "$1"; }

# run_timeout SECONDS CMD... — portable. GNU timeout / gtimeout signal the whole process group
# (-k: KILL 2 s after TERM). Fallback: the command runs in its own process group (perl setpgrp)
# with output in a private temp file, and the watcher kills the group, so no grandchild can
# outlive the timeout or hold the caller's pipe open.
run_timeout() {
  local secs="$1"; shift
  if command -v timeout >/dev/null 2>&1; then timeout -k 2 "$secs" "$@"; return $?; fi
  if command -v gtimeout >/dev/null 2>&1; then gtimeout -k 2 "$secs" "$@"; return $?; fi
  local out rc=0 pid watcher
  out="$(mktemp "${TMPDIR:-/tmp}/hostinger-doctor.XXXXXX")"
  if command -v perl >/dev/null 2>&1; then
    perl -e 'setpgrp(0, 0) or die "setpgrp\n"; exec { $ARGV[0] } @ARGV or die "exec\n"' "$@" >"$out" 2>&1 </dev/null &
  else
    "$@" >"$out" 2>&1 </dev/null &
  fi
  pid=$!
  ( sleep "$secs"
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
    sleep 2
    kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null ) >/dev/null 2>&1 &
  watcher=$!
  wait "$pid" 2>/dev/null || rc=$?
  kill "$watcher" 2>/dev/null || true
  wait "$watcher" 2>/dev/null || true
  kill -KILL -- "-$pid" 2>/dev/null || true  # reap any grandchild left in the group
  cat "$out"; rm -f "$out"
  [[ $rc -eq 143 || $rc -eq 137 ]] && rc=124
  return "$rc"
}

# redact_labels: keep only the label of each line (`Label: [redacted]`) — no value is ever printed.
redact_labels() { awk '{ i = index($0, ":"); if (i) print substr($0, 1, i - 1) ": [redacted]"; else print $1 " [redacted]" }'; }

# oauth_unexpired FILE — exit 0 only if the OAuth file has an expiry field in the future
# (1 expired, 2 unknown). Reads expiry keys only; prints nothing.
oauth_unexpired() {
  command -v python3 >/dev/null 2>&1 || return 2
  python3 -I - "$1" <<'PY' >/dev/null 2>&1
import json, sys, time
from datetime import datetime
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(2)
found = []
def walk(n):
    if isinstance(n, dict):
        for k, v in n.items():
            if str(k).lower() in ("expiry", "expires_at", "expiresat", "expires", "expiration"):
                found.append(v)
            walk(v)
    elif isinstance(n, list):
        for v in n:
            walk(v)
walk(d)
now = time.time()
for v in found:
    try:
        t = float(v) / (1000 if float(v) > 1e11 else 1)
    except (TypeError, ValueError):
        try:
            t = datetime.fromisoformat(str(v).replace("Z", "+00:00")[:32]).timestamp()
        except ValueError:
            continue
    if t > now:
        sys.exit(0)
sys.exit(1 if found else 2)
PY
}

file_mode() { # GNU stat first (BSD stat rejects -c); BSD `stat -f %Lp` otherwise
  local m
  m="$(stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || true)"
  case "$m" in ''|*[!0-7]*) echo "?" ;; *) echo "$m" ;; esac
}
check_perm() { # path
  local m; m="$(file_mode "$1")"
  if [[ "$m" == "?" ]]; then wrn "$1: cannot read mode"; return; fi
  if (( (8#$m & 077) != 0 )); then wrn "$1 mode $m is group/other accessible — chmod 600 $1"
  else ok "$1 mode $m"; fi
}

echo "== CLI"
if command -v hostinger >/dev/null 2>&1; then
  ok "hostinger found at $(command -v hostinger)"
  set +e; ver="$(run_timeout "$TIMEOUT_S" hostinger version </dev/null 2>&1 | head -n 3)"; vrc=$?; set -e
  ver_num="$(printf '%s\n' "$ver" | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
  if [[ -z "$ver_num" ]]; then wrn "could not read version (rc=$vrc)"
  elif [[ "$ver_num" == "$PIN" ]]; then ok "version $ver_num (pinned $PIN)"
  else wrn "version $ver_num differs from pinned $PIN — re-check SKILL.md commands"; fi
else
  cli_missing=1
  printf '  FAIL  hostinger not on PATH (brew install hostinger/tap/hostinger, or install.sh)\n'
  if command -v hapi >/dev/null 2>&1; then wrn "legacy \`hapi\` found — the CLI is now \`hostinger\`"; fi
fi

echo "== Credentials (names only, never values)"
if [[ -n "${HOSTINGER_API_TOKEN:-}" ]]; then ok "HOSTINGER_API_TOKEN is set"; have_cred=1; can_call=1
else info "HOSTINGER_API_TOKEN not set"; fi
if [[ -n "${HAPI_API_TOKEN:-}" ]]; then
  wrn "legacy HAPI_API_TOKEN is set (still read by the CLI) — rename it to HOSTINGER_API_TOKEN"; have_cred=1; can_call=1
fi
if [[ -n "${API_TOKEN:-}" ]]; then
  wrn "API_TOKEN is set — the Hostinger MCP server reads it, the CLI does not (not counted as a CLI credential)"
fi
cfg="$HOME/.hostinger.yaml"
if [[ -f "$cfg" ]]; then
  check_perm "$cfg"
  if grep -Eq '^[[:space:]]*api_token[[:space:]]*:[[:space:]]*[^[:space:]#]' "$cfg" 2>/dev/null; then
    wrn "$cfg has an api_token key (plaintext on disk — prefer env via a secret manager)"; have_cred=1; can_call=1
  else ok "$cfg present, no api_token key"; fi
else info "$cfg absent"; fi
legacy="$HOME/.hapi.yaml"
if [[ -f "$legacy" ]]; then
  check_perm "$legacy"
  wrn "$legacy present (legacy hapi config; auto-migrated by the CLI)"
  if grep -Eq '^[[:space:]]*api_token[[:space:]]*:[[:space:]]*[^[:space:]#]' "$legacy" 2>/dev/null; then
    wrn "$legacy has an api_token key (plaintext on disk)"; have_cred=1; can_call=1
  fi
fi
oauth="$HOME/.config/hostinger/api-cli/credentials.json"
if [[ -f "$oauth" ]]; then
  check_perm "$oauth"
  set +e; oauth_unexpired "$oauth"; orc=$?; set -e
  case $orc in
    0) ok "OAuth sign-in present and unexpired ($oauth)"; have_cred=1; can_call=1 ;;
    1) wrn "OAuth sign-in in $oauth has expired — run \`hostinger auth login\` interactively" ;;
    *) wrn "OAuth file $oauth present but its expiry is unknown — not counted (run \`hostinger auth status\` yourself)" ;;
  esac
else info "OAuth credentials file absent"; fi

echo "== Auth status"
if [[ $cli_missing -eq 1 ]]; then
  info "skipped (CLI missing)"
elif [[ $have_cred -eq 0 || $can_call -eq 0 ]]; then
  printf '  FAIL  no credential detected — skipping every CLI call that could block on browser sign-in\n'
  info "set HOSTINGER_API_TOKEN (e.g. via op run) or run \`hostinger auth login\` interactively"
else
  set +e
  st="$(HOSTINGER_NO_INPUT=1 run_timeout "$TIMEOUT_S" hostinger auth status </dev/null 2>&1)"; src=$?
  set -e
  if [[ $src -eq 124 ]]; then wrn "hostinger auth status timed out after ${TIMEOUT_S}s"
  else
    printf '%s\n' "$st" | grep -Ei '^(API token|OAuth|Source|Account|Signed|Logged|Config)' | redact_labels | sed 's/^/  info  /' || true
    [[ $src -eq 0 ]] && ok "auth status rc=0" || wrn "auth status rc=$src"
  fi
fi

echo "== Summary"
if [[ $cli_missing -eq 1 ]]; then echo "  CLI missing"; exit 2; fi
if [[ $have_cred -eq 0 ]]; then echo "  no credentials"; exit 3; fi
if [[ $warn -gt 0 ]]; then echo "  $warn warning(s)"; exit 4; fi
echo "  all checks passed"; exit 0
