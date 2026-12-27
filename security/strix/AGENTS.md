<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-27 | Updated: 2026-12-27 -->

# strix

**Parent context:** [`../AGENTS.md`](../AGENTS.md)

## Purpose

Skill for **Strix**, the AI pentest agent: installation, model and key placement, authorized scans, results, CI gates, the hosted platform and MCP. A scan attacks its target, so the contract puts written authorization, network-level scope and a human approval before every run.

## Key Files

| File | Description |
|---|---|
| `SKILL.md` | The contract: principles, threat model, Phases A–F, anti-patterns, checklist, references |

## Subdirectories

| Directory | Purpose |
|---|---|
| `tools/` | Read-only guard CLI, `strix-guard` MCP server, doctor, installer check, self-test, example files (see `tools/AGENTS.md`) |

## For AI Agents

### Working In This Directory

- Take facts from the official docs, the source or the live API reference, and add the URL to the References section. Strix blog posts are vendor claims.
- Do not pin Strix release numbers in the text. Use `<version>`.
- Never add a tool that starts a scan, uploads source or spends money.
- Keep the two exit-code tables apart: local `strix` and `strix cloud` give `2` different meanings.
- Keep statements read from code marked *(source)*.

### Testing Requirements

- `./scripts/validate-skills.sh` exits 0.
- `bash security/strix/tools/strix-selftest.sh` ends with `SELFTEST PASSED`.

### Common Patterns

- Phase letters in `SKILL.md` match the agents' descriptions. Change both together.
- Example hosts use `example.com`; the practice target is OWASP Juice Shop on localhost.

## Companion Subagents

`../../.claude/agents/`: `strix-installer` (A), `strix-model-config` (B), `strix-pentest-operator` (C), `strix-findings-triager` (D), `strix-ci-gatekeeper` (E), `strix-cloud-mcp-integrator` (F).

## Dependencies

### Internal

- `../openhack/` (sibling scanner), `../1password/` (keys), `../kubernetes-security/`
- `../../platform-engineering/github-actions/`, `../../operations/agentic-k8s-ops/` (blast-radius reasoning)
- `../../docs/skills/security/strix.md` (install page), `../../docs/mcp/README.md` (MCP registration)

### External

- Strix CLI, Docker, Python 3.9+ for the tools

## Manual Notes

<!-- MANUAL: notes below this line are preserved on regeneration -->
