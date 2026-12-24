<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# langgraph-agent

**Parent context:** `../AGENTS.md`

## Purpose
**LangGraph** agents — `StateGraph` structure, typed state and reducers, tool nodes, conditional routing, checkpointing/persistence, human-in-the-loop interrupts, multi-agent patterns, streaming, and deployment.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: langgraph-agent`, `description`, `license`, `compatibility`, `metadata` with `metadata.language`, `metadata.framework`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`langgraph-agent`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/ai/langgraph-agent.md`.
- Verify version-sensitive API claims against current official documentation before changing them.

### Testing Requirements
- `scripts/validate-skills.sh` does **not** walk `ai/`; check by hand: `yq '.description | type' SKILL.md` returns `!!str` and `grep -c '^\s*```'` is even in `SKILL.md`.

### Common Patterns
- Rules first, then examples; code blocks are complete and copy-pasteable.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator (does not cover `ai/`).
- `../../README.md` — skill table row.
- `../../docs/skills/ai/langgraph-agent.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
