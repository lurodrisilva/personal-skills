#!/usr/bin/env bash
# strix-doctor.sh — READ-ONLY readiness check for the Strix pentest agent.
#
# Checks: platform, the `strix` binary (and duplicates on PATH), Docker, the
#         model settings, telemetry, and the file modes under ~/.strix.
# Never:  installs, pulls an image, contacts a model provider or a target,
#         starts a scan, or prints the value of a variable or a config file.
#
# Usage:  strix-doctor.sh
# Exit:   0 ready · 2 strix not found · 3 Docker or model missing · 4 warnings only
set -euo pipefail

warnings=0
missing=0
warn() { echo "  WARN  $*"; warnings=$((warnings + 1)); }
need() { echo "  NEED  $*"; missing=$((missing + 1)); }
present() { if [[ -n "${!1:-}" ]]; then echo "set (value not shown)"; else echo "unset"; fi; }
mode_of() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || echo '?'; }

config="${HOME}/.strix/cli-config.json"

echo "== Platform"
os="$(uname -s)"; arch="$(uname -m)"
echo "  ${os} ${arch}"
case "${os}" in
  Darwin | Linux | MINGW* | MSYS* | CYGWIN*) ;;
  *) warn "no standalone Strix build for this system" ;;
esac

echo "== Binary"
found=0
if command -v strix >/dev/null 2>&1; then
  found=1
  echo "  path     $(command -v strix)"
  version="$(strix --version 2>/dev/null </dev/null | head -n 1 || true)"
  echo "  version  ${version:-unknown}"
  copies="$(type -a -p strix 2>/dev/null | sort -u | wc -l | tr -d ' ')"
  if [[ "${copies}" -gt 1 ]]; then
    warn "${copies} strix binaries on PATH; the official installer deletes the others"
  fi
else
  echo "  strix is not on PATH"
fi

echo "== Docker"
if ! command -v docker >/dev/null 2>&1; then
  need "docker CLI not found (local scans run in a container)"
elif ! docker version --format '{{.Server.Version}}' >/dev/null 2>&1; then
  need "docker CLI found, daemon not reachable"
else
  echo "  daemon reachable"
fi

echo "== Model"
for name in STRIX_LLM LLM_API_KEY LLM_API_BASE; do
  printf '  %-14s %s\n' "${name}" "$(present "${name}")"
done
saved_model=no
if [[ -f "${config}" ]] && grep -q '"STRIX_LLM"' "${config}" 2>/dev/null; then saved_model=yes; fi
echo "  STRIX_LLM saved in cli-config.json: ${saved_model}"
if [[ -z "${STRIX_LLM:-}" && "${saved_model}" == no ]]; then
  need "no model configured (STRIX_LLM)"
fi

echo "== Environment"
for name in STRIX_API_TOKEN STRIX_MCP_CONFIG STRIX_ACTION_APPROVALS STRIX_TELEMETRY; do
  printf '  %-24s %s\n' "${name}" "$(present "${name}")"
done
case "${STRIX_TELEMETRY:-}" in
  0 | false | no | off) echo "  telemetry is off" ;;
  *) warn "telemetry is on by default; set STRIX_TELEMETRY=0 to turn it off" ;;
esac

echo "== Files (modes only, contents never read out)"
for name in cli-config.json platform-auth.json mcp-servers.json; do
  file="${HOME}/.strix/${name}"
  [[ -f "${file}" ]] || continue
  mode="$(mode_of "${file}")"
  echo "  ${name} mode ${mode}"
  case "${mode}" in
    600 | 400) ;;
    *) warn "${name} may hold secrets and is not mode 600" ;;
  esac
done

echo "== Verdict"
if [[ "${found}" -eq 0 ]]; then echo "  Strix is not installed"; exit 2; fi
if [[ "${missing}" -gt 0 ]]; then echo "  not ready: ${missing} requirement(s) missing"; exit 3; fi
if [[ "${warnings}" -gt 0 ]]; then echo "  ready, with ${warnings} warning(s)"; exit 4; fi
echo "  ready"
