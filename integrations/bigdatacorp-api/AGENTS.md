<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# bigdatacorp-api

**Parent context:** `../AGENTS.md`

## Purpose
BigDataCorp Plataforma datasets-on-demand API — two-header auth (`AccessToken` + `TokenId`), cost model of calls × datasets, company/QSA/relationship/compliance datasets, aggregator-vs-official-source boundary against Serpro, and a generic Go adapter blueprint.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name`, `description`, `license`, `compatibility`, `metadata.domain`, `metadata.platform`, `metadata.protocol`, `metadata.pattern`, `metadata.region`) and body |
| `references/api-reference.md` | Host, auth, dataset catalog and pricing reference |
| `references/go-integration.md` | Onboarding fit and generic Go hexagonal adapter blueprint |

## Subdirectories
- `references/` — deep-dive companions to `SKILL.md`; linked from its REFERENCES section.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names; use `<PLACEHOLDER>` for credentials and identifiers.
- Do not invent API facts: keep the "confirm against live docs" caveats on anything not verified.
- Add new lessons to the existing sections (non-negotiables, anti-patterns, checklist) instead of new top-level sections.
- Do not use `---` separator lines in the body; they break YAML front-matter parsing with `yq`.

### Testing Requirements
- `scripts/validate-skills.sh` covers `integrations/` — frontmatter, a non-empty body, and an even number of code fences.
- Keep the folded `description: >-` block and check that `yq '.description' SKILL.md` returns a string (`yq '.description | type'` → `!!str`).

### Common Patterns
- Hexagonal outbound adapter behind an application-owned port; credentials from a secret store; personal data kept out of logs; sibling skills referenced by name, not repeated.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- Sibling skills in `../` referenced in the body's REFERENCES section.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
