<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-24 -->

# skills

**Parent context:** `../AGENTS.md`

## Purpose
Per-skill installation pages, grouped by the same domain names as the skill directories at
the repository root. Each page tells a reader how to install one skill, its subagents, its
tools and its MCP servers.

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `ai/` | 7 install page(s) for the `ai/` skill domain (see `ai/AGENTS.md`) |
| `engineering/` | 10 install page(s) for the `engineering/` skill domain (see `engineering/AGENTS.md`) |
| `file-exchange/` | 1 install page(s) for the `file-exchange/` skill domain (see `file-exchange/AGENTS.md`) |
| `integrations/` | 9 install page(s) for the `integrations/` skill domain (see `integrations/AGENTS.md`) |
| `networking/` | 1 install page(s) for the `networking/` skill domain (see `networking/AGENTS.md`) |
| `operations/` | 9 install page(s) for the `operations/` skill domain (see `operations/AGENTS.md`) |
| `platform-engineering/` | 28 install page(s) for the `platform-engineering/` skill domain (see `platform-engineering/AGENTS.md`) |
| `security/` | 4 install page(s) for the `security/` skill domain (see `security/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- A page is named after the skill **directory**, not the frontmatter `name`:
  `<domain>/<dir>.md` documents `../../<domain>/<dir>/SKILL.md`.
- Fixed headings, in this order: What gets installed, Prerequisites, Install the skill,
  Install the subagents, Tools, MCP servers, Verify, Update and uninstall, References.
- Copy third-party MCP install commands verbatim from the skill's `SKILL.md`. Never invent
  URLs, package names or flags.
- A new domain directory at the repository root needs a matching directory here.

### Testing Requirements
- Run the relative-link check in `../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../README.md`: indexes every page in this tree
- `../mcp/README.md`: the MCP server reference the pages link to

## Manual Notes

<!-- MANUAL: -->
