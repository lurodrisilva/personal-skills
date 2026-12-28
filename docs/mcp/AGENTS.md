<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-24 | Updated: 2026-12-27 -->

# mcp

**Parent context:** `../AGENTS.md`

## Purpose
The single reference page for MCP servers used by the skills in this repository: the
repo-owned stdio servers that ship under a skill's `tools/`, and the third-party servers
the skills record.

## Key Files
| File | Description |
|------|-------------|
| `README.md` | Sections: Repo-owned servers (`k6-guard`, `cnab444`, `hostinger-guard`, `k3s-guard`, `1password-guard`, `openhack-guard`, `strix-guard`, `auth0-envoy-guard`, plus a smoke test), Third-party servers, Remove or inspect a server |

## For AI Agents

### Working In This Directory
- When an MCP server under any `<domain>/<skill>/tools/` is added, renamed or changes its
  tools or environment variables, update `README.md` here and the skill's page under `../skills/`.
- Server **code** stays with its skill. Do not copy it into `docs/`.
- Copy third-party install commands verbatim from the owning skill's `SKILL.md`.
- Never run `claude mcp add` on the user's behalf; it changes their configuration.

### Testing Requirements
- Run the relative-link check in `../AGENTS.md` after any edit.

## Dependencies

### Internal
- `../../<domain>/<skill>/tools/`: the server implementations and their `AGENTS.md`

### External
- Claude Code `claude mcp` commands

## Manual Notes

<!-- MANUAL: -->
