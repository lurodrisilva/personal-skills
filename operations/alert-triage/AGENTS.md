<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# alert-triage

**Parent context:** `../AGENTS.md`

## Purpose
Read-first triage for **Prometheus / Alertmanager alerts** on Kubernetes — read the alert and the rule (`expr`, `for:`) from main, correlate firing/resolved times with audit-log events (evictions, recreations, actor), separate "pod present but not scraped" from "pod absent", find the number that explains the duration, then a change table with owner ok per row, independent review, and progress in the alert's thread; fix the cause, not `for:`.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name`, `description`, `license`, `compatibility`, `metadata.domain`, `metadata.platform`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- Add new lessons to the existing sections (principles, phases, anti-patterns, checklist) instead of new top-level sections.

### Testing Requirements
- `scripts/validate-skills.sh` covers `operations/` — frontmatter, a non-empty body, and an even number of code fences.
- Keep the folded `description: >-` block and check that `yq '.description' SKILL.md` returns a string (`yq '.description | type'` → `!!str`).

### Common Patterns
- Read-first, then a change table with an owner ok per row; sibling skills are referenced by name, not duplicated.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- Sibling skills referenced in the body's REFERENCE section.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
