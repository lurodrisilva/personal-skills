<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# supabase

**Parent context:** `../AGENTS.md`

## Purpose
Supabase CLI project scaffold (`supabase init` output) for a local project named
`13-personal-skills`. It is **not** a skill domain and no skill, script, workflow or
document in this repository refers to it. Its purpose is not recorded anywhere in the repo.

## Key Files
| File | Description |
|------|-------------|
| `config.toml` | Supabase CLI local-stack configuration (`project_id = "13-personal-skills"`, API on port 54321) |
| `.gitignore` | Ignores Supabase local state: `.branches`, `.temp`, `.env.keys`, `.env.local`, `.env.*.local` |

## For AI Agents

### Working In This Directory
- Do not add skills, migrations or functions here unless the user asks. Nothing in the
  repository depends on this directory.
- Never commit Supabase keys or `.env` files; the local `.gitignore` already excludes them.
- `scripts/validate-skills.sh` does not walk this directory.

## Dependencies

### External
- Supabase CLI: reads `config.toml`

## Manual Notes

<!-- MANUAL: -->
