<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-27 -->

# docs

**Parent context:** `../AGENTS.md`

## Purpose
Installation documentation for the skills in this repository. This is reader-facing Markdown only. `docs/` is **not** a skill domain, it is not in `scripts/validate-skills.sh`'s `DOMAIN_DIRS`, and it contains no `SKILL.md`. The root `README.md` links here from its **Installation** section and from the **install** link in every skill row.

## Key Files
| File | Description |
|------|-------------|
| `README.md` | Installation guide: what a skill install contains; prerequisites; `npx skills add lurodrisilva/personal-skills --full-depth --skill <name> -g -a claude-code -y` (`--full-depth` is required because skills are nested under domain dirs); the three skills whose frontmatter name differs from the directory name; how to install subagents from `.claude/agents/` (the `skills` CLI does not install agents); verification; and the index of per-skill pages |
| `mcp/README.md` | MCP servers. The eight repo-owned, read-only, stdlib-Python stdio servers (`k6-guard`, `cnab444`, `hostinger-guard`, `k3s-guard`, `1password-guard`, `auth0-envoy-guard`, `openhack-guard`, `strix-guard`), with code paths, root env vars, tool lists, `claude mcp add` commands and a JSON-RPC smoke test. Plus the third-party servers recorded in the skills (Vercel, Hostinger, 1Password docs, OpenHack, Kapso, Grafana `mcp-k6`, Context7) |

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `mcp/` | The MCP server reference page (see `mcp/AGENTS.md`) |
| `skills/` | Per-skill install pages grouped by domain (see `skills/AGENTS.md`) |
| `skills/<domain>/` | One install page per skill, named after the skill **directory** (not its frontmatter name), e.g. `skills/platform-engineering/k3s.md`. Fixed headings: What gets installed, Prerequisites, Install the skill, Install the subagents, Tools, MCP servers, Verify, Update and uninstall, References |

## For AI Agents

### Working In This Directory
- When you add a skill, add its page `docs/skills/<domain>/<dir>.md` using the same headings, link it from `docs/README.md` and from the skill's row in the root `README.md` (`· [install](docs/skills/<domain>/<dir>.md)`).
- When you add or change an MCP server under any `tools/`, update `mcp/README.md` and the skill's page.
- Copy third-party MCP install commands **verbatim from the skill's SKILL.md**. Never invent URLs, package names or flags.
- MCP server **code** stays with its skill under `<domain>/<skill>/tools/`. Do not copy it into `docs/`.
- Never run `claude mcp add`, `npx skills add` or any install on the user's behalf. Those commands change the user's configuration.

### Testing Requirements
Check every relative link:
```bash
find docs -name '*.md' | while read f; do grep -o '](\.[^)]*)\|](docs[^)]*)\|]([a-z][^):]*\.md[^)]*)' "$f" | sed 's/](//;s/)$//;s/#.*//' | while read p; do [ -e "$(dirname "$f")/$p" ] || echo "BROKEN $f $p"; done; done
```

## Dependencies

### Internal
- `../<domain>/<skill>/SKILL.md`, `tools/`, `tools/AGENTS.md`: the source of every fact on the per-skill pages
- `../.claude/agents/`: the subagent files the pages tell readers to copy

### External
- [`skills` CLI](https://github.com/vercel-labs/skills) (`npx skills`)
- Claude Code `claude mcp` commands

## Manual Notes

<!-- MANUAL: -->
