<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-04-25 | Updated: 2026-12-12 | DEEPINIT: 2026-12-12 -->

# engineering

**Parent context:** `../AGENTS.md`

## Purpose
Application-development skills — language, framework, build-tooling and performance-testing guidance that Claude Code / opencode auto-loads when a project matches the skill's description. Each subdirectory contains exactly one `SKILL.md`. Walked by `scripts/validate-skills.sh` (`DOMAIN_DIRS`) — every skill here is enforced by CI.

## Key Files
None at this level — all content lives in subdirectories.

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `create-makefiles/` | GNU Make best-practices skill — safe shell defaults, self-documenting help, per-language templates (see `create-makefiles/AGENTS.md`) |
| `docker-compose/` | Docker Compose local development — multi-service orchestration, healthchecks, profiles, volumes, networking (see `docker-compose/AGENTS.md`) |
| `dockerfile-instructions/` | Dockerfile authoring — multi-stage, BuildKit, multi-arch, per-language templates (see `dockerfile-instructions/AGENTS.md`) |
| `dotnet-hex-clean/` | .NET Clean Architecture (Ardalis template) — aggregates, FastEndpoints, EF Core (see `dotnet-hex-clean/AGENTS.md`) |
| `fastapi-patterns/` | Advanced FastAPI patterns — DI, middleware, background tasks, WebSockets, lifespan, exception handlers, testing (see `fastapi-patterns/AGENTS.md`) |
| `golang-hex-clean/` | Go Hexagonal / Clean Architecture — aggregates, ports/adapters, idiomatic Go (see `golang-hex-clean/AGENTS.md`) |
| `load-tests/` | Performance / load testing with Grafana k6 v2 executed on Kubernetes by the k6-operator — strategy, scripting, `TestRun`, results, CI; ships `tools/` (doctor, `k6_guard.py`, `k6-guard` MCP server, selftest) and 5 `k6-*` subagents (see `load-tests/AGENTS.md`) |
| `mui-react-modern/` | Modern Material UI / MUI for React — theming, CSS variables, slots, Grid, Data Grid, migrations (see `mui-react-modern/AGENTS.md`) |
| `pydantic-patterns/` | Pydantic v2 — validators, discriminated unions, custom types, serialization, v1 migration (see `pydantic-patterns/AGENTS.md`) |
| `python-hex-clean/` | Python Hexagonal / Clean Architecture with FastAPI — aggregates, CQRS use cases, ports/adapters, idiomatic Python (see `python-hex-clean/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- **Every immediate subdirectory must contain a `SKILL.md`** — the validator's orphan-directory check fails otherwise.
- New skills follow one of two naming conventions:
  - `<language>-hex-clean` for hexagonal/clean architecture skills (e.g. `golang-hex-clean`, `dotnet-hex-clean`)
  - kebab-case descriptive name for cross-cutting build tooling (e.g. `create-makefiles`, `dockerfile-instructions`)
- Directory name is the stable reference; the SKILL.md `name:` field is allowed to differ (e.g. `dotnet-hex-clean/` ships `name: dotnet-clean-arch`).

### Testing Requirements
- Run `./scripts/validate-skills.sh` from the repo root. Both the orphan-directory check and per-file SKILL.md validation operate against this directory only.
- CI re-runs the same script on every push to `master` and every PR.

### Common Patterns
- Body structure: ARCHITECTURE RULES (or NON-NEGOTIABLE PROLOGUE) → MODE DETECTION / WHEN TO USE → layer-by-layer patterns with code → anti-patterns table → verification checklist.
- Architecture skills (`*-hex-clean`) ship a "Dependency Law" table that codifies which package may import which — phrased as "VIOLATION = AUTOMATIC FAILURE".
- Build-tooling skills (`create-makefiles`, `dockerfile-instructions`) explicitly enumerate when **not** to use them ("don't add a Makefile for a one-line `npm test` wrapper").

## Dependencies

### Internal
- `../scripts/validate-skills.sh` — enforces the SKILL.md contract on every file in this tree.
- `../.claude/agents/k6-*.md` — the 5 companion subagents of `load-tests/`.
- `../README.md` — references each skill in the "Engineering" table; rename → README update required.

## Manual Notes

<!-- MANUAL: -->
