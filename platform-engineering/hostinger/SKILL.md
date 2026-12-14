---
name: hostinger
description: >-
  MUST USE when working with **Hostinger** programmatically — the official
  `hostinger` CLI (formerly `hapi`), the Hostinger REST API at
  `https://developers.hostinger.com`, the official Hostinger MCP server
  (`@hostinger/mcp` or the hosted `https://mcp.hostinger.com`), the SDKs
  (`hostinger-api` for Python, `hostinger/api-php-sdk`, `@hostinger/sdk`), the
  Terraform provider `hostinger/hostinger`, or the Ansible collection
  `hostinger.vps`. Covers install (`brew install hostinger/tap/hostinger`,
  `install.sh`, `install.ps1`, `HOSTINGER_VERSION`), authentication
  (`HOSTINGER_API_TOKEN`, `hostinger auth login`, `hostinger auth status`,
  `hostinger config set api_token`, static token beats OAuth sign-in),
  `~/.hostinger.yaml` and `HOSTINGER_<KEY>` env overrides, the `hapi` →
  `hostinger` migration (`~/.hapi.yaml`, `HAPI_*`), global flags (`--dry-run`,
  `--no-input`, `--yes`, `--wait`, `--format json`, `--jq`, `--all`), exit codes
  0/1/2/3/4/5, the 90 requests-per-minute rate limit, `429` + `Retry-After`,
  never resending a `202`, VPS operations (`hostinger vps virtual-machines`,
  firewall, SSH public keys, post-install scripts, snapshots, backups, Docker
  projects, recovery, metrics, purchase, recreate), domains (availability,
  portfolio, WHOIS, lock, privacy, nameservers, forwarding, EPP authorization
  code) and DNS (`hostinger dns records list|add|update|validate|delete`,
  `--overwrite` defaulting to true, DNS snapshots and restore), web hosting,
  WordPress, deploys with `hostinger up` / `hostinger link` / `hostinger preview`
  and `.hostinger/site.json`, `.hostingerignore`, billing (catalog, orders,
  subscriptions, payment methods — the money gate), and wiring an AI agent to
  Hostinger through MCP with a read-only tool allow-list. Trigger phrases —
  "hostinger", "hostinger cli", "hostinger api", "hostinger api token",
  "hostinger mcp", "hapi cli", "hostinger vps", "hostinger dns",
  "hostinger domain", "hostinger deploy", "hostinger up", "hostinger preview",
  "hostinger wordpress", "hostinger billing", "hostinger terraform",
  "hostinger ansible", "hpanel api", "developers.hostinger.com",
  "instalar hostinger", "hostinger cli", "token da api hostinger",
  "vps hostinger", "dns hostinger", "deploy na hostinger",
  "domínio hostinger". File patterns — `~/.hostinger.yaml`, `~/.hapi.yaml`,
  `.hostinger/site.json`, `.hostingerignore`, `*.tf` with
  `source = "hostinger/hostinger"`, Ansible playbooks using `hostinger.vps.*`,
  MCP client configs referencing `@hostinger/mcp` or `mcp.hostinger.com`.
  Ships the read-only `tools/hostinger-doctor.sh`, `tools/hostinger-api-probe.sh`,
  `tools/hostinger_guard.py` (classify, scan-config, dns-diff, mcp-allowlist),
  `tools/hostinger-selftest.sh` and the `hostinger-guard` MCP server
  `tools/hostinger_mcp_server.py`. Hands generic Terraform module/state/plan
  work to `terraform-iac`, workflow YAML to `github-actions`, Kubernetes on a
  Hostinger VPS to `k3s`, secret storage and `op run` injection to `1password`,
  and GitHub-side secrets and workflow dispatch to `github-cli`.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: platform-engineering
  pattern: cloud-hosting-cli-api-mcp
  platform: hostinger
  tools: hostinger-cli rest-api mcp terraform ansible
  hostinger_cli_version: "9.5.1"
  openapi_version: "8.4.1"
  mcp_package: "@hostinger/mcp@10.5.3"
  terraform_provider: "hostinger/hostinger 0.1.23"
  ansible_collection: "hostinger.vps 1.0.1"
  last_verified: "2026-12-13"
---

# Hostinger — CLI, REST API, MCP and IaC

Operate a Hostinger account from a terminal, a pipeline or an AI agent without
spending money by accident, wiping a VPS, overwriting a DNS zone or leaking the
account token. One token reaches every product: VPS, domains, DNS, web hosting,
WordPress, mail, e-commerce, billing. The skill is built around that fact.

Neighbours: `terraform-iac` (module, state and plan discipline), `github-actions`
(workflow YAML), `k3s` (Kubernetes on a Hostinger VPS), `1password` (token storage
and `op run`), `github-cli` (`gh secret set`, workflow dispatch),
`../../operations/agentic-k8s-ops/` (the blast-radius doctrine for agents).

***

## Scope and version gate

The CLI is called **`hostinger`**. It used to be **`hapi`**. It is generated from
the OpenAPI spec and **ships several releases a day** (v9.3.0 → v9.5.1, five
releases, all on 2026-12-11). Command names and flags can change between versions,
so verify before you script: `hostinger <group> --help`.

```bash
# Read-only gate — run before anything else
command -v hostinger || echo "CLI missing"
hostinger version                      # observed here: 9.5.1 (Build: 9375742)
hostinger auth status                  # which credential wins; token masked
hostinger config path                  # the config file in use
hostinger vps --help                   # re-check names after every upgrade

# Prove the request shape without touching the network or your token
hostinger vps virtual-machines list --dry-run
# -> curl -X GET 'https://developers.hostinger.com/api/vps/v1/virtual-machines' \
#      -H "Authorization: Bearer $HOSTINGER_API_TOKEN"     (exit 0)
```

`--dry-run` prints the request as `curl` with the literal `$HOSTINGER_API_TOKEN`
placeholder (not the value) and exits 0 with no network call. This was checked
locally with v9.5.1.

| Component | Pinned / observed | Source |
|---|---|---|
| `hostinger` CLI | `9.5.1` | GitHub releases, `hostinger version` |
| OpenAPI spec | `8.4.1` | `https://developers.hostinger.com/openapi/openapi.json` |
| MCP server | `@hostinger/mcp@10.5.3` | npm, `github.com/hostinger/mcp` |
| Terraform provider | `hostinger/hostinger 0.1.23` (Terraform ≥ 1.3) | Terraform Registry |
| Ansible collection | `hostinger.vps 1.0.1` (ansible-core ≥ 2.13) | Ansible Galaxy |

**Not covered:** hPanel click-paths beyond token creation, email-client setup,
the separate Mail API CLI (not researched), and Kubernetes itself (→ `k3s`).

***

## CORE PRINCIPLES (NON-NEGOTIABLE)

1. **Read-only first.** Start every task with `list` / `get` / `auth status`.
   The docs say read-only verbs (`list`, `get`, `info`, `show-*`) are safe to run
   freely. Some GETs are still sensitive (see principle 4).
2. **`--dry-run` before any mutation.** It prints the exact request and exits 0
   with no network call. Show it to the human, then run the real command.
3. **The token never appears in argv or chat.** Put it in `HOSTINGER_API_TOKEN`
   from a secret manager (`op run`, CI secrets) or use the hidden prompt of
   `hostinger config set api_token` (no value). Tokens have **no scopes and no IP
   allow-list**. A leaked token controls every product and the payment methods.
4. **Money and destruction are human-gated.** Purchases, renewals, VPS
   `recreate`, DNS zone overwrite, snapshot or backup restore, and deletes need
   explicit human approval in the conversation. `billing orders create-purchase`
   and `billing subscriptions renew` have **no `--yes` gate**, so the CLI will not
   stop you. GETs that return secrets (`domains portfolio authorization-code`,
   `gpu instances credentials`, `wordpress … jwt-token`) are gated as well.
5. **Never retry a `202`.** Async actions return `202 Accepted` and keep running.
   Sending the request again queues a second action. Poll with `--wait` or `get`.
6. **Respect 90 requests per minute.** The limit is per user, shared by every
   machine that uses the same token. Back off on `429` using `Retry-After`.
   Repeated violations can block your IP. Only retry `429`, `500` and `502`.
7. **Automation = `--no-input` + credential pre-check + `timeout`.** Without a
   TTY the CLI should fail fast, but see TROUBLESHOOTING: with no credentials,
   v9.5.1 `--no-input` hung on this machine. Always check credentials first and
   wrap calls in `timeout`.
8. **Pass `--format json` in scripts.** A `format` set in config overrides the
   automatic JSON-when-piped behaviour.

***

## CAPABILITY MAP

| Phase | Question it answers | Owner agent | Tools |
|---|---|---|---|
| A | Is the CLI installed and authenticated correctly, and is my automation safe? | `hostinger-cli-operator` | `hostinger-doctor.sh`, `hostinger_guard.py classify` |
| B | How do I run, secure, snapshot or rebuild a VPS? | `hostinger-vps-operator` | `hostinger_guard.py classify`, `terraform-vps.example.tf`, `ansible-vps-readonly.yml` |
| C | How do I change DNS or domains without losing records or leaking the EPP code? | `hostinger-domains-dns-engineer` | `hostinger_guard.py dns-diff`, `dns-records.desired.example.json` |
| D | How do I deploy a site or WordPress, and what does `up` overwrite? | `hostinger-hosting-deployer` | `github-actions-hostinger-up.yml`, `hostinger.yaml.example` |
| E | Will this command cost money, and what am I paying for? | `hostinger-billing-guard` | `hostinger_guard.py classify`, `hostinger-api-probe.sh` |
| F | How do I call the REST API or connect an agent through MCP safely? | `hostinger-mcp-api-integrator` | `hostinger-api-probe.sh`, `hostinger_guard.py mcp-allowlist`, `hostinger_mcp_server.py`, `mcp-hostinger-readonly.json` |

Troubleshooting is a table in this file, not a separate agent. Each phase agent
reads it.

***

## PHASE A — CLI install, auth, config, automation (`hostinger-cli-operator`)

### Install

```bash
# macOS / Linux, Homebrew (installs completion + man page)
brew install hostinger/tap/hostinger          # upgrade: brew upgrade hostinger

# macOS / Linux, script -> ~/.local/bin, verifies the sha256 checksums file
curl -fsSL https://github.com/hostinger/api-cli/releases/latest/download/install.sh | sh

# Pin a version and directory for reproducible CI
HOSTINGER_VERSION=9.5.1 HOSTINGER_INSTALL_DIR="$HOME/.local/bin" \
  sh -c 'curl -fsSL https://github.com/hostinger/api-cli/releases/latest/download/install.sh | sh'
```

```powershell
# Windows -> %LOCALAPPDATA%\Programs\hostinger, added to user PATH
irm https://github.com/hostinger/api-cli/releases/latest/download/install.ps1 | iex
```

There is no deb/rpm, scoop, winget or official Docker image. `go install` is not
documented. Run the same install command again to upgrade.

### Authentication and precedence

| Source | How | Use it for |
|---|---|---|
| `HOSTINGER_API_TOKEN` env | from `op run`, CI secret | automation, agents |
| `api_token` in `~/.hostinger.yaml` | `hostinger config set api_token` (no value → hidden prompt) | a personal workstation |
| OAuth sign-in | `hostinger auth login` (browser; credentials in `~/.config/hostinger/api-cli/credentials.json`, mode 0600) | interactive use; not CI |

**A static token always beats OAuth.** A stale `api_token` in the config silently
overrides a fresh browser sign-in. Check with `hostinger auth status`:

```text
API token: ****abcd (from HOSTINGER_API_TOKEN, used for all requests)
```

On a 401 the CLI prints
`Hint: sign in with 'hostinger auth login' or set HOSTINGER_API_TOKEN.`

**Token creation (hPanel):** API page → API tokens → New token. Name it with
letters, numbers and dashes only. Expiry options are 1, 3 or 6 months, 1 year, or
never. The token is shown **once**. Delete revokes it immediately; Regenerate
rotates it. **[CONFLICT]** the docs give two URLs for the page:
`https://hpanel.hostinger.com/api` (docs.hostinger.com) and
`https://hpanel.hostinger.com/profile/api` (README). Use whichever opens for you.

```bash
# Workstation: token in 1Password, never typed into argv
op run --env-file=.env.hostinger -- hostinger vps virtual-machines list --format json
# .env.hostinger contains:  HOSTINGER_API_TOKEN=op://Private/Hostinger API/credential
```

### Config file and env

`~/.hostinger.yaml` (override with `--config`). Keys: `api_token`, `api_url`
(default `https://developers.hostinger.com`), `format` (`table`, `json`, `yaml`,
`tree`), `no_input`, plus `default_domain` (written by `hostinger link --global`).
Every key can be overridden by `HOSTINGER_<KEY>`, for example
`HOSTINGER_FORMAT=json` or `HOSTINGER_NO_INPUT=true`.
`hostinger config list|get|set|unset|path`. `list` masks tokens. Keep the file at
mode 0600. Other env vars: `HOSTINGER_DOMAIN`, `HOSTINGER_ORDER_ID`,
`HOSTINGER_USERNAME`, `HOSTINGER_NONINTERACTIVE`, `HOSTINGER_OAUTH_ISSUER`
(default `https://auth.hostinger.com`), `NO_COLOR`.

### `hapi` → `hostinger` migration

- The binary was renamed. `~/.hapi.yaml` is moved to `~/.hostinger.yaml`
  automatically (`migrated ~/.hapi.yaml -> ~/.hostinger.yaml`).
- `HAPI_*` env vars are still read but print a deprecation notice. Rename them to
  `HOSTINGER_*`.
- Old posts and issues use `hapi vps vm …`. Translate them to `hostinger vps vm …`
  (`vm` is an alias of `virtual-machines`). Whether a `hapi` command alias still
  ships is **[UNVERIFIED]**. Do not depend on it.
- MCP renames: npm `hostinger-api-mcp` → `@hostinger/mcp`, env `API_TOKEN` →
  `HOSTINGER_API_TOKEN`. SDK: `hostinger-api-sdk` → `@hostinger/sdk`.

### Global flags

True globals (`hostinger --help`, v9.5.1); every command accepts them:

| Flag | Effect |
|---|---|
| `--config <file>` | config file (default `$HOME/.hostinger.yaml`) |
| `--dry-run` | print the request as `curl` and exit 0; nothing sent |
| `--no-input` | never prompt; fail if an argument, flag or confirmation is missing |
| `-o` / `--format` | `table` (TTY default), `json` (pipe default), `yaml`, `tree` |
| `--jq '<expr>'` | built-in jq filter, for example `'.data[].id'` |
| `--domain`, `--order-id`, `--username` | context for website, order and account commands |
| `--verbose` | config file used and each HTTP request on stderr (headers not logged) |

Per-command flags (only on the commands whose `--help` lists them):

| Flag | Effect |
|---|---|
| `--yes` / `-y` | skip confirmation on gated commands (106 commands carry it) |
| `--wait`, `--wait-timeout` | block on async actions (default 10m); exit 0 on success, 1 on failure or timeout |
| `--all`, `--page`, `--per-page` | pagination on list commands; without `--all` you get only the first page |

JSON-shaped flags accept inline JSON, `@file` or `-` for stdin.

### Exit codes

| Code | Meaning | Automation response |
|---|---|---|
| 0 | success (also `--dry-run`) | continue |
| 1 | other API error, network error, `--wait` failed or timed out, `Aborted.` at a TTY prompt | inspect stderr and correlation ID; do not blindly retry async actions |
| 2 | invalid input, or a gated command without `--yes` when non-interactive: `"<cmd>" needs confirmation; pass --yes to run it non-interactively`. Nothing was sent. | fix the call; get human approval before adding `--yes` |
| 3 | auth: 401, also 403 and missing credentials per source code (the docs table says 401 only) | fix the credential; never loop |
| 4 | 404 not found | wrong ID, domain or product |
| 5 | 422 validation failed (field names mapped to flags) | fix the flag value |
| 77 / 78 | `preview` only: not signed in or refused / preview taken down | sign in; restart the preview |

**[CONFLICT]** `docs.hostinger.com/api-reference/errors` still says "The CLI exits
`1` and prints the raw response body". The scripting docs and the source code use
the table above. Trust the table and treat any non-zero exit as failure.

API errors go to stderr with the correlation ID:

```text
Error: The redirect url field must be a valid URL. (HTTP 422)
  --redirect-url: The redirect url field must be a valid URL.
Correlation ID: 26a91bd9-f8c8-4a83-9df9-83e23d696fe3
```

### Completion

`hostinger completion install zsh` (also `bash`, `fish`, `powershell`). Run it
again after each upgrade.

### Safe scripting skeleton

```bash
#!/usr/bin/env bash
set -euo pipefail
: "${HOSTINGER_API_TOKEN:?set HOSTINGER_API_TOKEN from your secret manager}"  # pre-check: fail fast
export HOSTINGER_NO_INPUT=true

# GNU `timeout` is not on stock macOS: fall back to coreutils' `gtimeout` (brew install coreutils)
if command -v timeout >/dev/null 2>&1; then TO=timeout
elif command -v gtimeout >/dev/null 2>&1; then TO=gtimeout
else echo "install coreutils (timeout/gtimeout)" >&2; exit 1; fi
hx() { "$TO" 120 hostinger "$@" --no-input --format json; }   # every call bounded

hx vps virtual-machines list --jq '.[].id'
```

Exit code 124 from `timeout` / `gtimeout` means the CLI hung (see TROUBLESHOOTING). Classify a
command before you run it:
`python3 tools/hostinger_guard.py classify -- vps virtual-machines recreate 123`.

***

## PHASE B — VPS (`hostinger-vps-operator`)

```bash
# Inventory (read-only)
hostinger vps virtual-machines list --format json
hostinger vps virtual-machines get 1234567
hostinger vps virtual-machines metrics 1234567 --period daily   # required: daily | weekly | monthly | 6months
hostinger vps data-centers list
hostinger vps templates list
hostinger vps firewall list --all
hostinger vps public-keys list --all
hostinger vps backups list 1234567 --all
hostinger vps snapshots get 1234567
hostinger vps docker list 1234567
```

**Power and maintenance** (async: they return once queued, so use `--wait`):

```bash
hostinger vps virtual-machines restart 1234567 --dry-run
hostinger vps virtual-machines restart 1234567 --yes --wait --wait-timeout 15m
hostinger vps virtual-machines stop 1234567 --yes --wait
hostinger vps virtual-machines start 1234567 --wait
```

**Hardening.** Add keys before you rely on them. Ed25519 or ECDSA keys are
preferred.

```bash
# optional: store the key in the account library (reusable at VM setup; not needed below)
hostinger vps public-keys create --name laptop-ed25519 --key "$(cat ~/.ssh/id_ed25519.pub)"
# attach to the VM: --keys takes OpenSSH public-key strings, not key IDs
hostinger vps ssh-keys add-virtual-machine 1234567 --keys "$(cat ~/.ssh/id_ed25519.pub)"
hostinger vps firewall create --name web
# --source is any|custom; custom needs --source-detail (IP, CIDR or range)
hostinger vps firewall create-rule <firewall-id> --port 22 --protocol TCP \
  --source custom --source-detail 203.0.113.10/32
hostinger vps firewall activate <firewall-id> 1234567 --wait
```

> **Warning:** `--source any` on port 22 exposes SSH to the whole internet. Restrict
> SSH to your own IP or CIDR with `--source custom --source-detail <ip>/32`, and keep
> password login off.

`vps firewall create-rule` and `update-rule` change state **without** a `--yes`
prompt. `replace-all-rules-in-group` and `sync` replace the whole rule set. Run
`--dry-run` and read the rule list first, or you can lock yourself out of SSH.

**Snapshot before change, restore only with approval:**

```bash
hostinger vps snapshots create 1234567 --wait          # one snapshot per VM: this replaces the previous one [check --help]
hostinger vps snapshots restore 1234567 --yes --wait   # rolls the disk back: human-gated
hostinger vps backups restore 1234567 <backup-id> --yes --wait
```

**Rebuild, recovery, post-install scripts, Docker:**

| Command | Class | Note |
|---|---|---|
| `vps virtual-machines recreate <vm> --yes` | **destructive** | wipes the VM |
| `vps virtual-machines setup <vm> --data-center-id … --hostname …` | mutating, **no `--yes`** | configures an already purchased VM |
| `vps virtual-machines set-root-password` / `set-panel-password` / `set-hostname` / `set-nameservers` | guard: `set-root-password` and `set-panel-password` destructive (exit 11), the others mutating (10); **no `--yes`** | the password ends up in argv or shell history; prefer an SSH key |
| `vps recovery start <vm> --root-password …` / `stop` | mutating | boots a recovery image; `--root-password` is required and lands in argv, `ps` output and shell history: use a throwaway password, clear history (`HISTCONTROL=ignorespace` + a leading space), and the guard never echoes it |
| `vps post-install-scripts create --name … --content @script.sh` | mutating | runs at setup time |
| `vps docker create <vm> --project-name … --content @compose.yaml` | mutating | Docker Compose project |
| `vps docker delete` / `stop` / `restart <vm> <project> --yes` | gated | `delete` removes the project |
| `vps virtual-machines purchase --item-id … --payment-method-id … --yes` | **spends money** | Phase E gate |

**IaC alternatives.**

- Terraform provider `hostinger/hostinger` (0.1.23, Terraform ≥ 1.3). Resources:
  `hostinger_vps`, `hostinger_vps_firewall`, `hostinger_vps_firewall_activation`,
  `hostinger_vps_ssh_key`, `hostinger_vps_post_install_script`,
  `hostinger_dns_record`. **`terraform apply` on a new `hostinger_vps` buys a
  VPS.** The data-source names (`hostinger_vps_data_centers`, `_plans`,
  `_templates`) and the provider's auth env var are **[UNVERIFIED]**. Read the
  registry docs for attributes; this skill does not list them. Hand module, state
  and plan discipline to `terraform-iac`. See `templates/terraform-vps.example.tf`.
- Ansible `hostinger.vps` (1.0.1): `ansible-galaxy collection install hostinger.vps`.
  Use the `*_info` modules for read-only inventory, for example
  `hostinger.vps.hostinger_vps_vm_info`, `_data_center_info`, `_template_info`,
  `_firewall_info`, `_ssh_key_info`, `_snapshot_info`, `_backup_info`,
  `_subscription_info`. Module parameters were not in the fact base: run
  `ansible-doc hostinger.vps.hostinger_vps_vm_info`. The `provision` module
  **buys** a VPS and `reinstall` **wipes** one. See
  `templates/ansible-vps-readonly.yml`.

Kubernetes on the VPS → `k3s`.

***

## PHASE C — Domains and DNS (`hostinger-domains-dns-engineer`)

### DNS: the overwrite trap

**`hostinger dns records update` defaults to `--overwrite=true`.** Every record
that matches name and type is **deleted and recreated** from `--zone`, and there
is no prompt. Safe procedure:

```bash
D=example.com
Z=zone.json                                         # the ONE file you diff, validate and apply
cp templates/dns-records.desired.example.json "$Z"  # then edit "$Z" to the records you want
hostinger dns snapshots list "$D"                                      # 1. rollback point exists?
hostinger dns records list "$D" --format json > current.json           # 2. capture current state
python3 tools/hostinger_guard.py dns-diff --current current.json \
  --desired "$Z"                                                       # 3. offline diff, flags deletions
hostinger dns records validate "$D" --overwrite=false --zone @"$Z"     # 4. server-side validation
hostinger dns records update "$D" --overwrite=false --zone @"$Z" --dry-run   # 5. show the request
hostinger dns records update "$D" --overwrite=false --zone @"$Z"       # 6. apply, after approval
```

[UNVERIFIED] Whether the JSON that `dns records list --format json` prints has exactly the
shape `--zone` accepts (an array of `{name, type, ttl, records: [{content, is_disabled}]}`) is
not confirmed against a live account. `dns-diff` accepts both an array and a `{"zone": [...]}`
object; if the list output differs (wrapper object, extra fields), reshape `current.json` before
diffing and never feed it to `--zone` unreviewed. `dns-diff` also reports disabled records
(`is_disabled: true`) that an overwrite would delete, flagged `[disabled]`.

Zone shape:

```json
[{"name": "@", "type": "A", "ttl": 3600, "records": [{"content": "192.0.2.1"}]}]
```

Other DNS commands:

| Command | Class |
|---|---|
| `dns records list [domain]` | read-only |
| `dns records add --type A --name www --content 192.0.2.1 --ttl 3600` | mutating, no `--yes` |
| `dns records update-one` | mutating, no `--yes` |
| `dns records delete [domain] --filters … --yes` | destructive, gated |
| `dns records reset [domain] --yes` | destructive: resets the zone |
| `dns propagation check-record [domain] <type>` | read-only check |
| `dns snapshots list` / `get [domain] <id>` | read-only |
| `dns snapshots restore [domain] <id> --yes` | destructive rollback, human-gated |

Rollback: `hostinger dns snapshots restore example.com <snapshot-id> --yes`.

### Domains

```bash
hostinger domains portfolio list
hostinger domains portfolio get example.com
hostinger domains availability check --domain mybrand --tlds com,net   # metered separately from the 90 rpm budget
hostinger domains forwarding get example.com
```

| Command | Class | Note |
|---|---|---|
| `domains portfolio purchase … --yes` | **spends money** | Phase E gate |
| `domains portfolio authorization-code example.com` | **returns secret** | the EPP code lets anyone transfer the domain away; never print it in chat or logs |
| `domains portfolio update-nameservers --ns1 … --ns2 …` | mutating, no `--yes` | moves the whole zone elsewhere |
| `domains portfolio enable-lock` / `disable-lock --yes` | mutating / gated | keep the lock on except during a transfer |
| `domains portfolio enable-privacy-protection` | mutating | WHOIS privacy |
| `domains forwarding create --domain … --redirect-type … --redirect-url …` | mutating | |
| `domains forwarding delete [domain] --yes` | gated | |
| `domains whois list` / `get` / `create` / `delete` | mixed | WHOIS contact profiles |

***

## PHASE D — Hosting, WordPress, deploys (`hostinger-hosting-deployer`)

```bash
hostinger hosting websites list --all --jq '.data[].domain'   # without --all you get page 1 only
hostinger hosting orders list
hostinger wordpress installations list --domain example.com
hostinger wordpress plugins list-installed <username> <software>
```

### `hostinger up` replaces site files

`hostinger up` (alias `deploy`) uploads a directory and **replaces the site's
files on every deploy**. When the dry-run plan says `"overwritesContent": true`,
the real run needs `--yes`.

```bash
hostinger up ./dist --domain example.com --dry-run          # read the plan
hostinger up ./dist --domain example.com --yes --format json  # deploy, one JSON object
hostinger up ./dist --domain example.com --yes --no-wait      # returns buildUuid (Node.js)
hostinger hosting nodejs build example.com <build-uuid>       # poll the build
```

- Always excluded: `node_modules`, `.git`, `.env`, `.gitignore`. Add more in
  `.hostingerignore`. Issue #46 reported `up` deleting server files the user had
  asked to ignore, so test ignore rules on a staging site.
- Target resolution: the directory link (`hostinger link [domain]`, stored in
  `.hostinger/site.json`), `--domain`, or `HOSTINGER_DOMAIN`. **`up` never uses
  `default_domain`.** `.hostinger/` names the hosting account and is added to
  `.gitignore`. Do not commit it and do not rely on it in CI. Pass `--domain`
  explicitly.
- Node.js flags: `--type nodejs --app-type --entry-file --node-version
  --package-manager --runtime`. `--source git`. `-m` adds a message (≤ 500 chars).
  `--yes` also covers a WordPress database import.
- `up` never prompts without a TTY or with `CI`, `HOSTINGER_NONINTERACTIVE` or
  `--no-input` set.

CI deploys: `templates/github-actions-hostinger-up.yml`. Workflow YAML in general
→ `github-actions`. Setting the secret: `gh secret set HOSTINGER_API_TOKEN` →
`github-cli`.

### `hostinger preview` is public

`hostinger preview 3000 --ttl 24h` exposes a **local** port at a **public**
`*.hostingerpreview.com` URL. TTL is 1h to 7d (default 24h). It needs outbound
TCP 7844 (falls back to 443). It never shares ports 22, 3306, 5432, 6379 or 9229.
Anyone with the URL can reach your dev server, so treat it as a publication.

```bash
hostinger preview 3000 --json | jq -r 'select(.event == "ready") | .url'
# events: ready, reachable, paused, ended; exit 77/78 = sign-in refused / taken down
```

### Other hosting surfaces

`hosting websites create` (alias `start-setup`; mutating, no `--yes`),
`hosting websites delete [domain] --yes`, `wordpress litespeed-cache
purge-lite-speed` (**runs without confirmation**), `managed-apps`,
`agency-hosting`, `ecommerce`, `horizons`, `mail`, `reach`. Prefer the normal
commands over the `*-deprecated` variants (for example `hosting websites
create-deprecated`). `wordpress … jwt-token` returns a secret.

***

## PHASE E — Billing and the money gate (`hostinger-billing-guard`)

```bash
# Read-only
hostinger billing catalog list --category VPS
hostinger billing subscriptions list
hostinger billing payment-methods list
```

| Command | Gate in the CLI | Our gate |
|---|---|---|
| `billing orders create-purchase --items … --payment-method-id …` | **none** | human approval with item, price and payment method shown |
| `billing subscriptions renew` | **none** | human approval |
| `domains portfolio purchase … --yes` | `--yes` | human approval |
| `vps virtual-machines purchase … --yes` | `--yes` | human approval |
| `billing subscriptions enable-auto-renewal` / `disable-auto-renewal` | none / `--yes` | human approval (future charges) |
| `billing payment-methods set-default` / `delete` | none / `--yes` | human approval |
| `billing promotions claim` | none | human approval |
| `terraform apply` creating `hostinger_vps` | Terraform plan | plan review → `terraform-iac` |
| Ansible `hostinger.vps` `provision` | none | human approval |

Rules:

1. Run `python3 tools/hostinger_guard.py classify -- <args>` on every command an
   agent proposes. `spends-money` and `destructive` stop for a human. Anything
   unknown is treated as `mutating`.
2. Never retry a purchase. A `202`, a timeout or exit 1 on a purchase means "check
   `billing subscriptions list` and the orders", not "try again".
3. Budget the 90 rpm. A `--all` sweep across products can use the whole minute,
   and so can a second pipeline that shares the token.
4. Audit periodically with read-only GETs (`tools/hostinger-api-probe.sh`):
   subscriptions, auto-renewal state, payment methods.

***

## PHASE F — REST API, SDKs, MCP (`hostinger-mcp-api-integrator`)

### REST

- Base `https://developers.hostinger.com`, paths `/api/<product>/<version>/…`,
  header `Authorization: Bearer <token>`. OpenAPI:
  `https://developers.hostinger.com/openapi/openapi.json` (8.4.1). Source repo:
  `github.com/hostinger/api`.
- **Rate limit:** 90 requests/min per user (per IP when unauthenticated). On `429`,
  read `Retry-After` and the `RateLimit` / `X-RateLimit-*` headers. Some accounts
  have custom limits. Whether the CLI retries `429` on its own is
  **[UNVERIFIED]**: assume it does not.
- **Async:** `202 Accepted` means queued. Never resend it.
- **Errors:** JSON body plus `correlation_id` (also the `x-correlation-id`
  header). **[CONFLICT]** the docs say the error field is `message`, the spec says
  `error`. Parse both. Retry only `429`, `500` and `502`.
- **Pagination:** `page` (default 1), `per_page`. **[CONFLICT]** the docs say the
  default is 25 (max 100), the spec says 50. Pass `per_page` explicitly. VPS and
  e-commerce list endpoints take `page` only.

```bash
# GET-only probe; the token stays in env and never reaches argv
tools/hostinger-api-probe.sh --path /api/vps/v1/virtual-machines   # or: --endpoint vps-vms
```

`--path` accepts only the `--list` paths, paths under them, and DNS zone or snapshot paths
(`/api/dns/v1/zones/<domain>`); anything else needs `--allow-custom-path`. Secret-returning
paths are always refused.

### SDKs

`pip install hostinger-api`, `composer require hostinger/api-php-sdk`,
`npm install @hostinger/sdk`. The SDKs do **not** read the token from the
environment automatically. Pass it explicitly from your secret source.

### Official MCP server

Two ways to run it (details in MCP SURFACE below):

```bash
# Hosted, OAuth 2.1 — no token in any file
claude mcp add --transport http hostinger https://mcp.hostinger.com
```

```json
{"mcpServers": {"hostinger": {"command": "npx", "args": ["-y", "@hostinger/mcp"],
  "env": {"HOSTINGER_API_TOKEN": "<from secret manager — never commit>"}}}}
```

Other integrations: `ai-router` (CLI group for AI Router keys, budget, models,
usage), `agent-readiness` (checks and scans for a domain), n8n node
`n8n-nodes-hostinger-api`, Postman workspace `postman.com/hostinger-api`, the docs
MCP `https://docs.hostinger.com/~gitbook/mcp` and `https://docs.hostinger.com/llms.txt`,
and the agent skills repo `github.com/hostinger/hostinger-agent-skills`.

***

## TROUBLESHOOTING

| Symptom | Likely cause | Action |
|---|---|---|
| `command not found: hostinger` | not installed, or `~/.local/bin` not on PATH | install (Phase A); `export PATH="$HOME/.local/bin:$PATH"`; `tools/hostinger-doctor.sh` exits 2 |
| `command not found: hapi` in old scripts | binary renamed | use `hostinger`; rename `HAPI_*` to `HOSTINGER_*` |
| **CLI hangs with no credentials, even with `--no-input`** | observed 2026-12-13 with v9.5.1 on this machine: hung > 120 s instead of exiting 3 | pre-check `HOSTINGER_API_TOKEN` or `auth status` before calling; wrap every call in `timeout`; exit 124 = hang |
| Exit 3 / HTTP 401 | token missing, expired, revoked or mistyped; also 403 | `hostinger auth status`; rotate in hPanel; check that a stale `api_token` in config is not overriding a fresh sign-in |
| Signed in with `auth login` but requests still fail | a static `api_token` wins over OAuth | `hostinger config unset api_token` (or unset the env var) |
| Exit 2 `"<cmd>" needs confirmation; pass --yes …` | gated command run non-interactively | get human approval, then add `--yes`; nothing was sent |
| Exit 2 for other reasons | unknown flag, bad JSON in `--zone`/`--items`, renamed command after an upgrade | `hostinger <group> --help`; validate the JSON |
| Exit 4 | wrong VM ID, domain or order | `list` first |
| Exit 5 / HTTP 422 | validation; the message names the flag | fix the flag value |
| Exit 1 after `--wait` | action failed or `--wait-timeout` (default 10m) expired | `get` the resource; do **not** resend (202 semantics) |
| HTTP 429 | > 90 rpm across every user of the token | honour `Retry-After`; serialise; stop `--all` sweeps |
| Script got a table instead of JSON | `format` set in config | always pass `--format json` |
| `--all` missing → partial lists | default is page 1 only | add `--all` or loop `--page` |
| DNS records vanished after `records update` | `--overwrite` defaults to true | `dns snapshots restore <domain> <id> --yes` after approval; next time use `--overwrite=false` and `dns-diff` |
| Site files missing after `up` | `up` replaces content; issue #46 (ignore rules) | redeploy the full build; check `.hostingerignore`; use a staging site |
| `up` deployed to the wrong site | relied on `.hostinger/site.json` or expected `default_domain` | pass `--domain` explicitly |
| `preview` exits 77 / 78 | not signed in or refused / preview taken down | `hostinger auth login`; restart |
| `preview` never reaches `ready` | outbound TCP 7844 and 443 blocked | open egress or use another network |
| MCP server does not start | Node too old (**[CONFLICT]** docs say ≥ 20, README says 24), `npx` not on the client's PATH | use Node 24; register by absolute path (MCP SURFACE) |
| Help text shows `REDACTED` instead of `__REDACTED__` | issue #59 (help drops double underscores) | read the docs page for the literal value |
| Error output disagrees with docs (exit 1 vs 2–5) | stale errors page [CONFLICT] | trust the exit-code table above |

Report API problems with the `Correlation ID`. CLI bugs go to
`hostinger/public-api-generator` (the CLI repo does not accept pull requests).

***

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do instead |
|---|---|---|
| `hostinger config set api_token hpt_…` with the value in argv | lands in shell history and process list | `config set api_token` with no value (hidden prompt), or `op run` |
| Pasting the token into chat or an MCP JSON that gets committed | full-account compromise; there are no scopes | hosted OAuth MCP, or env injected at launch |
| `dns records update … --zone @z.json` with the default overwrite | deletes matching records silently | `--overwrite=false`, snapshot list, `dns-diff`, `--dry-run` |
| Retrying a purchase or a `202` action on timeout | double charge, double action | check state with `list` / `get` |
| Agent allowed `execute-write` / `execute-destructive` MCP tools by default | one prompt injection can wipe a VPS or buy things | allow-list `search`, `execute-read`, `multi-execute-read` |
| `hostinger up` straight to production from a laptop | replaces every file; ignore-rule bugs | CI with a pinned version, `--dry-run` plan, staging first |
| Scripts without `--no-input`, credential pre-check and `timeout` | hangs CI (observed with v9.5.1) | the safe scripting skeleton in Phase A |
| Parsing table output | changes with TTY and config | `--format json --jq …` |
| Pinning nothing in CI | several releases a day can rename commands | `HOSTINGER_VERSION=9.5.1` and re-test on bump |
| `vps virtual-machines set-root-password --root-password …` | password in argv and history; no confirmation | SSH keys via `public-keys create` |
| `hostinger preview` on a dev server with secrets or admin panels | public URL | expose only what you would publish |
| Printing `domains portfolio authorization-code` output in logs | EPP code lets anyone transfer the domain | handle it like a password |
| `terraform apply` without reading the plan | creating `hostinger_vps` buys a VPS | `terraform plan`, human review (→ `terraform-iac`) |

***

## PRE-DONE VERIFICATION CHECKLIST

- [ ] `hostinger version` checked against the pin; `--help` re-checked for every command used after an upgrade.
- [ ] `hostinger auth status` shows the intended credential source. No token in argv, chat, logs, commits or MCP JSON.
- [ ] Every proposed command classified with `hostinger_guard.py classify`. `spends-money`, `destructive` and `returns-secret` were approved by a human in this conversation.
- [ ] `--dry-run` shown before each mutation.
- [ ] DNS changes: snapshot listed, `dns-diff` reviewed, `--overwrite=false` unless a full replace was approved.
- [ ] VPS changes: snapshot or backup confirmed before restore, recreate or firewall replace; SSH access still works after firewall changes.
- [ ] Deploys: `up --dry-run` plan read; `--domain` explicit; `.hostinger/` not committed.
- [ ] Automation: `--no-input`, `--format json`, credential pre-check, `timeout`, pinned CLI version, token from secrets.
- [ ] No `202` action resent; `429` handled with `Retry-After`.
- [ ] MCP: read-only allow-list in place; per-product binary if the agent only needs one product; registered by absolute path.
- [ ] `tools/hostinger-selftest.sh` passes after edits to `tools/`.

***

## REFERENCE

### tools/ (read-only, stdlib only)

| Tool | Usage |
|---|---|
| `tools/hostinger-doctor.sh` | `tools/hostinger-doctor.sh` checks the CLI on PATH and version against the pin, `auth status` (labels only, values `[redacted]`), which credential wins, `~/.hostinger.yaml` mode (warns if not 0600) and key names, legacy `~/.hapi.yaml` / `HAPI_*`. `API_TOKEN` (MCP-only) and an expired OAuth file warn but do not count as CLI credentials; `auth status` runs only with a static token or an unexpired OAuth sign-in. Every call is timeout-wrapped (`HOSTINGER_DOCTOR_TIMEOUT` 1-300 s, default 15; the whole process group is killed). Exit 0 ok / 2 CLI missing / 3 no credentials / 4 warnings / 64 usage. |
| `tools/hostinger-api-probe.sh` | `tools/hostinger-api-probe.sh [--endpoint NAME]… [--path /api/…] [--allow-custom-path] [--max-time 1-300]` sends GET-only probes to a fixed allow-list (`--list`; `--path` limited to that prefix allow-list plus DNS zone/snapshot paths unless `--allow-custom-path`; secret-returning paths always refused) with `HOSTINGER_API_TOKEN` from env (never argv, never printed). curl runs with `-q` (ignores `~/.curlrc`), https-only redirects off; curl errors print only the exit code, API messages are reduced to 200 printable bytes. Prints status, `RateLimit*` / `Retry-After` headers and counts. Refuses non-GET. Exit 0 ok / 1 probe failed / 3 no token / 5 rate-limited (429) / 64 usage. |
| `tools/hostinger_guard.py classify` | `python3 tools/hostinger_guard.py classify -- vps virtual-machines recreate 123` prints `read-only`, `mutating`, `destructive`, `spends-money` or `returns-secret` with a reason. It skips the values of global flags (`--config`, `--domain`, `-o`/`--format`, `--jq`, `--order-id`, `--username`, `--flag=value`), stops at `--`, honours help only as the first word or a `-h`/`--help` flag, calls a command read-only only when its last word is a read verb, and matches destructive verbs inside hyphenated words. Output shows only the matched command words, never argument values (tokens, passwords). Unknown commands give `mutating` (fail-safe). Exit 0 / 10 / 11 / 12 / 13 respectively, 64 usage. |
| `tools/hostinger_guard.py scan-config` | `python3 tools/hostinger_guard.py scan-config [paths…]` finds plaintext Hostinger tokens in `~/.hostinger.yaml`, MCP client configs (`~/.claude.json`, `.mcp.json`, Claude Desktop, Cursor) and `.env`. Keys match in any case and when nested or dotted; values under 4 characters, `${VAR}` references and filler words count as placeholders. Each file is opened once (symlink resolved, `O_NOFOLLOW`) with an 8 MiB cap. Reports file, key name and mode only, never values. |
| `tools/hostinger_guard.py dns-diff` | `python3 tools/hostinger_guard.py dns-diff --current current.json --desired desired.json` is an offline diff that flags the deletions `records update --overwrite=true` would cause, including disabled records (flagged `[disabled]`). |
| `tools/hostinger_guard.py mcp-allowlist` | `python3 tools/hostinger_guard.py mcp-allowlist` prints the read-only MCP tool allow-list snippet. `--server` must match `^[A-Za-z0-9_-]{1,64}$` (else exit 64). |
| `tools/hostinger_mcp_server.py` | stdio MCP server `hostinger-guard` with tools `classify_command`, `scan_config`, `dns_diff`, `mcp_allowlist`, `doctor`. `HOSTINGER_GUARD_ROOT` is required (not `/` or `$HOME`; the server exits 2 otherwise); file arguments are confined to it, opened once with `O_NOFOLLOW`, ≤ 1 MiB; request lines over 1 MiB are rejected. The `doctor` tool runs in its own process group and is killed as a group on timeout. It never calls the API with mutating verbs. |
| `tools/hostinger-selftest.sh` | `tools/hostinger-selftest.sh` runs `bash -n`, `py_compile`, classify fixtures, a scan-config fixture (asserts the fake token is not echoed), a dns-diff fixture, MCP initialize + tools/list, and the token-less fail-fast check. |

### templates/

| Template | Usage |
|---|---|
| `templates/hostinger.yaml.example` | copy to `~/.hostinger.yaml`, `chmod 600`; keeps `api_token` empty (use env or the hidden prompt) |
| `templates/mcp-hostinger-readonly.json` | hosted (OAuth) and local (`npx @hostinger/mcp`) client configs plus the read-only tool allow-list |
| `templates/github-actions-hostinger-up.yml` | CI deploy: pinned CLI, token from `secrets.HOSTINGER_API_TOKEN`, `--no-input`, `timeout-minutes`, dry-run plan then `up --yes` (replaces site files) |
| `templates/dns-records.desired.example.json` | desired zone for `dns-diff` and `records validate` / `update --overwrite=false --zone @…` |
| `templates/terraform-vps.example.tf` | minimal provider pin; **apply purchases a VPS** |
| `templates/ansible-vps-readonly.yml` | inventory with `hostinger.vps.*_info` modules only |

***

## MCP SURFACE

### Official Hostinger MCP

| Variant | How | Auth | Notes |
|---|---|---|---|
| Hosted | `claude mcp add --transport http hostinger https://mcp.hostinger.com`, or `{"mcpServers":{"hostinger":{"url":"https://mcp.hostinger.com"}}}` | OAuth 2.1 in the browser | no token in any file; preferred |
| Local stdio | `npx -y @hostinger/mcp` (`@hostinger/mcp@10.5.3`) | `HOSTINGER_API_TOKEN` env, or `npx -y @hostinger/mcp --login` (credentials in `~/.config/hostinger-mcp/credentials.json`, 0600; `--logout` removes them) | Node ≥ 20 per docs/npm, **[CONFLICT]** README says 24 |
| Local HTTP | `npx -y @hostinger/mcp --http` → `127.0.0.1:8100` (`--host`, `--port`) | **requires** `HOSTINGER_API_TOKEN` | never bind `0.0.0.0` on a shared host |

**Seven tools:** `search`, `execute-read`, `execute-write`, `execute-destructive`,
`multi-execute-read`, `multi-execute-write`, `multi-execute-destructive` (multi
tools take ≤ 20 operations). Each tier refuses operations riskier than its own
level. They cover about 372 API operations.

**There is no `--read-only` flag.** Enforce read-only in the **client
allow-list**: allow only `search`, `execute-read` and `multi-execute-read`. Run
`python3 tools/hostinger_guard.py mcp-allowlist` for the snippet, and see
`templates/mcp-hostinger-readonly.json`.

**Shrink the blast radius with per-product binaries.** Use them when the agent
only needs one product:

```json
{"mcpServers": {"hostinger-dns": {"command": "/abs/path/to/node",
  "args": ["/abs/path/to/npm-root/@hostinger/mcp/<bin>", "..."],
  "env": {"HOSTINGER_API_TOKEN": "<injected at launch>"}}}}
```

The documented `npx` form is
`"args": ["-y", "--package=@hostinger/mcp", "hostinger-vps-mcp"]`. Binaries:
`hostinger-{hosting,agency-hosting,wordpress,domains,dns,mail,vps,gpu,ecommerce,reach,billing,horizons,ai-router,managed-apps,agent-readiness,feedback}-mcp`.
VPS purchase lives in the `vps` binary, so a DNS-only agent should get
`hostinger-dns-mcp`, not `hostinger-vps-mcp`.

**Register by absolute path.** The README recommends absolute paths over `npx`
because GUI clients often lack your shell's PATH. Get them with
`node -p process.execPath` and `npm root -g`.

**Token hygiene.** The Hostinger Connector writes the token in **plaintext** into
editor MCP configs. Run `python3 tools/hostinger_guard.py scan-config` to find
them, prefer the hosted OAuth variant, and move tokens to `op run` → `1password`.

**Blast-radius doctrine.** Follow `../../operations/agentic-k8s-ops/`: an agent
gets the smallest read-only surface by default, and every write or destructive
tool call needs a human approval step outside the model's control. For Hostinger
that means one token equals the whole account, so restrict the tool allow-list,
the product binary and the approval path, because the token itself cannot be
scoped.

### `hostinger-guard` (this skill's MCP server)

A stdlib-only, read-only helper. It never sends a mutating request to Hostinger.

| Tool | Wraps | Returns |
|---|---|---|
| `classify_command` | `hostinger_guard.py classify` | risk class + reason for a proposed `hostinger` command |
| `scan_config` | `hostinger_guard.py scan-config` | files, key names and modes holding plaintext tokens (never values) |
| `dns_diff` | `hostinger_guard.py dns-diff` | records that would be deleted, added or changed |
| `mcp_allowlist` | `hostinger_guard.py mcp-allowlist` | read-only allow-list snippet |
| `doctor` | `hostinger-doctor.sh` | install/auth/config health |

Register it yourself (user scope; run this in your own terminal):

```bash
claude mcp add --scope user -e HOSTINGER_GUARD_ROOT=<abs path to a project dir> hostinger-guard \
  -- python3 <abs path>/platform-engineering/hostinger/tools/hostinger_mcp_server.py
```

`HOSTINGER_GUARD_ROOT` is required: file arguments are confined to that directory tree. The
server refuses to start (exit 2) without it, or when it is `/` or `$HOME`.

***

## SUBAGENT ORCHESTRATION

All agents inspect read-only by default. Every mutation, purchase, restore,
deploy and secret retrieval is a separate, human-approved action.

| Agent | Phase | Invoke when | Hands off to |
|---|---|---|---|
| `hostinger-cli-operator` | A | install, upgrade, `hapi` migration, auth and precedence, config, global flags, exit codes, CI scripting, 90 rpm budget | B–E for product work; `1password` for token storage; `github-actions` for workflow YAML |
| `hostinger-vps-operator` | B | VM inventory, power, firewall, SSH keys, post-install scripts, snapshots, backups, recovery, Docker projects, recreate, Terraform/Ansible for VPS | `hostinger-billing-guard` for purchases; `terraform-iac` for module/state/plan; `k3s` for Kubernetes on the VM |
| `hostinger-domains-dns-engineer` | C | DNS records, zone overwrite, DNS snapshots and restore, domain availability, portfolio, nameservers, lock, privacy, forwarding, WHOIS, EPP code | `hostinger-billing-guard` for domain purchases; `hostinger-hosting-deployer` when DNS points at a hosted site |
| `hostinger-hosting-deployer` | D | websites, WordPress, `up` / `link` / `unlink`, `.hostinger/site.json`, `.hostingerignore`, `preview`, managed apps, agency hosting, e-commerce, Horizons, mail, Reach | `github-actions` + `github-cli` for CI and secrets; `hostinger-domains-dns-engineer` for DNS |
| `hostinger-billing-guard` | E | anything that could charge money; catalog, orders, subscriptions, auto-renewal, payment methods; never-retry-202 and rate-budget audits | the product agent once the human approves |
| `hostinger-mcp-api-integrator` | F | REST calls, OpenAPI, SDKs, official MCP (hosted vs local, allow-list, per-product binaries, absolute paths), `hostinger-guard` MCP, `ai-router`, `agent-readiness`, n8n, Postman | `1password` for injecting the token; `hostinger-cli-operator` for CLI-side fixes |

Typical flow: `hostinger-cli-operator` (doctor, auth) → product agent (B, C or D)
proposes commands → `hostinger_guard.py classify` → `hostinger-billing-guard` for
anything `spends-money` → human approval → `--dry-run` → execute → read-only
verification.

***

## REFERENCES

Hostinger documentation and sources used for this skill:

- https://docs.hostinger.com/api-reference/cli
- https://docs.hostinger.com/api-reference/cli-scripting
- https://docs.hostinger.com/api-reference/cli-preview
- https://docs.hostinger.com/api-reference/overview
- https://docs.hostinger.com/api-reference/pagination
- https://docs.hostinger.com/api-reference/errors
- https://docs.hostinger.com/api-reference/endpoints
- https://docs.hostinger.com/api-reference/sdks
- https://docs.hostinger.com/api-reference/tools
- https://docs.hostinger.com/api-reference/support
- https://docs.hostinger.com/getting-started/overview
- https://docs.hostinger.com/getting-started/hostinger-mcp-server
- https://docs.hostinger.com/account/security
- https://docs.hostinger.com/vps/automation
- https://docs.hostinger.com/llms.txt
- https://docs.hostinger.com/api-reference/llms.txt
- https://docs.hostinger.com/~gitbook/mcp
- https://developers.hostinger.com/openapi/openapi.json
- https://www.hostinger.com/support/11679133-how-to-use-hostinger-api-cli/
- https://github.com/hostinger/api-cli (and `docs/` in that repo)
- https://github.com/hostinger/mcp
- https://github.com/hostinger/api
- https://github.com/hostinger/terraform-provider-hostinger
- https://github.com/hostinger/ansible-collection-hostinger
- https://github.com/hostinger/hostinger-agent-skills
- https://www.npmjs.com/package/@hostinger/mcp
- https://registry.terraform.io/providers/hostinger/hostinger
- https://galaxy.ansible.com/ui/repo/published/hostinger/vps/
- https://pypi.org/project/hostinger-api/
- https://packagist.org/packages/hostinger/api-php-sdk

Structural example: https://github.com/avbel/ai-skills. It has no Hostinger skill;
only the layout (skill + agents + tools) was borrowed.
