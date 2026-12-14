# kafka-strimzi-operator

> Author, deploy, size, tune and performance-test Apache Kafka on Kubernetes with the Strimzi operator (KRaft).

Skill source: [`platform-engineering/kafka-strimzi-operator/SKILL.md`](../../../platform-engineering/kafka-strimzi-operator/SKILL.md) · Skill name: `kafka-strimzi-operator`

## What gets installed

- The skill `kafka-strimzi-operator` (`SKILL.md`)
- No subagents
- No tools
- MCP servers: none

## Prerequisites

- A Kubernetes cluster and `kubectl`
- Helm or manifests to install the Strimzi Cluster Operator

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill kafka-strimzi-operator -g -a claude-code -y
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
npx skills list -g | grep kafka-strimzi-operator
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s kafka-strimzi-operator -y
```

## References

- [SKILL.md](../../../platform-engineering/kafka-strimzi-operator/SKILL.md)
- [AGENTS.md](../../../platform-engineering/kafka-strimzi-operator/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
