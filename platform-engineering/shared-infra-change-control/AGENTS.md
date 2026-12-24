<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# shared-infra-change-control

**Parent context:** `../AGENTS.md`

## Purpose
Change control for **infrastructure shared by more than one environment** (cluster, node pools, endpoint allowlist, NAT/egress, GitOps controller, CI runners, alert rules, identity tenant, shared charts) — change table from main, owner ok per row, executor plus independent reviewer in its own worktree, merge only on the exact approved head (`--match-head-commit`), squash-message check, apply only in the agreed window with a rollback per row; production-only changes do not touch staging.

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
- `scripts/validate-skills.sh` covers `platform-engineering/` — frontmatter, a non-empty body, and an even number of code fences.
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
