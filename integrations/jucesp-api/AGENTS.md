<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# jucesp-api

**Parent context:** `../AGENTS.md`

## Purpose
JUCESP integration playbook covering registry data access options, field mapping, onboarding validation flow, and the unconfirmed wire-level details that must be checked against live documentation.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | Skill definition: non-negotiables, API fundamentals, flows, errors, Go integration, compliance, anti-patterns, checklist |
| `references/api-reference.md` | Endpoint and field catalog (wire-level items marked confirm) |
| `references/onboarding-integration.md` | Onboarding validation flow and adapter blueprint |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `references/` | Deep-dive reference documents loaded on demand from SKILL.md |

## For AI Agents

### Working In This Directory
- Keep content generic: no organization names, account IDs, hostnames, IPs, channel names, or real personal/company identifiers. Use placeholders such as `<cnpj>` and `example.com`.
- Add new lessons to the existing sections of `SKILL.md` instead of creating parallel sections.
- Keep vendor facts verifiable: link public vendor documentation and retain "confirm against live docs" caveats where a detail is unverified.
- Never put real credentials, tokens, or secrets in examples.

### Testing Requirements
- `scripts/validate-skills.sh` covers `integrations/`: it checks frontmatter, a non-empty body, and an even number of code fences.
- Keep the folded `description: >-` form; `yq '.description | type'` must print `!!str`.

### Common Patterns
- Body order: non-negotiables, when to use, API fundamentals, flows, errors, testing, Go integration, compliance, anti-patterns, checklist, references.
- Outbound adapter pattern: the application layer owns the port, the adapter lives under `adapter/outbound/<vendor>`.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` - validator
- `../../README.md` - skill table row

### External
- None at runtime - this skill is documentation.

## Manual Notes

<!-- MANUAL: Any manually added notes below this line are preserved on regeneration -->
