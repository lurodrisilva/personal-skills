<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-27 -->

# security

**Parent context:** `../AGENTS.md`

## Purpose
Install pages for the skills in the `security/` domain: one Markdown page per skill, named
after the skill **directory**. Reader-facing documentation only; there is no `SKILL.md` here.

## Key Files
| File | Description |
|------|-------------|
| `1password.md` | Install page for the `1password` skill; facts come from `../../../security/1password/SKILL.md` |
| `external-secrets-operator.md` | Install page for the `external-secrets-operator` skill; facts come from `../../../security/external-secrets-operator/SKILL.md` |
| `kubernetes-security.md` | Install page for the `kubernetes-security` skill; facts come from `../../../security/kubernetes-security/SKILL.md` |
| `openhack.md` | Install page for the `openhack` skill; facts come from `../../../security/openhack/SKILL.md` |
| `strix.md` | Install page for the `strix` skill; facts come from `../../../security/strix/SKILL.md` |

## For AI Agents

### Working In This Directory
- One page per skill directory under `../../../security/`. Adding, renaming or removing a skill
  there means adding, renaming or removing its page here, and its row in this table.
- Every page uses the fixed heading set described in `../AGENTS.md`.
- Each page is linked from `../../README.md` and from the skill's row in the root `README.md`.

### Testing Requirements
- Run the relative-link check in `../../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../../../security/<skill>/SKILL.md`, `tools/` and `tools/AGENTS.md`: the source of every fact on these pages
- `../../../.claude/agents/`: the subagent files the pages tell readers to copy

## Manual Notes

<!-- MANUAL: -->
