<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# engineering

**Parent context:** `../AGENTS.md`

## Purpose
Install pages for the skills in the `engineering/` domain: one Markdown page per skill, named
after the skill **directory**. Reader-facing documentation only; there is no `SKILL.md` here.

## Key Files
| File | Description |
|------|-------------|
| `create-makefiles.md` | Install page for the `create-makefiles` skill; facts come from `../../../engineering/create-makefiles/SKILL.md` |
| `docker-compose.md` | Install page for the `docker-compose` skill; facts come from `../../../engineering/docker-compose/SKILL.md` |
| `dockerfile-instructions.md` | Install page for the `dockerfile-instructions` skill; facts come from `../../../engineering/dockerfile-instructions/SKILL.md` |
| `dotnet-hex-clean.md` | Install page for the `dotnet-hex-clean` skill; facts come from `../../../engineering/dotnet-hex-clean/SKILL.md` |
| `fastapi-patterns.md` | Install page for the `fastapi-patterns` skill; facts come from `../../../engineering/fastapi-patterns/SKILL.md` |
| `golang-hex-clean.md` | Install page for the `golang-hex-clean` skill; facts come from `../../../engineering/golang-hex-clean/SKILL.md` |
| `load-tests.md` | Install page for the `load-tests` skill; facts come from `../../../engineering/load-tests/SKILL.md` |
| `mui-react-modern.md` | Install page for the `mui-react-modern` skill; facts come from `../../../engineering/mui-react-modern/SKILL.md` |
| `pydantic-patterns.md` | Install page for the `pydantic-patterns` skill; facts come from `../../../engineering/pydantic-patterns/SKILL.md` |
| `python-hex-clean.md` | Install page for the `python-hex-clean` skill; facts come from `../../../engineering/python-hex-clean/SKILL.md` |

## For AI Agents

### Working In This Directory
- One page per skill directory under `../../../engineering/`. Adding, renaming or removing a skill
  there means adding, renaming or removing its page here, and its row in this table.
- Every page uses the fixed heading set described in `../AGENTS.md`.
- Each page is linked from `../../README.md` and from the skill's row in the root `README.md`.

### Testing Requirements
- Run the relative-link check in `../../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../../../engineering/<skill>/SKILL.md`, `tools/` and `tools/AGENTS.md`: the source of every fact on these pages
- `../../../.claude/agents/`: the subagent files the pages tell readers to copy

## Manual Notes

<!-- MANUAL: -->
