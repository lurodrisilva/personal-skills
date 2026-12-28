<!-- Generated: 2026-04-25 | Updated: 2026-12-27 | DEEPINIT: 2026-12-24 -->

# personal-skills

## Purpose
Distribution repository for **Claude Code / opencode skills**. Each leaf directory ships a single `SKILL.md` (YAML frontmatter + markdown body) that downstream Claude Code or opencode installs auto-load when their `description` matches the user's project context. There is no application to build or run — every meaningful change in this repo is authoring or editing a `SKILL.md`.

## Key Files
| File | Description |
|------|-------------|
| `README.md` | User-facing index of available skills, SKILL.md format spec, and contribution guide |
| `CLAUDE.md` | In-repo agent guidance: validator command, layout, SKILL.md contract, validator coverage |
| `LICENSE` | BSD-3-Clause license text (matches `license:` frontmatter on every SKILL.md) |
| `.gitignore` | Ignores `.omc/` (per-clone OMC state) and `.serena/` (per-clone Serena MCP state). `.claude/settings.local.json` is ignored via the user's global gitignore, not this file |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `ai/` | AI-tooling skills — tools that AI coding assistants drive or integrate with, e.g. knowledge-graph builders and MCP servers (see `ai/AGENTS.md`) |
| `engineering/` | Application-development skills — language, framework, build-tooling guidance (see `engineering/AGENTS.md`) |
| `platform-engineering/` | Infrastructure, DevOps, CI/CD, supply-chain, observability skills (see `platform-engineering/AGENTS.md`) |
| `operations/` | Day-2 / SRE skills for **operating** running systems — e.g. `kubernetes-operations` (see `operations/AGENTS.md`) |
| `security/` | Security / hardening / threat-model skills — e.g. `kubernetes-security` (ships read-only audit scripts under `tools/`), `1password` (ships a value-free `op` wrapper + MCP server under `tools/`), `openhack` (ships a read-only guard CLI + MCP server for the OpenHack AI security scanner under `tools/`), and `strix` (ships a read-only guard CLI + MCP server for the Strix AI pentest agent under `tools/`) (see `security/AGENTS.md`) |
| `networking/` | Networking-plane skills — the CNI / dataplane / routing / network-policy mechanics, e.g. `kubernetes-networking` (Calico) (see `networking/AGENTS.md`) |
| `file-exchange/` | File-format / interchange-layout skills — generate and validate files exchanged with banks, custodians and counterparties, e.g. `cnab-444` (ships a stdlib Python generator/validator + MCP stdio server under `tools/`) (see `file-exchange/AGENTS.md`) |
| `integrations/` | Third-party vendor API integration skills — auth, endpoints, status machines, errors, webhooks and a neutral outbound-adapter blueprint for Brazilian payment, e-signature, credit-bureau, registry, fiscal and messaging providers, e.g. `asaas-api`, `clicksign-api` (see `integrations/AGENTS.md`) |
| `docs/` | Installation guides: general install, MCP server install, one page per skill (see `docs/AGENTS.md`) |
| `scripts/` | Local + CI validation tooling for SKILL.md (see `scripts/AGENTS.md`) |
| `omc-learned/` | Single-insight expertise notes captured by `/oh-my-claudecode:learner` — staging ground for future SKILL.md promotion; not loaded by validator (see `omc-learned/AGENTS.md`) |
| `.claude/` | Repo-scoped Claude Code config — committed subagent definitions that skills orchestrate, plus local-only settings (see `.claude/AGENTS.md`) |
| `.github/` | GitHub platform config — CI only; the `validate-skills.sh` gate on every push and PR (see `.github/AGENTS.md`) |
| `.tokensave/` | Committed state for the third-party `tokensave` indexing tool — machine-written, never hand-edited, read by nothing in this repo (see `.tokensave/AGENTS.md`) |
| `graphify-out/` | Generated knowledge graph of this repository (`graph.json`, `graph.html`, `GRAPH_REPORT.md`, `manifest.json`, `cache/`), written by the `graphify` tool. Never hand-edited; refresh it with `/graphify --update`. Query it with `graphify query "<question>"`. Generated output, so it has no `AGENTS.md` |
| `supabase/` | Supabase CLI scaffold (`config.toml`, `.gitignore`); not a skill domain and referenced by nothing else in the repo (see `supabase/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- Almost every change is authoring or editing a `SKILL.md`. There is no application code, no build, no test runner.
- Adding a skill requires picking the correct domain directory **first** (`engineering/` vs `platform-engineering/` vs `operations/` vs `security/` vs `networking/` vs `file-exchange/` vs `integrations/` — build skills vs infra skills vs Day-2/run-it skills vs secure/harden/threat-model skills vs networking-plane/CNI skills vs file-format/interchange-layout skills vs third-party vendor-API integration skills), then a kebab-case sub-directory, then a `SKILL.md` matching the contract documented in `CLAUDE.md`.
- Directory names are stable references — `README.md` tables and external docs link to them. Do not rename a skill directory without updating `README.md`.
- The frontmatter `name:` field is independent of the directory name (e.g. `engineering/dotnet-hex-clean/` declares `name: dotnet-clean-arch`). Both forms are valid.
- **Adding a skill touches five places, not one.** The validator only checks the
  `SKILL.md`, so the other four drift silently: (1) the skill's own `SKILL.md`,
  (2) a sibling `AGENTS.md` in the new skill directory, (3) a new row in the **parent
  domain's** `AGENTS.md` subdirectory table, (4) the `README.md` domain table **and**
  the skills badge count, (5) `.claude/agents/AGENTS.md` if the skill ships companion
  subagents. Steps 3 and 5 are the ones most often missed.
- **`AGENTS.md` hierarchy.** Every `AGENTS.md` except this root one opens with an HTML
  comment naming its parent — the literal form is `Parent:` followed by the relative
  path, normally `../AGENTS.md`. (It is spelled out rather than shown verbatim here
  because tooling detects parents with a plain `grep` for that comment, and a literal
  example in this file would make the root look like a child.) Claude Code strips HTML
  comments before a memory file reaches the model, so each child also repeats the parent
  as a visible `Parent context` line under its title, and keeps a visible `Manual Notes`
  heading above the manual-notes comment. Keep both forms in step. A `references/`
  directory is documented in its skill's own `AGENTS.md` rather than in one of its own.
  A directory that is
  empty, or that holds only
  git-ignored local state (e.g. `engineering/.claude/`, which contains just an ignored
  `settings.local.json`), intentionally gets **no** `AGENTS.md` — don't "fix" those as
  gaps. `.omc/` and `.serena/` are git-ignored per-clone state and are likewise excluded.

### Testing Requirements
- Run `./scripts/validate-skills.sh` before every push.
- Exit code = error count; CI runs the same script via `.github/workflows/validate-skills.yml`.
- The validator requires `yq` on `PATH` (Mike Farah's Go implementation, same binary as `mikefarah/yq@master` in CI).
- **Validator coverage:** the validator walks every domain in its `DOMAIN_DIRS` array — currently `engineering/`, `platform-engineering/`, `operations/`, `security/`, `networking/`, `file-exchange/`, **and** `integrations/`. All seven are CI-checked on every push and PR. `ai/`, `omc-learned/`, and `scripts/` are **not** walked — manually re-check frontmatter validity and fenced-block balance when editing a `SKILL.md` outside the covered domains. Add a new top-level domain to `DOMAIN_DIRS` to extend coverage.

### Common Patterns
- `license: BSD-3-Clause` on every SKILL.md (matches root `LICENSE`).
- `compatibility: opencode` is the current target runtime.
- `description:` opens with `MUST USE when …` and exhaustively lists trigger phrases / file patterns — this is what Claude Code / opencode auto-detection matches on.
- Body structure: non-negotiable rules first → layer-by-layer patterns with concrete code examples → anti-patterns table → pre-done verification checklist.
- Commit messages: imperative subject, optional bulleted body explaining the *why*, `Co-Authored-By: Claude …` trailer when Claude authored the change.

## Dependencies

### External
- `yq` (mikefarah/yq) — frontmatter parsing in the validator.
- GitHub Actions — `actions/checkout@v4`, `mikefarah/yq@master`.

<!-- MANUAL: Custom project notes can be added below -->
