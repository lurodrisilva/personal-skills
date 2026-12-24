<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# obsidian-brain

**Parent context:** `../AGENTS.md`

## Purpose
Sets up an **Obsidian vault as an LLM-maintained knowledge base** — scaffolds the directory structure, generates 8 operational sub-skills (ingest, query, lint, cross-link, status, export, context, bridge) inside the vault, and writes an `AGENTS.md` that teaches any coding agent how to operate it. Typed semantic relations, compass files, and a code-KB bridge.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: obsidian-brain`, `description`, `license`, `compatibility`, `metadata` with `metadata.domain`, `metadata.category`, `metadata.pattern`, `metadata.tools`, `metadata.inspiration`) and body |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `references/` | Templates for the 8 vault sub-skills (`ingest.md`, `query.md`, `lint.md`, `cross-link.md`, `status.md`, `export.md`, `context.md`, `bridge.md`) and `agents-template.md` for the vault `AGENTS.md`. |

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`obsidian-brain`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/ai/obsidian-brain.md`.
- Verify version-sensitive API claims against current official documentation before changing them.

### Testing Requirements
- `scripts/validate-skills.sh` does **not** walk `ai/`; check by hand: `yq '.description | type' SKILL.md` returns `!!str` and `grep -c '^\s*```'` is even in `SKILL.md` and every `references/*.md`.

### Common Patterns
- Rules first, then examples; code blocks are complete and copy-pasteable.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator (does not cover `ai/`).
- `../../README.md` — skill table row.
- `../../docs/skills/ai/obsidian-brain.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
