# wiremock-api-mocks

> Run WireMock as a shared, cluster-wide API mock server addon in the `testing-system` namespace.

Skill source: [`platform-engineering/wiremock-api-mocks/SKILL.md`](../../../platform-engineering/wiremock-api-mocks/SKILL.md) · Skill name: `wiremock-api-mocks`

## What gets installed

- The skill `wiremock-api-mocks` (`SKILL.md`)
- No subagents
- No tools
- MCP servers: none

## Prerequisites

- A Kubernetes platform using the App-of-Apps addon pattern (`addons-and-building-blocks`)
- Helm and `kubectl`

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill wiremock-api-mocks -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

This skill has no subagents.

## Tools

This skill ships no tools.

## MCP servers

This skill does not use an MCP server.

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep wiremock-api-mocks
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s wiremock-api-mocks -y
```

## References

- [SKILL.md](../../../platform-engineering/wiremock-api-mocks/SKILL.md)
- [AGENTS.md](../../../platform-engineering/wiremock-api-mocks/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
