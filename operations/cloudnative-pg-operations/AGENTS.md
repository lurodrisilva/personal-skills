<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# cloudnative-pg-operations

**Parent context:** `../AGENTS.md`

## Purpose
Day-2 operations for **CloudNativePG** clusters — shutdown timing (`smartShutdownTimeout` default 180 s before 1.31.0, 0 from 1.31.0; `stopDelay` must exceed it), `inheritedMetadata` patched onto running pods in place, single-instance clusters vs node disruption (no PDB on one instance; `karpenter.sh/do-not-disrupt`), `kubectl cnpg restart` restarts in place, 2+ instances in production, and pointers for backup/restore and connections.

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
