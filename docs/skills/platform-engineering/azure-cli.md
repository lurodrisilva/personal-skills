# azure-cli

> Guidance for driving Azure through the Azure CLI (`az`): authentication, output shaping with JMESPath, configuration and extensions, CI automation and the Azure MCP Server.

Skill source: [`platform-engineering/azure-cli/SKILL.md`](../../../platform-engineering/azure-cli/SKILL.md) · Skill name: `azure-cli`

## What gets installed

- The skill: `platform-engineering/azure-cli/SKILL.md`, plus its `tools/` directory.
- 5 subagents.
- 3 read-only tools.
- No repo-owned MCP server.

## Prerequisites

- Azure CLI (`az`) installed; Reader on the target subscription is enough for the bundled tools.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill azure-cli -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
| --- | --- |
| `azure-cli-auth-identity` | Login methods, service principals, managed identity and subscription or tenant selection. |
| `azure-cli-ci-automation` | Running `az` in CI: OIDC login, async waits, exit codes and pinned images. |
| `azure-cli-config-extensions` | `az config`, `AZURE_*` environment, extensions and install or upgrade. |
| `azure-cli-mcp-and-discovery` | Azure MCP Server, `az find`, `az interactive` and `az rest`. |
| `azure-cli-query-output` | Output formats and JMESPath `--query` shaping. |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/azure-cli-*.md ~/.claude/agents/
```

## Tools

| Tool | What it does |
| --- | --- |
| `az-identity-check.sh` | Shows which identity, subscription and tenant `az` is using. |
| `az-config-audit.sh` | Audits local Azure CLI configuration and extensions. |
| `az-resource-inventory.sh` | Worked `--query` example that inventories resources. |

All tools are read-only. Review a script before running it, for example `bash platform-engineering/azure-cli/tools/az-identity-check.sh`. See [`tools/AGENTS.md`](../../../platform-engineering/azure-cli/tools/AGENTS.md).

## MCP servers

This skill documents the third-party Azure MCP Server (`microsoft/mcp`, `servers/Azure.Mcp.Server`). Command copied from `platform-engineering/azure-cli/SKILL.md` line 54:

```bash
npx -y @azure/mcp@latest server start
```

It reuses the `az login` session via DefaultAzureCredential; behaviour is set with `azureMcp.serverMode` (namespace, single or all) and `azureMcp.readOnly`. See the [Azure MCP Server docs](https://learn.microsoft.com/en-us/azure/developer/azure-mcp-server/).

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep azure-cli
ls ~/.claude/agents/azure-cli-*.md
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s azure-cli -y
rm ~/.claude/agents/azure-cli-*.md
```

## References

- [`SKILL.md`](../../../platform-engineering/azure-cli/SKILL.md)
- [`AGENTS.md`](../../../platform-engineering/azure-cli/AGENTS.md)
- [`tools/AGENTS.md`](../../../platform-engineering/azure-cli/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
