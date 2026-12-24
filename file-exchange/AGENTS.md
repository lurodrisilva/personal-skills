<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-11-04 | DEEPINIT: 2026-11-04 -->

# file-exchange

**Parent context:** `../AGENTS.md`

## Purpose
File-format / interchange-layout skills — guidance and tooling for
**generating and validating files exchanged with banks, custodians and
other counterparties** (fixed-width remessas, EDI-style layouts). Each
subdirectory contains exactly one `SKILL.md`; skills here typically ship a
stdlib generator/validator and an MCP stdio server under `tools/`, because
fixed-width layouts are precisely where hand-formatting goes wrong.

## Key Files
None at this level — all content lives in subdirectories.

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `cnab-444/` | CNAB 444 remessa files for FIDC custody (ID Serviços Financeiros manual) — 444-byte header/detail/trailer layout, ocorrência/espécie tables, CB file naming, prorrogação/baixa instructions, manual-vs-production discrepancies; `tools/cnab444.py` (generate/validate/inspect/filename/layout), `tools/cnab444_mcp_server.py`, `tools/cnab444-selftest.sh`; three `cnab-444-*` subagents (see `cnab-444/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- Every immediate subdirectory must contain a `SKILL.md` matching the
  contract in the root `CLAUDE.md`; `scripts/validate-skills.sh` walks this
  domain (it is in `DOMAIN_DIRS`).
- Naming: the layout/standard name in kebab-case (e.g. `cnab-444`).
- **Never commit real exchange files.** Remessas, retornos and EDI files
  carry CNPJs/CPFs, names, addresses and fiscal keys of real parties —
  fixtures must be synthetic (valid check digits, fake identities).
- One layout table per skill, imported by every tool; prove record tiling
  at import time.

### Testing Requirements
- `./scripts/validate-skills.sh` from the repo root.
- Each skill's own self-test (e.g. `cnab-444/tools/cnab444-selftest.sh`).

## Dependencies

### Internal
- `../.claude/agents/cnab-444-*.md` — the CNAB-444 team (generator,
  auditor, instructions operator).

## Manual Notes

<!-- MANUAL: -->
