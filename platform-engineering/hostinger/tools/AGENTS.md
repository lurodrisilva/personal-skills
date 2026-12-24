<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-13 | DEEPINIT: 2026-12-13 -->

# tools

**Parent context:** `../AGENTS.md`

## Purpose
The executable half of the `hostinger` skill: a read-only doctor for the Hostinger CLI and its
credential sources, a GET-only REST API probe, a stdlib Python guard (classify a `hostinger`
command before running it, scan configs for plaintext tokens, diff DNS zones offline, print the
read-only allow-list for the official Hostinger MCP), an MCP stdio server `hostinger-guard`
exposing the same functions, and an offline self-test. Together they let an agent **check,
classify and review** without ever buying, changing, deleting or revealing anything. Those are
always separate, human-approved actions.

## Key Files
| File | Surfaces |
|------|----------|
| `hostinger-doctor.sh` | `hostinger` on PATH + `hostinger version` vs pin 9.5.1 (WARN if different); credential sources by name only (`HOSTINGER_API_TOKEN`, legacy `HAPI_API_TOKEN` (WARN, counted), `api_token` key in `~/.hostinger.yaml` or legacy `~/.hapi.yaml`, OAuth file `~/.config/hostinger/api-cli/credentials.json` counted only when its expiry field is in the future; `API_TOKEN` is MCP-only: WARN, never counted); config / OAuth file modes (WARN if group/other bits set); `hostinger auth status` only with a static token or an unexpired OAuth sign-in, under a timeout (`HOSTINGER_DOCTOR_TIMEOUT`, integer 1-300, default 15, else `64`; `timeout -k 2` / `gtimeout -k 2`, else a perl `setpgrp` fallback that kills the whole process group, output via a private temp file) with every line reduced to its label (`Label: [redacted]`). With no credential it runs no CLI command beyond `version` (v9.5.1 can block on browser sign-in). Exit `0` ok / `2` CLI missing / `3` no credentials / `4` warnings / `64` usage |
| `hostinger-api-probe.sh` | GET-only `curl` against `HOSTINGER_API_URL` (default `https://developers.hostinger.com`, must be `https://host[:port]`). Allow-listed endpoints (`--list`): `vps-vms`, `vps-data-centers`, `vps-templates`, `vps-public-keys`, `vps-firewalls`, `domains`, `subscriptions`, `payment-methods`, `catalog`, `websites`, `hosting-datacenters`; default set `vps-vms vps-data-centers domains subscriptions websites`. `--path` must match `^/api/[a-z0-9/_.-]+$` (the `.` is for domain names; `..`, `//`, `{x}` and secret-returning paths are always refused) and sit in the prefix allow-list (a `--list` path or under one, or under `/api/dns/v1/zones/` / `/api/dns/v1/snapshots/`) unless `--allow-custom-path`. `--max-time` integer 1-300 (default 20), else `64`. `--method` other than GET → `64`. curl runs `-q` (ignores `~/.curlrc`), `--proto =https --proto-redir =https --max-redirs 0`, stderr discarded (a curl error prints only its exit code). Token from env only, passed to curl on stdin (`--config -`), never argv, never printed; bodies never printed. Per endpoint: status, item count (jq, else python3), `RateLimit*` / `X-RateLimit-*` / `Retry-After`; error bodies show `message` + `correlation_id` only, reduced to 200 printable bytes. Exit `0` all 2xx / `1` a probe failed (non-2xx or curl error) / `3` `HOSTINGER_API_TOKEN` unset / `5` 429 rate limited (stops at once) / `64` usage |
| `hostinger_guard.py` | Library + CLI, global `--json`. `classify -- <hostinger args>` → `read-only` (exit 0), `mutating` (10), `destructive` (11), `spends-money` (12), `returns-secret` (13); `64` when no command is given; an unrecognised command word (e.g. uppercase) → `mutating` (fail-safe). A secret-like word ends the path only as `config set <key>`, so `ai-router api-keys …` / `mail api-tokens …` match their exact rules. The command path is read up to `--`, skipping global value flags and their values (`--config`, `--domain`, `-o`/`--format`, `--jq`, `--order-id`, `--username`, `--flag=value`) and stopping at the first non-command word; a flag of unknown arity is read both ways and the worse class wins; known boolean flags are checked before the secret-like name rule (so a boolean such as `--show-password` never swallows a command word), and an unknown secret-like flag (`--token`, `--password`, ...) is assumed to take a value. Exact rules first (money / destructive / secret, plus `dns records add`, `vps recovery start|stop`, `vps ssh-keys add-virtual-machine` mutating, `dns records delete` destructive, aliases `vps vm`, `start-setup`), then help (first word `help` or a `-h`/`--help` flag only), then generic verb words matched inside hyphenated words (`bulk-delete-rules` → destructive, worst class wins); read-only only when the final command word is a read verb; **unknown → `mutating`**; output shows only the matched command words, never argument values; `--dry-run` adds the note `dry-run: no request sent` but keeps the underlying class; `dns records update` is `destructive` unless `--overwrite=false` (only the `=` form works: `--overwrite false` leaves the flag true and `false` becomes an argument). `scan-config [PATH...]` → default `~/.hostinger.yaml`, `~/.hapi.yaml`, `~/.claude.json`, `./.mcp.json`, Claude Desktop config (macOS + Linux), `~/.cursor/mcp.json`, `./.env`; keys match in any case, nested or dotted (`hostinger.api_token`); each file opened once (realpath, `O_NOFOLLOW`, regular-file + inode check, 8 MiB cap); reports file, key name, `line N` or `$.json.path`, mode — never the value; `${VAR}`, `op://`, `<...>`, values under 4 characters and filler words (`changeme`, `todo`, ...) are ignored; exit `0` none / `1` found / `2` bad input. `dns-diff --current F --desired F` → zone shape `[{name,type,ttl,records:[{content}]}]` (or `{"zone": [...]}`), adds / changes (`add` / `drop`) / removals plus the `--overwrite=true` warning; `is_disabled` records are diffed too, flagged `[disabled]`, with a warning when an overwrite would delete them; exit `0` equal / `1` differ / `2` bad input. `mcp-allowlist [--format claude\|json] [--server NAME]` → allow `search`, `execute-read`, `multi-execute-read`, ask the write / destructive tools; `--server` must match `^[A-Za-z0-9_-]{1,64}$`; exit `0`, `64` bad `--server`. argparse errors exit `64` |
| `hostinger_mcp_server.py` | MCP stdio server `hostinger-guard`: `classify_command`, `scan_config`, `dns_diff`, `mcp_allowlist`, `doctor`. All annotated `readOnlyHint`. `HOSTINGER_GUARD_ROOT` is required and confines file arguments (symlink-resolved, opened once with `O_NOFOLLOW` and an inode/root re-check, ≤ 1 MiB); the absolute root is stripped from errors and results by prefix match; a missing or non-directory root, `/` or `$HOME` exits `2` at startup. Request lines over 1 MiB → `-32700` (read with a bound, then drained). `scan_config` without `paths` scans the default locations (outside the root, names only). `doctor` is the only tool that runs a process (`hostinger-doctor.sh`, 60 s timeout, own process group killed with SIGKILL on timeout). Never calls the Hostinger API |
| `hostinger-selftest.sh` | Offline self-test: `bash -n` + `py_compile`, classify fixtures for every class, scan-config with the fake token `hst_FAKE_SELFTEST_0123456789` (asserted absent from text, JSON and MCP output), dns-diff fixtures, mcp-allowlist, MCP round-trip (initialize, notification, tools/list, tools/call, root confinement, `-32601` / `-32602` / `-32700`), probe fail-fast paths, doctor with no CLI, no credentials and a hanging stub CLI, plus a regression case for every review finding (classify bypasses and no-echo, scan-config case/nesting/placeholders/cap, dns-diff disabled records, `--server`, MCP root / symlink / cap / long line / prefix hiding, probe `~/.curlrc` / timeouts / path allow-list / escape-safe messages, doctor process-group kill / label redaction / `API_TOKEN` / OAuth expiry). Works with macOS `/bin/bash` 3.2 and bash 5 |

## For AI Agents

### Working In This Directory
- **Read-only is a hard invariant.** No tool may buy, renew, create, update, delete, deploy,
  restore or reveal anything. The probe sends GET only; the doctor runs `hostinger version` and
  (with a credential) `hostinger auth status` only; the guard and MCP server never call the API.
- Tokens are never printed, logged or put in argv: env only, curl config on stdin, findings by
  key name and location. Parse errors report a position, never file content.
- Wrap any CLI call in a timeout and a credential pre-check — with no credentials v9.5.1 can
  hang waiting for a browser sign-in.
- Python is stdlib only, 3.9+ with `from __future__ import annotations`. Shell scripts use
  `set -euo pipefail`, keep the read-only header comment, and must run on bash 3.2.
- Every command, flag, endpoint and header must trace to docs.hostinger.com, the
  `hostinger/api-cli` docs or the OpenAPI spec — cite them in the References section of
  `../SKILL.md`. Do not invent commands for the classify tables.
- Exit codes are a contract with `../SKILL.md` and `../AGENTS.md`; change them together.

### Testing Requirements
```bash
bash platform-engineering/hostinger/tools/hostinger-selftest.sh    # must end with "FAIL: 0"
/bin/bash platform-engineering/hostinger/tools/hostinger-selftest.sh
bash -n platform-engineering/hostinger/tools/*.sh
python3 -m py_compile platform-engineering/hostinger/tools/*.py
```

### Common Patterns
- `hostinger_guard.py --json <subcommand>` prints exactly one JSON object with `exit_code`.
- Classify before mutate: `hostinger_guard.py classify -- dns records update example.com --zone @z.json`
  → `destructive` (11); preview with `dns-diff` and prefer `--overwrite=false`.
- MCP tool failures come back as `isError: true` results; protocol errors use `-32700`,
  `-32600`, `-32601`, `-32602`, `-32603`.

## Dependencies

### External
- `bash`, `python3` (3.9+), `curl`; optional `jq`, `timeout` / `gtimeout`.
- Hostinger CLI 9.5.1 for the doctor; `HOSTINGER_API_TOKEN` for the probe (90 requests/min/user).
- MCP registration:
  `claude mcp add --scope user -e HOSTINGER_GUARD_ROOT=/ABSOLUTE/PATH/TO/CONFIGS hostinger-guard -- python3 /ABSOLUTE/PATH/platform-engineering/hostinger/tools/hostinger_mcp_server.py`

## Manual Notes

<!-- MANUAL: -->
