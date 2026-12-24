#!/usr/bin/env bash
# openhack-installer-verify.sh — READ-ONLY review aid for the OpenHack install script.
#
# `curl ... | sh` runs code you have not read. This script downloads the installer
# to a temporary file and reports on it WITHOUT executing it:
#
#   1. fetch       https://install.openhack.com over HTTPS (TLS verified, no redirect to http)
#   2. syntax      `sh -n` (parse only — nothing runs)
#   3. digest      SHA-256 of what was served, to compare across machines / days
#   4. compare     optional: byte-compare with a copy you trust (the install.sh in a
#                  clone of the OpenHack repository at the tag you intend to install)
#   5. surface     lines that download, escalate, or touch shell profiles — for a human to read
#
# It never runs the installer, never installs anything and never writes outside a
# temporary directory that it removes on exit. Review this script before running it.
#
# Usage: openhack-installer-verify.sh [path/to/trusted/install.sh]
# Exit:  0 fetched and parsed (and identical to the trusted copy, when given) ·
#        2 download failed · 3 does not parse as sh · 4 differs from the trusted copy ·
#        64 usage
set -euo pipefail

URL="https://install.openhack.com"
trusted="${1:-}"
if [[ "${trusted}" == -* ]]; then
  echo "usage: $(basename "$0") [path/to/trusted/install.sh]" >&2
  exit 64
fi
if [[ -n "${trusted}" && ! -f "${trusted}" ]]; then
  echo "trusted copy not found: ${trusted}" >&2
  exit 64
fi

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
served="${tmp}/install.sh"

echo "== Fetch =="
if ! curl --proto '=https' --tlsv1.2 -fsSL --max-time 30 --max-filesize 1048576 \
     -o "${served}" "${URL}"; then
  echo "  download failed: ${URL}"
  exit 2
fi
echo "  ${URL} -> $(wc -c < "${served}" | tr -d ' ') bytes"

echo "== Syntax (parse only, nothing is executed) =="
if ! sh -n "${served}"; then
  echo "  does NOT parse as sh — do not run it"
  exit 3
fi
echo "  sh -n: ok"

echo "== SHA-256 of the served script =="
if command -v shasum >/dev/null 2>&1; then
  shasum -a 256 "${served}" | awk '{print "  " $1}'
else
  sha256sum "${served}" | awk '{print "  " $1}'
fi

echo "== Lines worth reading (download / privilege / profile / exec) =="
grep -nE 'curl|wget|sudo|chmod|\.(bashrc|zshrc|profile)|eval|exec |rm -rf|install_dir|sha256|shasum' \
  "${served}" | cut -c1-160 | sed 's/^/  /' || echo "  (none matched)"

if [[ -n "${trusted}" ]]; then
  echo "== Compare with the trusted copy =="
  if cmp -s "${trusted}" "${served}"; then
    echo "  identical to ${trusted}"
  else
    echo "  DIFFERS from ${trusted} — read the diff before running anything:"
    diff "${trusted}" "${served}" | head -40 | cut -c1-160 | sed 's/^/  /' || true
    exit 4
  fi
fi

echo "== Next =="
echo "  Nothing was installed. Installing is a separate, human-approved action (Phase A)."
exit 0
