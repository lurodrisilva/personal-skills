<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# python-hex-clean

**Parent context:** `../AGENTS.md`

## Purpose
Python **Hexagonal / Clean Architecture** with FastAPI — aggregates and value objects, CQRS use cases, ports/adapters, FastAPI routers as driving adapters, SQLAlchemy/Redis infrastructure, dependency inversion, and idiomatic Python style (PEP 8, typing, error handling, testing).

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: python-clean-arch`, `description`, `license`, `compatibility`, `metadata` with `metadata.language`, `metadata.framework`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`python-clean-arch`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/engineering/python-hex-clean.md`.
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
- `../../docs/skills/engineering/python-hex-clean.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
