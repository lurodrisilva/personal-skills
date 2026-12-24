<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-11-04 | DEEPINIT: 2026-11-04 -->

# cnab-444

**Parent context:** `../AGENTS.md`

## Purpose
Skill for **generating, validating and inspecting CNAB 444 remessa files**
in the layout of the ID Serviços Financeiros FIDC manual (*Manual CNAB ·
Layout 444*): 444-byte header (`0`) / detail (`1`) / trailer (`9`) records,
CRLF, ASCII uppercase, money in cents, `DDMMAA` dates, `CBDDMM…` file names.
Four phases (A intake/mapping, B generation, C validation/triage, D
instructions — prorrogação/baixa/recompra/abatimento) are delegated to
three companion subagents in `../../.claude/agents/` (`cnab-444-*`).

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill: 6 CORE PRINCIPLES (one layout table, generate→validate→name, refuse-never-truncate, ASCII/444/CRLF, synthetic-data-only, generation≠submission), Phase A–D playbooks, operating windows, anti-patterns, checklist, full field REFERENCE, ocorrência/espécie tables, manual-vs-production discrepancy table, MCP SURFACE, subagent orchestration |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `tools/` | `cnab444.py` (stdlib CLI + library: generate/validate/inspect/filename/layout), `cnab444_mcp_server.py` (MCP stdio server, 6 tools), `cnab444-selftest.sh` (offline regression suite), `examples/` (synthetic spec + generated `CB15100001.REM`) (see `tools/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- Every layout claim traces to the manual **or** to the production samples
  used to build the toolkit (Oct 2026, kept outside the repo). Where they
  disagree, the SKILL.md discrepancy table records the choice — update it
  together with `tools/cnab444.py` (`HEADER`/`DETAIL`/`TRAILER`).
- The SKILL.md `description` opens with `MUST USE when …` — keep trigger
  phrases exhaustive (Portuguese domain terms included).
- Never add real `.REM` files, CNPJs, names or NF-e keys anywhere here.

### Testing Requirements
- `tools/cnab444-selftest.sh [real.REM ...]` — must end `ALL SELFTESTS
  PASSED`; real files passed as arguments are round-tripped
  (`generate(inspect(x)) == x`) without being copied.
- `./scripts/validate-skills.sh` from the repo root.

## Dependencies

### Internal
- `../../.claude/agents/cnab-444-remessa-generator.md` (Phases A–B),
  `cnab-444-file-auditor.md` (Phase C), `cnab-444-instructions-operator.md`
  (Phase D).

### External
- `python3` ≥ 3.9 (stdlib only). Optional: Claude Code / opencode MCP
  registration of `tools/cnab444_mcp_server.py`.

## Manual Notes

<!-- MANUAL: -->
