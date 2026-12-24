<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# asaas-api

**Parent context:** `../AGENTS.md`

## Purpose
Integration playbook for the **Asaas API (v3)** — Brazilian payments / banking-as-a-service. Centers on the boleto issuing flow (lookup-before-POST, customer dedupe, `POST /v3/payments`, `identificationField`), the custom `access_token` header, sandbox vs production, soft-delete semantics, rate/quota limits, the webhook receiver (`asaas-access-token`, idempotency by `event.id`, queue interruption after 15 failures), and a Go adapter blueprint.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name`, `description`, `license`, `compatibility`, `metadata.domain`, `metadata.platform`, `metadata.protocol`, `metadata.pattern`, `metadata.region`) and body |
| `references/api-reference.md` | Endpoint catalog, field tables, webhook events, error envelope, extended surface (sub-accounts, transfers, balance, anticipation) |
| `references/go-integration.md` | Go adapter blueprint — port, worker, HTTP client, test matrix, webhook receiver, sub-account model |

## Subdirectories
- `references/` — long-form companions to `SKILL.md`, loaded on demand.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- Never add real API keys, tokens, CPF/CNPJ or e-mail addresses; use placeholders (`<ASAAS_API_KEY>`, `<cnpj-digits-only>`, `billing@example.com`).
- Mark anything the vendor docs do not state as **not documented**, and measured behaviour as **observed**; do not invent API facts.
- Add new lessons to the existing sections (non-negotiables, anti-patterns, checklist) instead of new top-level sections.

### Testing Requirements
- `scripts/validate-skills.sh` covers `integrations/` — frontmatter, a non-empty body, and an even number of code fences.
- Keep the folded `description: >-` block and check that `yq '.description' SKILL.md` returns a string (`yq '.description | type'` → `!!str`).

### Common Patterns
- Read-first, lookup before write; sibling skills are referenced by name, not duplicated.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- Sibling skills: `serasa-api`, `cenprot-api`.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
