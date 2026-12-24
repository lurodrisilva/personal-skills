<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# pydantic-patterns

**Parent context:** `../AGENTS.md`

## Purpose
**Pydantic v2** patterns — field and model validators, model inheritance, discriminated unions, custom/annotated types, serialization and computed fields, settings, FastAPI/SQLAlchemy integration, and migration from v1.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: pydantic-patterns`, `description`, `license`, `compatibility`, `metadata` with `metadata.language`, `metadata.framework`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`pydantic-patterns`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/engineering/pydantic-patterns.md`.
- Verify version-sensitive API claims against current official documentation before changing them.

### Testing Requirements
- `scripts/validate-skills.sh` covers `engineering/` — frontmatter, a non-empty body, and an even number of code fences.
- After editing the frontmatter, check that `yq '.description | type' SKILL.md` returns `!!str`.

### Common Patterns
- Rules first, then examples; code blocks are complete and copy-pasteable.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- `../../docs/skills/engineering/pydantic-patterns.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
