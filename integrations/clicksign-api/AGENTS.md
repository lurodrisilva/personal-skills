<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# clicksign-api

**Parent context:** `../AGENTS.md`

## Purpose
Clicksign REST API v3 (JSON:API) e-signature integration — envelope lifecycle (create, documents, signers, requirements, activate), 32 webhook events with HMAC-checked non-JSON:API payloads correlated on `document.key`, rate limits, error handling, a generic Go adapter blueprint, and LGPD handling of signer data.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name`, `description`, `license`, `compatibility`, `metadata.domain`, `metadata.platform`, `metadata.protocol`, `metadata.pattern`, `metadata.region`) and body |
| `references/api-v3-reference.md` | Endpoint and field catalog for API v3 |
| `references/webhooks-and-events.md` | Webhook events, payload shape and correlation rules |
| `references/go-integration.md` | Generic Go hexagonal adapter blueprint and test matrix |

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
