# cnab-444

> Generate, validate and operate CNAB 444 remessa files (header, detail, trailer layouts).

Skill source: [`file-exchange/cnab-444/SKILL.md`](../../../file-exchange/cnab-444/SKILL.md) · Skill name: `cnab-444`

## What gets installed

The `cnab-444` skill, three subagents and a stdlib Python toolkit with an MCP server.

## Prerequisites

- Claude Code, Node 18+ and git.
- Python 3 (standard library only). The tools write local files only, never overwrite and never submit.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill cnab-444 -g -a claude-code -y
```

Omit `-g` to install into the current project only. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `cnab-444-remessa-generator` | Generate remessa files and map ERP data. |
| `cnab-444-file-auditor` | Rejections, validate, diff and inspect. |
| `cnab-444-instructions-operator` | Prorrogacao, baixa, recompra, abatimento, cancelamento. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/cnab-444-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
|---|---|
| `cnab444.py` | Layouts and CLI: `generate SPEC.json` (`--outdir`, `--dry-run`, `--style`, `--ext`, `--force`), `inspect`, `validate`. |
| `cnab444_mcp_server.py` | MCP stdio server `cnab444`. |
| `cnab444-selftest.sh` | Offline self-test suite. |
| `examples/` | `remessa-duplicata.json` and a synthetic `CB15100001.REM`. |

Generator and auditor are separate lanes.

## MCP servers

Repo-owned `cnab444` server (see [cnab444](../../mcp/README.md#cnab444-cnab-444)):

```bash
claude mcp add --scope user cnab444 -e CNAB444_ROOT=/abs/dir/with/remessa/files -- python3 "$HOME/.claude/skills/cnab-444/tools/cnab444_mcp_server.py"
```

Tools: `cnab444_inspect`, `cnab444_validate`, `cnab444_layout`, `cnab444_codes`, `cnab444_filename`, `cnab444_generate`.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep cnab-444
ls ~/.claude/agents/cnab-444-*.md
bash ~/.claude/skills/cnab-444/tools/cnab444-selftest.sh
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s cnab-444 -y
rm ~/.claude/agents/cnab-444-*.md
claude mcp remove cnab444 -s user
```

## References

- [`SKILL.md`](../../../file-exchange/cnab-444/SKILL.md)
- [`AGENTS.md`](../../../file-exchange/cnab-444/AGENTS.md)
- [`tools/AGENTS.md`](../../../file-exchange/cnab-444/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
