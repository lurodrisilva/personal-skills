<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# mui-react-modern

**Parent context:** `../AGENTS.md`

## Purpose
Modern **Material UI / MUI** for React — build, refactor, migrate and review UI using `@mui/material`, `@mui/system`, MUI X, themes and CSS variables, `sx`/`styled`, slots/`slotProps`, Grid, Data Grid, Next.js/Vite integration, accessibility and performance. Tool-agnostic Agent Skills folder.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: mui-react-modern`, `description`, `license`, `compatibility`, `metadata` with `metadata.language`, `metadata.framework`, `metadata.library`, `metadata.pattern`) and body |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `agents/` | Tool metadata for agent UIs that read `agents/openai.yaml` (display name, short description, default prompt). Not a Claude Code subagent. |
| `references/` | `current-practices.md` — official MUI/React documentation links and current-practice notes the skill loads on demand. |

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`mui-react-modern`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/engineering/mui-react-modern.md`.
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
- `../../docs/skills/engineering/mui-react-modern.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
