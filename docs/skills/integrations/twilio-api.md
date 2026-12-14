# twilio-api

> Twilio integration playbook: SendGrid email, SMS and WhatsApp via Programmable Messaging, webhooks and signature validation, from a Go service.

Skill source: [`integrations/twilio-api/SKILL.md`](../../../integrations/twilio-api/SKILL.md) · Skill name: `twilio-api`

## What gets installed

- The skill: `integrations/twilio-api/SKILL.md`.
- References: `references/sendgrid-email.md`, `references/programmable-messaging-sms-whatsapp.md`, `references/webhooks-and-signatures.md`, `references/go-integration.md`.
- No subagents.
- No tools.
- No repo-owned MCP server.

## Prerequisites

- A vendor account and API credentials (Twilio account SID and auth token or API key, SendGrid API key), plus an approved WhatsApp sender or templates if WhatsApp is used. Keep all credentials in your secret store, never in the repo.

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill twilio-api -g -a claude-code -y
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
npx skills list -g | grep twilio-api
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s twilio-api -y
```

## References

- [`SKILL.md`](../../../integrations/twilio-api/SKILL.md)
- [`AGENTS.md`](../../../integrations/twilio-api/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
