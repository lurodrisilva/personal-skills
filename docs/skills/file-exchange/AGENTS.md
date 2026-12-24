<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# file-exchange

**Parent context:** `../AGENTS.md`

## Purpose
Install pages for the skills in the `file-exchange/` domain: one Markdown page per skill, named
after the skill **directory**. Reader-facing documentation only; there is no `SKILL.md` here.

## Key Files
| File | Description |
|------|-------------|
| `cnab-444.md` | Install page for the `cnab-444` skill; facts come from `../../../file-exchange/cnab-444/SKILL.md` |

## For AI Agents

### Working In This Directory
- One page per skill directory under `../../../file-exchange/`. Adding, renaming or removing a skill
  there means adding, renaming or removing its page here, and its row in this table.
- Every page uses the fixed heading set described in `../AGENTS.md`.
- Each page is linked from `../../README.md` and from the skill's row in the root `README.md`.

### Testing Requirements
- Run the relative-link check in `../../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../../../file-exchange/<skill>/SKILL.md`, `tools/` and `tools/AGENTS.md`: the source of every fact on these pages
- `../../../.claude/agents/`: the subagent files the pages tell readers to copy

## Manual Notes

<!-- MANUAL: -->
