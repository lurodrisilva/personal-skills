<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-25 | Updated: 2026-04-25 -->

# scripts

**Parent context:** `../AGENTS.md`

## Purpose
Local + CI validation tooling for SKILL.md files. The single script in this directory is the **only** check the repo runs — there is no test suite, no linter, no build.

## Key Files
| File | Description |
|------|-------------|
| `validate-skills.sh` | Bash validator that enforces the SKILL.md contract on every file under each `DOMAIN_DIRS` tree (`coding/`, `platform-engineering/`, `operations/`, `security/`, `networking/`). Exit code = error count; `0` = all checks passed |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- `validate-skills.sh` is invoked verbatim by `.github/workflows/validate-skills.yml` — keep it executable (`chmod +x`) and POSIX-portable shell.
- Uses `yq` (Mike Farah's Go implementation) for frontmatter parsing. Do not switch to Python `yq` (jq wrapper) — the CI step pins `mikefarah/yq@master`.
- The `DOMAIN_DIRS=(coding platform-engineering operations security networking)` array drives which trees are validated; the orphan-directory check and the per-`SKILL.md` validation loop both iterate it. Add a new top-level domain to that array to extend coverage (and a missing domain dir is itself an error, so create the directory with a skill in the same change). A subdirectory with no `SKILL.md` but one or more `*-expertise.md` / `*-workflow.md` notes is accepted as a knowledge dir via the orphan-directory exception.
- Each `err` call increments the error counter and exits non-zero at the end. New checks should follow the same `err`/`info` pattern so the summary line stays accurate.

### Testing Requirements
- After editing, run `./scripts/validate-skills.sh` against the current repo to confirm the baseline still passes.
- Manually break a SKILL.md (delete a required field, unbalance a code fence) to confirm any new check fires.

### Common Patterns
- `set -euo pipefail` at the top.
- Two-pass structure: orphan-directory check first, then per-SKILL.md validation. Match this style if adding new validators.
- Errors go to `stderr`; info to `stdout` so CI logs read top-to-bottom.

## Dependencies

### External
- `yq` (mikefarah/yq) — YAML frontmatter parsing.
- `awk`, `grep`, `bash` — POSIX baseline.

### Internal
- `../coding/**/SKILL.md`, `../platform-engineering/**/SKILL.md`, `../operations/**/SKILL.md`, `../security/**/SKILL.md`, `../networking/**/SKILL.md` — every file walked by the validator (one glob per `DOMAIN_DIRS` entry).
- `../.github/workflows/validate-skills.yml` — CI invoker.

## Manual Notes

<!-- MANUAL: -->
