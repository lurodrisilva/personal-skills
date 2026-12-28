<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-27 | Updated: 2026-12-27 -->

# tools

**Parent context:** [`../AGENTS.md`](../AGENTS.md)

## Purpose

Read-only helpers for the `strix` skill. They inspect the machine, briefs, configuration and saved runs. None starts a scan, contacts a target or prints a secret.

## Key Files

| File | Description |
|---|---|
| `strix_guard.py` | CLI: `doctor`, `runs`, `summarize`, `gate`, `lint-scope`, `mcp-lint`, `scan-config` |
| `strix_mcp_server.py` | stdio MCP server `strix-guard`, seven tools over the same functions |
| `strix-doctor.sh` | Readiness report; exits `0`, `2`, `3` or `4` |
| `strix-installer-verify.sh` | Downloads and inspects the install script; never runs it |
| `strix-selftest.sh` | Offline test with generated fixtures |
| `engagement-brief.example.json` | Template for `lint-scope` |
| `mcp-servers.example.json` | Template for `~/.strix/mcp-servers.json` |

## For AI Agents

### Working In This Directory

- Python standard library only. No shell strings: subprocess calls use argument lists.
- Exit codes: `0` ok, `1` usage, unreadable input or incomplete run, `2` gate tripped or lint errors, `3` plaintext secrets, `4` doctor not ready.
- Never return evidence or PoC code. Report secret **names** only. Redaction of titles, targets and
  endpoints is best effort: it covers known secret shapes, not every possible one. It also hides harmless
  words, so `reset token: predictable` loses its last word. That is intended: prefer hiding too much.
- Output built from a run is marked untrusted: it can carry text from the target.
- `STRIX_GUARD_ROOT` confines every path argument (unset: the current directory and
  `~/.strix`; `/` opts out). Keep new commands behind it.

### Testing Requirements

- Every rule and every MCP tool has a fixture in `strix-selftest.sh`.
- `bash -n` on the shell scripts, then `bash strix-selftest.sh`.

### Common Patterns

- A read-only header comment opens each script.
- The MCP server holds no logic of its own; it calls `strix_guard.py`.

## Dependencies

### Internal

- `../SKILL.md` documents the commands and exit codes

### External

- Python 3.9+, `bash`, `curl` (installer check only); `strix` and `docker` are detected, not required

## Manual Notes

<!-- MANUAL: notes below this line are preserved on regeneration -->
