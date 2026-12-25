<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# tools

**Parent context:** `../AGENTS.md`

## Purpose
The executable half of the `openhack` skill: a stdlib Python library and CLI around the
`openhack` binary and its saved reports, an MCP stdio server that exposes the same functions to
an agent, two read-only shell checks, an offline self-test and a pentest brief template. Together
they let an agent answer "is this machine ready, what did the scan find, would the gate trip, is
this engagement brief safe to run" **without starting a scan or a pentest and without a secret
value ever being printed or returned**.

## Key Files
| File | Surfaces |
|------|----------|
| `openhack_guard.py` | Library + CLI. `doctor` (readiness snapshot, exit `4` when not ready), `workspace` (inventory of the OpenHack home: names, sizes, modes, no contents), `summarize [--limit N] <file or ->` (compact summary of `openhack scan`, `show` or `findings --json`), `gate --fail-on <level> [--scan-id ID] <file or ->` (exit `2` when tripped, `1` when the input is not a finished scan report), `lint-pentest <brief.json>` (exit `2` on errors), `scan-config <paths…>` (plaintext provider keys by key path, exit `3` on a hit) |
| `openhack_mcp_server.py` | MCP stdio server `openhack-guard`: `openhack_status`, `openhack_workspace`, `openhack_scans`, `openhack_findings`, `openhack_gate`, `openhack_lint_pentest`, `openhack_scan_config`. `OPENHACK_GUARD_ROOT` confines every path argument to one tree (unset: current directory and OpenHack home; `/` opts out) |
| `openhack-doctor.sh` | Readiness snapshot — platform, binary, providers, Docker, dashboard, workspace permissions, environment variables as set or unset. Exit `0` ready / `2` CLI missing / `3` no provider / `4` warnings |
| `openhack-installer-verify.sh` | Downloads the installer over TLS, parses it with `sh -n`, prints its SHA-256, optionally compares it byte for byte with a trusted copy, and lists the lines that download, escalate or touch profiles. Never executes it. Exit `0` / `2` download / `3` parse / `4` differs / `64` usage |
| `openhack-selftest.sh` | Offline self-test with synthetic fixtures: runs the CLI and the MCP server and fails if any fixture secret appears in the output |
| `pentest-brief.example.json` | Template for an engagement brief; ships with `confirmed: false` and placeholder approver fields, so `lint-pentest` rejects it until a real authorization is filled in |

## For AI Agents

### Working In This Directory
- **Read-only is a hard invariant.** No function may run `openhack scan`, `resume`, `status`,
  `note`, `config set`, `update`, `dashboard start|stop`, or anything else that changes state,
  spends money or sends traffic. Only the read commands are allowed (`version`, `providers`,
  `docker`, `dashboard status`, `scans`, `findings`, `show`, `config` without `set`).
- **Value-free is a hard invariant.** Never open `credentials.json`. Report environment variables
  as set or unset. `scan-config` and `lint-pentest` report the key path and a classification,
  never the value. The self-test's leak assertion must cover every new output.
- **No execution tool.** The MCP server must not grow a "run this openhack command" tool, nor a
  tool that starts a scan or a pentest. A discovery server that can start an attack is a
  different and far more dangerous thing.
- **Findings are untrusted text.** Titles and locations are clipped and returned as data;
  evidence bodies and proofs of concept are not returned. Do not widen this.
- **Arguments are data.** Reject any scan ID, finding ID or path that begins with `-`; pass
  arguments as an argv list, never through a shell; honour `OPENHACK_GUARD_ROOT`.
- **Stdlib only**, no third-party imports; the server must start on a bare `python3`.
- Shell scripts carry a read-only header, handle failure explicitly, and test for presence
  (`[ -n "${VAR:-}" ]`) rather than printing variables.
- The lint limits (scope entries, credentials, headers, request rate, budget ranges) mirror the
  engagement schema in the OpenHack source. When upstream changes a limit, change the linter,
  the table in `../SKILL.md` and the template together.

### Testing Requirements
- `bash openhack-selftest.sh` → `SELFTEST PASSED`. Add a fixture and an assertion for every new
  rule or MCP tool.
- `bash -n *.sh` and `python3 -m py_compile *.py`.
- `python3 openhack_guard.py lint-pentest pentest-brief.example.json` → `"ok": true`.
- Manual, with `openhack` installed: `bash openhack-doctor.sh` and
  `python3 openhack_guard.py doctor` — read the output for anything that looks like a value.

### Common Patterns
- Every `openhack` call goes through one helper with a timeout that maps failure to a structured
  error instead of raising raw stderr.
- CLI output is JSON with stable keys; exit codes carry the verdict so a script can branch
  without parsing.
- MCP tool results are JSON objects; errors come back as `isError` results, not exceptions.

## Dependencies

### External
- Python 3 standard library; `bash`; `curl` and `shasum` or `sha256sum` for the installer check.
- `openhack` on `PATH` for `doctor`, `openhack_status` and `openhack_scans`; everything that
  takes a report file or a brief works without it.
- Optional `docker` for the readiness line.

## Manual Notes

<!-- MANUAL: -->
