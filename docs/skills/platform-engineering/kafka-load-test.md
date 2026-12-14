# kafka-load-test

> Run load tests against Apache Kafka with the bundled perf-test scripts and other load tools.

Skill source: [`platform-engineering/kafka-load-test/SKILL.md`](../../../platform-engineering/kafka-load-test/SKILL.md) · Skill name: `kafka-load-test`

## What gets installed

- The skill `kafka-load-test` (`SKILL.md`)
- No subagents
- No tools
- MCP servers: none

## Prerequisites

- A reachable Kafka cluster you are allowed to load
- Kafka client scripts (`kafka-producer-perf-test`, `kafka-consumer-perf-test`) as described in SKILL.md

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kafka-load-test -g -a claude-code -y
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
npx skills list -g | grep kafka-load-test
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kafka-load-test -y
```

## References

- [SKILL.md](../../../platform-engineering/kafka-load-test/SKILL.md)
- [AGENTS.md](../../../platform-engineering/kafka-load-test/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
