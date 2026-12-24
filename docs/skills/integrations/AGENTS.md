<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# integrations

**Parent context:** `../AGENTS.md`

## Purpose
Install pages for the skills in the `integrations/` domain: one Markdown page per skill, named
after the skill **directory**. Reader-facing documentation only; there is no `SKILL.md` here.

## Key Files
| File | Description |
|------|-------------|
| `asaas-api.md` | Install page for the `asaas-api` skill; facts come from `../../../integrations/asaas-api/SKILL.md` |
| `bigdatacorp-api.md` | Install page for the `bigdatacorp-api` skill; facts come from `../../../integrations/bigdatacorp-api/SKILL.md` |
| `cenprot-api.md` | Install page for the `cenprot-api` skill; facts come from `../../../integrations/cenprot-api/SKILL.md` |
| `clicksign-api.md` | Install page for the `clicksign-api` skill; facts come from `../../../integrations/clicksign-api/SKILL.md` |
| `jucesp-api.md` | Install page for the `jucesp-api` skill; facts come from `../../../integrations/jucesp-api/SKILL.md` |
| `nuvem-fiscal-api.md` | Install page for the `nuvem-fiscal-api` skill; facts come from `../../../integrations/nuvem-fiscal-api/SKILL.md` |
| `serasa-api.md` | Install page for the `serasa-api` skill; facts come from `../../../integrations/serasa-api/SKILL.md` |
| `serpro-api.md` | Install page for the `serpro-api` skill; facts come from `../../../integrations/serpro-api/SKILL.md` |
| `twilio-api.md` | Install page for the `twilio-api` skill; facts come from `../../../integrations/twilio-api/SKILL.md` |

## For AI Agents

### Working In This Directory
- One page per skill directory under `../../../integrations/`. Adding, renaming or removing a skill
  there means adding, renaming or removing its page here, and its row in this table.
- Every page uses the fixed heading set described in `../AGENTS.md`.
- Each page is linked from `../../README.md` and from the skill's row in the root `README.md`.

### Testing Requirements
- Run the relative-link check in `../../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../../../integrations/<skill>/SKILL.md`, `tools/` and `tools/AGENTS.md`: the source of every fact on these pages
- `../../../.claude/agents/`: the subagent files the pages tell readers to copy

## Manual Notes

<!-- MANUAL: -->
