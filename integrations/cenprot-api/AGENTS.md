<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# cenprot-api

**Parent context:** `../AGENTS.md`

## Purpose
Integration playbook for the national protest lookup (**CenProt / IEPTB**) via **Direct Data** (`GET /api/ProtestosOnline`) — token auth, sync vs async modes, the protest signal (flag, count, values, per-state breakdown), pay-per-use pricing, PII/LGPD handling, and a Go adapter blueprint for the protest-registry half of a `CreditBureau` port.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name`, `description`, `license`, `compatibility`, `metadata.domain`, `metadata.platform`, `metadata.protocol`, `metadata.pattern`, `metadata.region`) and body |
| `references/api-reference.md` | Data source vs access path, endpoint, request params, response shape, sync/async, pricing, portals and resellers |
| `references/credit-integration.md` | `CreditBureau` port placement, Go adapter blueprint, config, test matrix, gotchas |

## Subdirectories
- `references/` — long-form companions to `SKILL.md`, loaded on demand.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- Never add a real token, CPF/CNPJ or protest record; use placeholders (`<cnpj-digits-only>`, `$DIRECTD_TOKEN`).
- Parameter and field names are provider-defined: keep them marked **(confirm)** until verified; do not invent API facts.
- Add new lessons to the existing sections (non-negotiables, anti-patterns, checklist) instead of new top-level sections.

### Testing Requirements
- `scripts/validate-skills.sh` covers `integrations/` — frontmatter, a non-empty body, and an even number of code fences.
- Keep the folded `description: >-` block and check that `yq '.description' SKILL.md` returns a string (`yq '.description | type'` → `!!str`).

### Common Patterns
- Adapter answers one question; orchestration in the use case; signal, not verdict; sibling skills are referenced by name, not duplicated.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- Sibling skills: `serasa-api`, `asaas-api`.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
