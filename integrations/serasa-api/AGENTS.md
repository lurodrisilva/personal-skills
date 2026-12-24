<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# serasa-api

**Parent context:** `../AGENTS.md`

## Purpose
Integration playbook for **Serasa Experian**, the Brazilian PJ credit bureau — Consulta CNPJ, Score Positivo PJ (0–1000), negativações, "Serasa Recomenda", Score e Atributos via API, the two API generations (REST developer portal vs legacy SOAP), usuário/senha auth over TLS 1.2+, contract-only pricing, and a Go `CreditBureau` port/adapter blueprint where the fallback to a second bureau lives in the use case.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name`, `description`, `license`, `compatibility`, `metadata.domain`, `metadata.platform`, `metadata.protocol`, `metadata.pattern`, `metadata.region`) and body |
| `references/api-reference.md` | Product catalog, REST-vs-SOAP map, protocol codes, auth/transport model, pricing posture, error mapping |
| `references/credit-integration.md` | `CreditBureau` port, domain credit signal, Go adapter blueprint, use-case fallback, config, test matrix |

## Subdirectories
- `references/` — long-form companions to `SKILL.md`, loaded on demand.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- Never add real credentials, CNPJ/CPF or bureau payloads; use fake or masked fixtures.
- Wire details are contract-gated: keep them marked **(confirm)** until verified; do not invent endpoints or field names.
- Add new lessons to the existing sections (non-negotiables, anti-patterns, checklist) instead of new top-level sections.

### Testing Requirements
- `scripts/validate-skills.sh` covers `integrations/` — frontmatter, a non-empty body, and an even number of code fences.
- Keep the folded `description: >-` block and check that `yq '.description' SKILL.md` returns a string (`yq '.description | type'` → `!!str`).

### Common Patterns
- One port, two adapters; orchestration in the use case; fail closed; sibling skills are referenced by name, not duplicated.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- Sibling skills: `cenprot-api`, `asaas-api`.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
