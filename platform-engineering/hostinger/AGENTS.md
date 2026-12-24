<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-13 | DEEPINIT: 2026-12-13 -->

# hostinger

**Parent context:** `../AGENTS.md`

## Purpose

Skill for **operating Hostinger through its official CLI, REST API and MCP server**. It covers the full loop: CLI install and auth (brew / `install.sh` / `install.ps1`, OAuth `auth login` vs `HOSTINGER_API_TOKEN`, `~/.hostinger.yaml` + `HOSTINGER_*` env, `hapi` migration, global flags, exit codes, CI scripting), VPS (`vps` group: VMs, firewall, SSH keys, post-install scripts, snapshots and backups, Docker projects, recovery), domains and DNS (portfolio, availability, forwarding, WHOIS, lock, nameservers, transfers, `dns records`, zones, snapshots, change review), hosting and deploy (`hosting`, `wordpress`, `up` / `link` / `unlink`, `preview`), billing (catalog, orders, subscriptions, payment methods, the money gate) and the REST API / MCP surface (Bearer auth, 429 handling, 202 async, SDKs, hosted vs local MCP, read-only allow-list). Versions pinned: Hostinger CLI 9.5.1, OpenAPI 8.4.1, `@hostinger/mcp` 10.5.3, Terraform `hostinger/hostinger` 0.1.23, Ansible `hostinger.vps` 1.0.1 (last verified 2026-12-13).

## Key Files

| File | Description |
|------|-------------|
| `SKILL.md` | The skill: CORE PRINCIPLES, Phases A-F (CLI, VPS, domains + DNS, hosting deploy, billing guard, REST API + MCP), tools, anti-patterns and the pre-done checklist |

## Subdirectories

| Directory | Purpose |
|-----------|---------|
| `templates/` | Copy-ready examples: `hostinger.yaml.example`, `mcp-hostinger-readonly.json`, `github-actions-hostinger-up.yml`, `dns-records.desired.example.json`, `terraform-vps.example.tf`, `ansible-vps-readonly.yml` (see `templates/AGENTS.md`) |
| `tools/` | Read-only doctor, API probe, guard CLI, MCP server and self-test (see `tools/AGENTS.md`) |

## For AI Agents

### Working In This Directory

- Read `SKILL.md` before acting; check `hostinger --version` and the pinned versions in the frontmatter first.
- **Changes are gated.** Classify every command with `tools/hostinger_guard.py classify -- <args>` first. Never run a mutating, destructive, spends-money or returns-secret command without explicit human approval of the exact command.
- Never print, echo or log a token; never pass a token in argv. Tokens come from the environment (use `op run` for 1Password).
- Never retry a `202` response; poll or inspect state instead. Wrap every API-touching command in a credential pre-check and a `timeout` (with no credentials the CLI hangs).
- Every fact in `SKILL.md` must trace to the official Hostinger docs and OpenAPI spec. Do not invent commands, flags, endpoints or versions; when sources disagree, record the conflict.
- Tool names and exit codes in `SKILL.md` must match `tools/`; change both together.
- Tables: escape `|` inside cells as `\|`. Keep code fences balanced.

### Testing Requirements

```bash
./scripts/validate-skills.sh                                              # from the repo root; 0 = pass
yq --front-matter=extract '.description | type' platform-engineering/hostinger/SKILL.md   # must print !!str
bash platform-engineering/hostinger/tools/hostinger-selftest.sh
bash -n platform-engineering/hostinger/tools/*.sh
python3 -m py_compile platform-engineering/hostinger/tools/*.py
```

### Common Patterns

- Phase owners: A `hostinger-cli-operator`, B `hostinger-vps-operator`, C `hostinger-domains-dns-engineer`, D `hostinger-hosting-deployer`, E `hostinger-billing-guard`, F `hostinger-mcp-api-integrator`.
- Classify before mutate; `hostinger-billing-guard` gates anything that spends money.
- `--dry-run` first; DNS changes go through `hostinger_guard.py dns-diff` before `dns records update`.
- Verification is `tools/hostinger-doctor.sh` exit code (0 ok, 2 CLI missing, 3 no credentials, 4 warnings, 64 usage).

## Companion Subagents

Defined in `../../.claude/agents/`:

| Agent | Phase |
|-------|-------|
| `hostinger-cli-operator` | A - install, auth, config, global flags, exit codes, CI scripting, doctor |
| `hostinger-vps-operator` | B - VPS lifecycle, firewall, SSH keys, snapshots, backups, Docker projects |
| `hostinger-domains-dns-engineer` | C - domains, WHOIS, nameservers, transfers, DNS records and change review |
| `hostinger-hosting-deployer` | D - hosting, WordPress, `up` / `link` deploys, preview, mail |
| `hostinger-billing-guard` | E - catalog, orders, subscriptions, money gate, rate-limit budget |
| `hostinger-mcp-api-integrator` | F - REST API, SDKs, MCP allow-list, config scan, guard MCP server |

## Dependencies

### Internal

- `../../scripts/validate-skills.sh` - frontmatter / fence / metadata checks.
- `../../README.md` - skill table entry and badge.
- `../../.claude/agents/hostinger-*.md` - the six companion agents (see `../../.claude/agents/AGENTS.md`).
- Sibling skills: `../terraform-iac`, `../github-actions`, `../k3s` (k3s on a Hostinger VPS), `../1password`, `../github-cli`.

### External

- Hostinger CLI 9.5.1, `python3` (stdlib only), `curl`; optionally `jq` and `yq`.
- A Hostinger API token (`HOSTINGER_API_TOKEN`) or OAuth login; rate limit 90 requests per minute per user.
- Optional MCP: `@hostinger/mcp` 10.5.3 (read-only allow-list) and the local `hostinger-guard` server (`tools/hostinger_mcp_server.py`).

## Manual Notes

<!-- MANUAL: -->
