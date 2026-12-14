#!/usr/bin/env bash
# hostinger-api-probe.sh — READ-ONLY GET probes against the Hostinger REST API.
#
# Sends GET requests (only GET — any other method is refused) to a fixed allow-list of list
# endpoints and prints, per endpoint: HTTP status, item count (if the body is JSON) and the
# rate-limit headers (RateLimit*, X-RateLimit-*, Retry-After). Response bodies are never printed.
# The token is read ONLY from env HOSTINGER_API_TOKEN and handed to curl on stdin (--config -),
# so it never appears in argv / ps output and is never printed. Stops at the first 429.
#
# Usage: hostinger-api-probe.sh [--endpoint NAME]... [--path /api/...] [--allow-custom-path]
#                               [--max-time SECS] [--method GET] [--list] [-h|--help]
#   (no selector)     probe the default allow-listed endpoints (one request each; 90 req/min budget)
#   --endpoint NAME   probe one allow-listed endpoint (repeatable; see --list)
#   --path P          probe an extra GET path matching ^/api/[a-z0-9/_.-]+$ that is one of the
#                     --list paths or sits under one, or under /api/dns/v1/zones/ or
#                     /api/dns/v1/snapshots/ (e.g. /api/dns/v1/zones/example.com); `..`, `//`, `{x}`
#                     and secret-returning paths (auth-code, credentials, jwt-token, files/content,
#                     reveal) are always refused
#   --allow-custom-path  also accept --path values outside that prefix allow-list (still GET-only,
#                     still syntax- and secret-checked)
#   --method M        only GET is accepted (anything else exits 64)
#   --max-time SECS   curl --max-time per request, integer 1-300 (default 20)
#   HOSTINGER_API_URL base URL (default https://developers.hostinger.com; must be https://)
# curl runs with -q (ignores ~/.curlrc), --proto/--proto-redir =https and --max-redirs 0; on a
# curl error only the exit code is printed (never curl's stderr). API error messages are reduced
# to printable characters and 200 bytes.
#
# Exit: 0 all probes 2xx · 1 a probe failed (non-2xx / curl error) · 3 HOSTINGER_API_TOKEN unset
#       · 5 rate limited (429, Retry-After printed) · 64 usage
set -euo pipefail

ENDPOINTS="vps-vms=/api/vps/v1/virtual-machines
vps-data-centers=/api/vps/v1/data-centers
vps-templates=/api/vps/v1/templates
vps-public-keys=/api/vps/v1/public-keys
vps-firewalls=/api/vps/v1/firewall
domains=/api/domains/v1/portfolio
subscriptions=/api/billing/v1/subscriptions
payment-methods=/api/billing/v1/payment-methods
catalog=/api/billing/v1/catalog
websites=/api/hosting/v1/websites
hosting-datacenters=/api/hosting/v1/datacenters"
DEFAULT_SET="vps-vms vps-data-centers domains subscriptions websites"
SECRET_RE='(auth-code|authorization-code|credentials|jwt-token|files/content|reveal)'
EXTRA_PREFIXES="/api/dns/v1/zones/ /api/dns/v1/snapshots/"

usage() { sed -n '2,29p' "$0"; }
die64() { echo "hostinger-api-probe: $1" >&2; exit 64; }

sel=(); paths=(); max_time=20; allow_custom=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --list) printf '%s\n' "$ENDPOINTS" | sed 's/=/  /'; exit 0 ;;
    --endpoint) [[ $# -ge 2 ]] || die64 "--endpoint needs a value"; sel+=("$2"); shift 2 ;;
    --path) [[ $# -ge 2 ]] || die64 "--path needs a value"; paths+=("$2"); shift 2 ;;
    --allow-custom-path) allow_custom=1; shift ;;
    --method|-X) [[ $# -ge 2 ]] || die64 "--method needs a value"
      [[ "$2" == "GET" || "$2" == "get" ]] || die64 "refusing method '$2': this probe is GET-only"; shift 2 ;;
    --max-time) [[ $# -ge 2 ]] || die64 "--max-time needs a value"
      case "$2" in ''|*[!0-9]*) die64 "--max-time must be an integer 1-300" ;; esac
      if [[ ${#2} -gt 3 ]] || (( 10#$2 < 1 || 10#$2 > 300 )); then die64 "--max-time must be an integer 1-300"; fi
      max_time=$((10#$2)); shift 2 ;;
    *) die64 "unknown argument: $1 (see --help)" ;;
  esac
done

base="${HOSTINGER_API_URL:-https://developers.hostinger.com}"
base="${base%/}"
[[ "$base" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || die64 "HOSTINGER_API_URL must be https://host[:port] with no path"

targets=()
lookup() { printf '%s\n' "$ENDPOINTS" | sed -n "s|^$1=||p"; }
if [[ ${#sel[@]} -eq 0 && ${#paths[@]} -eq 0 ]]; then
  for n in $DEFAULT_SET; do targets+=("$n=$(lookup "$n")"); done
fi
for n in ${sel[@]+"${sel[@]}"}; do
  [[ "$n" =~ ^[a-z-]+$ ]] || die64 "bad endpoint name: $n"
  p="$(lookup "$n")"; [[ -n "$p" ]] || die64 "unknown endpoint '$n' (see --list)"
  targets+=("$n=$p")
done
allowed_prefix() { # path -> 0 if it is a --list path, sits under one, or under an extra prefix
  local e ep
  while IFS= read -r e; do
    ep="${e#*=}"
    [[ "$1" == "$ep" || "$1" == "$ep/"* ]] && return 0
  done <<EOF_EP
$ENDPOINTS
EOF_EP
  for ep in $EXTRA_PREFIXES; do [[ "$1" == "$ep"?* ]] && return 0; done
  return 1
}
for p in ${paths[@]+"${paths[@]}"}; do
  if [[ "$p" == *"{"* || "$p" == *"}"* ]]; then die64 "path has an unfilled {placeholder}: pass a concrete --path"; fi
  [[ "$p" =~ ^/api/[a-z0-9/_.-]+$ ]] || die64 "path does not match ^/api/[a-z0-9/_.-]+\$ (value not shown)"
  [[ "$p" != *"//"* && "$p" != *".."* ]] || die64 "path contains // or .."
  if [[ "$p" =~ $SECRET_RE ]]; then die64 "path '$p' returns a secret — refused"; fi
  if [[ $allow_custom -eq 0 ]] && ! allowed_prefix "$p"; then
    die64 "path '$p' is outside the prefix allow-list (see --list; pass --allow-custom-path to override)"
  fi
  targets+=("custom=$p")
done
for t in "${targets[@]}"; do
  if [[ "${t#*=}" == *"{"* ]]; then die64 "'${t#*=}' has an unfilled {placeholder}: pass a concrete --path"; fi
done

# Token checks happen after argument parsing so --help / --list work without one.
if [[ -z "${HOSTINGER_API_TOKEN:-}" ]]; then
  echo "hostinger-api-probe: HOSTINGER_API_TOKEN is not set — nothing probed (use e.g. op run)" >&2
  exit 3
fi
case "$HOSTINGER_API_TOKEN" in *[!A-Za-z0-9._~+/=-]*) die64 "HOSTINGER_API_TOKEN has unexpected characters (value not shown)" ;; esac
command -v curl >/dev/null 2>&1 || { echo "hostinger-api-probe: curl not found" >&2; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/hostinger-probe.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

count_items() { # body-file -> count or "n/a"
  if command -v jq >/dev/null 2>&1; then
    jq -r 'if type=="array" then length elif (type=="object" and (.data|type)=="array") then (.data|length) else "n/a" end' "$1" 2>/dev/null || echo "n/a"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I -c 'import json,sys
try:
    d=json.load(open(sys.argv[1]))
except Exception:
    print("n/a"); sys.exit()
if isinstance(d,dict) and isinstance(d.get("data"),list): d=d["data"]
print(len(d) if isinstance(d,list) else "n/a")' "$1"
  else echo "n/a"; fi
}
err_message() { # body-file -> "message (correlation_id X)" for non-2xx; API error shape {message, correlation_id}
  if command -v jq >/dev/null 2>&1; then
    jq -r 'select(type=="object") | "\(.message // "-" | tostring) (correlation_id \(.correlation_id // "-" | tostring))"' "$1" 2>/dev/null |
      LC_ALL=C tr -cd '[:print:]' | head -c 200 || true
  fi
}

rc=0
for t in "${targets[@]}"; do
  name="${t%%=*}"; path="${t#*=}"
  hdr="$TMP/h"; body="$TMP/b"; : > "$hdr"; : > "$body"
  set +e
  code="$(printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/json"\n' "$HOSTINGER_API_TOKEN" |
    curl -q --config - --silent --get --globoff --proto '=https' --proto-redir '=https' --max-redirs 0 \
      --max-time "$max_time" --dump-header "$hdr" --output "$body" --write-out '%{http_code}' \
      "$base$path" 2>/dev/null)"
  crc=$?
  set -e
  if [[ $crc -ne 0 ]]; then
    printf '%-20s GET %-36s curl error %s (see `man curl` EXIT CODES; curl stderr is not shown)\n' "$name" "$path" "$crc"
    rc=1; continue
  fi
  limits="$(tr -d '\r' < "$hdr" | grep -Ei '^(ratelimit[a-z-]*|x-ratelimit-[a-z-]+|retry-after):' | tr '\n' ' ' || true)"
  case "$code" in
    2??) printf '%-20s GET %-36s %s items=%s %s\n' "$name" "$path" "$code" "$(count_items "$body")" "$limits" ;;
    429) printf '%-20s GET %-36s 429 rate limited — stopping. %s\n' "$name" "$path" "$limits"; exit 5 ;;
    *)   printf '%-20s GET %-36s %s %s %s\n' "$name" "$path" "$code" "$(err_message "$body")" "$limits"; rc=1 ;;
  esac
done
exit "$rc"
