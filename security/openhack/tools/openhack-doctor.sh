#!/usr/bin/env bash
# openhack-doctor.sh — READ-ONLY readiness snapshot for the OpenHack local scanner.
#
#   1. binary        is `openhack` on PATH, which version, is ~/.local/bin on PATH
#   2. platform      OS / architecture / libc against what the installer supports
#   3. providers     which model providers are ready (`openhack providers`)
#   4. Docker        needed for pentests only (`openhack docker`)
#   5. dashboard     is the local dashboard running (`openhack dashboard status`)
#   6. workspace     OpenHack home, permission of the plaintext credentials file
#   7. environment   provider / telemetry variables — reported as set / unset only
#
# It never installs anything, never starts a scan or a pentest, never starts the
# dashboard, never reads credentials.json and never prints a key value.
# Review this script before running it.
#
# Usage: openhack-doctor.sh
# Exit:  0 ready for scans · 2 CLI missing · 3 no model provider ready ·
#        4 ready for scans, warnings (e.g. Docker not ready for pentests)
set -euo pipefail

present() { if [[ -n "${!1:-}" ]]; then echo "set (value not shown)"; else echo "unset"; fi; }
warnings=0
warn() { echo "  WARN: $*"; warnings=$((warnings + 1)); }

echo "== Platform =="
os="$(uname -s)"; arch="$(uname -m)"
echo "  os=${os} arch=${arch}"
case "${os}" in
  Darwin) ;;
  Linux)
    if command -v ldd >/dev/null 2>&1 && ldd --version 2>&1 | grep -qi musl; then
      warn "musl libc detected — the installer ships glibc builds only"
    fi ;;
  *) warn "unsupported OS for the installer (macOS and glibc Linux only)" ;;
esac
case "${arch}" in
  arm64|aarch64|x86_64|amd64) ;;
  *) warn "unsupported architecture for the installer (arm64 / x64 only)" ;;
esac

echo "== Binary =="
if ! command -v openhack >/dev/null 2>&1; then
  echo "  openhack: NOT FOUND on PATH"
  if [[ -x "${HOME}/.local/bin/openhack" ]]; then
    echo "  found ${HOME}/.local/bin/openhack — add \$HOME/.local/bin to PATH"
  fi
  echo "  -> Phase A of the skill (install is a human-approved action)"
  exit 2
fi
echo "  openhack: $(command -v openhack)"
echo "  version:  $(openhack version 2>/dev/null || echo unknown)"
# openhack-licenses is a directory the installer writes next to the binary, not a command.
licenses_dir="$(dirname "$(command -v openhack)")/openhack-licenses"
if [[ -d "${licenses_dir}" ]]; then
  echo "  openhack-licenses: present (${licenses_dir})"
else
  echo "  openhack-licenses: not found next to the binary"
fi

echo "== Model providers =="
providers_ok=1
if ! openhack providers 2>/dev/null | sed 's/^/  /'; then
  providers_ok=0
fi
# Capture first: `grep -q` closing the pipe early would fail the pipeline under pipefail.
providers_json="$(openhack providers --json 2>/dev/null || true)"
if ! grep -q '"ready"[[:space:]]*:[[:space:]]*true' <<<"${providers_json}"; then
  providers_ok=0
fi

echo "== Docker (pentests only) =="
if ! openhack docker 2>/dev/null | sed 's/^/  /'; then
  echo "  could not read Docker state"
fi
docker_json="$(openhack docker --json 2>/dev/null || true)"
if ! grep -q '"state"[[:space:]]*:[[:space:]]*"ready"' <<<"${docker_json}"; then
  warn "Docker is not ready — pentests cannot start (source scans do not need Docker)"
fi

echo "== Dashboard =="
openhack dashboard status 2>/dev/null | sed 's/^/  /' || echo "  not running"

echo "== Workspace =="
home_dir="${OPENHACK_HOME:-${HOME}/.openhack}"
echo "  home: ${home_dir}"
if [[ -d "${home_dir}" ]]; then
  if [[ -e "${home_dir}/credentials.json" ]]; then
    # GNU stat first: on Linux `stat -f` succeeds but prints filesystem data, not the mode.
    mode="$(stat -c '%a' "${home_dir}/credentials.json" 2>/dev/null \
            || stat -f '%Lp' "${home_dir}/credentials.json" 2>/dev/null || echo '?')"
    echo "  credentials.json: present (plaintext provider keys, mode ${mode}, contents not read)"
    case "${mode}" in
      600|400) ;;
      *) warn "credentials.json should be owner-only (600)" ;;
    esac
  else
    echo "  credentials.json: absent (keys come from the environment or a subscription login)"
  fi
else
  echo "  not created yet (first run creates it)"
fi

echo "== Environment =="
for name in OPENAI_API_KEY ANTHROPIC_API_KEY MORPH_API_KEY OPENHACK_HOME \
            OPENHACK_TELEMETRY DO_NOT_TRACK OPENHACK_NO_UPDATE_CHECK OPENHACK_ACCOUNT; do
  echo "  ${name}: $(present "${name}")"
done

echo "== Verdict =="
if [[ "${providers_ok}" -eq 0 ]]; then
  echo "  NOT READY: no model provider is ready — scans cannot start (Phase B)"
  exit 3
fi
if [[ "${warnings}" -gt 0 ]]; then
  echo "  READY for source scans, ${warnings} warning(s)"
  exit 4
fi
echo "  READY"
exit 0
