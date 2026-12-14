# graphify

> Build, query and serve a Graphify codebase knowledge graph (`graphifyy` package, `graphify` CLI).

Skill source: [`ai/graphify/SKILL.md`](../../../ai/graphify/SKILL.md) · Skill name: `graphify`

## What gets installed

The `graphify` skill: a single `SKILL.md` with the install gotcha, the three-pass pipeline, graph queries and MCP serving.

## Prerequisites

- Python 3.10 or newer (`SKILL.md` line 20).
- The package is `graphifyy` (double y) and installs a console entry point named `graphify`: `uv tool install graphifyy`.
- Node 18+ and Claude Code for `npx skills`.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill graphify -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

This skill has no subagents.

## Tools

This skill ships no tools.

## MCP servers

Graphify serves its graph over MCP stdio from the installed package (`SKILL.md` line 186):

```bash
python -m graphify.serve graphify-out/graph.json
```

Tools provided: `query_graph`, `get_node`, `get_neighbors`, `shortest_path`, `list_prs`, `get_pr_impact`, `triage_prs`.

The skill also documents a separate companion, the Docker MCP SQLite server (`SKILL.md` lines 202-213). It is not Graphify's own store and requires Docker Desktop with a working socket at `/var/run/docker.sock`:

```bash
docker mcp profile server add default --server catalog://mcp/docker-mcp-catalog/SQLite
docker pull mcp/sqlite:latest
docker mcp profile show default | grep -E '^[[:space:]]+name:'
docker mcp tools count
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep graphify
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s graphify -y
```

## References

- [`SKILL.md`](../../../ai/graphify/SKILL.md)
- [`AGENTS.md`](../../../ai/graphify/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
