<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# docker-compose

**Parent context:** `../AGENTS.md`

## Purpose
**Docker Compose** for local development — multi-service orchestration, healthchecks and `depends_on` conditions, volumes, networking, profiles, environment and secrets handling, override files, and production-ready patterns following the Compose Specification.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: docker-compose-patterns`, `description`, `license`, `compatibility`, `metadata` with `metadata.domain`, `metadata.tool`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`docker-compose-patterns`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/engineering/docker-compose.md`.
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
- `../../docs/skills/engineering/docker-compose.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
