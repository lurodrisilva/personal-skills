<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-13 | DEEPINIT: 2026-12-13 -->

# templates

**Parent context:** `../AGENTS.md`

## Purpose

Copy-ready config files that the Hostinger `SKILL.md` phases point at. Each one is a starting point that a human reviews and edits. Nothing here is applied automatically and no file holds a real credential: the Hostinger API token has no scopes, so a leaked token controls the whole account, including purchases.

## Key Files

| File | Description |
|------|-------------|
| `hostinger.yaml.example` | Template for `~/.hostinger.yaml` (`api_url`, `format`, `no_input`, commented `default_domain`). `api_token` stays unset: use `HOSTINGER_API_TOKEN` or the hidden prompt of `hostinger config set api_token`. Copy, then `chmod 600` (Phase A) |
| `mcp-hostinger-readonly.json` | MCP client config for the official server: hosted `https://mcp.hostinger.com` (OAuth) or local `npx -y @hostinger/mcp`, plus the read-only allow-list `search`, `execute-read`, `multi-execute-read`. The server has no `--read-only` flag (Phase F) |
| `github-actions-hostinger-up.yml` | CI deploy with `hostinger up`: CLI pinned to 9.5.1, token from `secrets.HOSTINGER_API_TOKEN`, `--no-input`, credential pre-check, `timeout` and `timeout-minutes`, dry-run plan before `--yes`. `up` replaces the site's files (Phase D) |
| `dns-records.desired.example.json` | Desired zone (`zone` array in the `--zone` shape) for `hostinger_guard.py dns-diff` and `dns records validate` / `update --overwrite=false` (Phase C) |
| `terraform-vps.example.tf` | Provider pin `hostinger/hostinger` 0.1.23, Terraform >= 1.3, with the `hostinger_vps` resource commented out. **Applying a `hostinger_vps` purchases a VPS** (Phase B/E) |
| `ansible-vps-readonly.yml` | Read-only inventory playbook using only `hostinger.vps.*_info` modules (collection 1.0.1). Module parameters must be checked with `ansible-doc` first (Phase B) |

## For AI Agents

### Working In This Directory
- Keep the pins (CLI `9.5.1`, `@hostinger/mcp@10.5.3`, provider `0.1.23`, collection `1.0.1`) in step with the `SKILL.md` metadata, and update them together.
- Never put real tokens, EPP codes or payment IDs here. Use obvious placeholders (`<DOMAIN>`, `<INJECT_AT_LAUNCH>`, `example.com`, `192.0.2.0/24`).
- Do not invent Terraform arguments or Ansible module parameters. They were not verified, so the templates stay minimal; read the registry docs or `ansible-doc` before adding any.
- JSON files carry their header in `_comment` keys. Tell users to delete them if their client rejects unknown keys.
- Never add a purchase, `recreate`, `provision` or `reinstall` step to a template. Those are human-gated (Phase E).
- Do not add a `SKILL.md` here: the validator and the README badge count every `SKILL.md`.

### Testing Requirements
- `yq '.' platform-engineering/hostinger/templates/*.yml platform-engineering/hostinger/templates/hostinger.yaml.example >/dev/null` (YAML parses).
- `python3 -m json.tool <file> >/dev/null` for each `*.json` file.
- `terraform fmt -check terraform-vps.example.tf` if Terraform is installed. Never run `terraform apply` on it.
- `python3 ../tools/hostinger_guard.py dns-diff --current <current.json> --desired dns-records.desired.example.json` to exercise the DNS template.
- `./scripts/validate-skills.sh` from the repo root.

## Dependencies

### Internal
- `../SKILL.md` (phases that reference each template), `../tools/hostinger_guard.py` (`dns-diff`, `mcp-allowlist`), and the `.claude/agents/hostinger-*` agents.
- `platform-engineering/terraform-iac`, `platform-engineering/github-actions` and `security/1password` own Terraform discipline, workflow YAML and secret injection.

### External
- `hostinger` CLI 9.5.1, `@hostinger/mcp` 10.5.3 (Node), Terraform >= 1.3 with `hostinger/hostinger` 0.1.23, Ansible `hostinger.vps` 1.0.1 (ansible-core >= 2.13).

## Manual Notes

<!-- MANUAL: -->
