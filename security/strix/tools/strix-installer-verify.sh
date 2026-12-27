#!/usr/bin/env bash
# strix-installer-verify.sh — READ-ONLY look at the Strix install script.
#
# Downloads the script to a temporary directory, checks that it parses, prints
# its SHA-256 and the lines that delete, uninstall, edit a shell profile or pull
# an image. It NEVER runs the script.
#
# The official installer does not verify a checksum or signature of the release
# archive it downloads, so reading it first is the only check available here.
#
# Usage:  strix-installer-verify.sh [trusted-copy.sh]
# Exit:   0 parsed (and equal to the trusted copy, if given) · 2 download failed ·
#         3 does not parse · 4 differs from the trusted copy · 64 usage
set -euo pipefail

URL="https://strix.ai/install"

if [[ $# -gt 1 || "${1:-}" == -* ]]; then
  echo "usage: strix-installer-verify.sh [trusted-copy.sh]" >&2
  exit 64
fi
trusted="${1:-}"
if [[ -n "${trusted}" && ! -f "${trusted}" ]]; then
  echo "trusted copy not found" >&2
  exit 64
fi

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
served="${tmp}/install.sh"

if ! curl --proto '=https' --tlsv1.2 -fsSL --max-time 30 --max-filesize 1048576 -o "${served}" "${URL}"; then
  echo "download failed: ${URL}" >&2
  exit 2
fi
if ! bash -n "${served}" 2>/dev/null || ! head -n 1 "${served}" | grep -q '^#!'; then
  echo "the served file is not a valid shell script" >&2
  exit 3
fi

if command -v shasum >/dev/null 2>&1; then
  sum="$(shasum -a 256 "${served}")"
else
  sum="$(sha256sum "${served}")"
fi
echo "url     ${URL}"
echo "sha256  ${sum%% *}"
echo "lines   $(wc -l <"${served}" | tr -d ' ')"
echo
echo "Lines worth reading before you run it:"
grep -nE 'rm -|uninstall|docker pull|sudo|eval|GITHUB_PATH|\.(bashrc|zshrc|profile|bash_profile)|curl |sha256|checksum' "${served}" | cut -c1-160 || true

if [[ -n "${trusted}" ]]; then
  echo
  if cmp -s "${trusted}" "${served}"; then
    echo "identical to the trusted copy"
  else
    echo "DIFFERS from the trusted copy:"
    { diff "${trusted}" "${served}" || true; } | head -n 40
    exit 4
  fi
fi
echo
echo "Nothing was installed."
