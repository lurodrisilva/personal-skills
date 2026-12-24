<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-06-03 | Updated: 2026-08-31 | DEEPINIT: 2026-06-03 -->

# ai

**Parent context:** `../AGENTS.md`

## Purpose
AI-tooling skills — guidance for tools that AI coding assistants drive or integrate with (knowledge-graph builders, MCP servers, agent-facing CLIs). Each subdirectory contains exactly one `SKILL.md` that Claude Code / opencode auto-loads when a project matches the skill's `description`. This is a domain directory parallel to `engineering/`, `platform-engineering/`, `operations/`, `security/`, and `networking/`.

## Key Files
None at this level — all content lives in subdirectories.

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `bedrock-python/` | Amazon Bedrock from Python (boto3) — Converse/ConverseStream, tool use, guardrails, multi-modal, async inference (see `bedrock-python/AGENTS.md`) |
| `graphify/` | Graphify codebase knowledge-graph CLI/MCP — `graphifyy` package, `/graphify` slash command, NetworkX `graph.json`, tree-sitter + LLM extraction, MCP serve, PR impact (see `graphify/AGENTS.md`) |
| `hermes-agent/` | Hermes Agent (Nous Research) autonomous agent framework — script-only install, `~/.hermes` config contract, profiles/distributions, skills + memory + SOUL.md, cron/hooks/gateway, providers + MCP client/server, iron-proxy egress; ships 3 read-only `tools/` scripts + 6 companion subagents in `.claude/agents/` (see `hermes-agent/AGENTS.md`) |
| `kapso-whatsapp/` | Kapso (kapso.ai) WhatsApp platform for developers and AI agents — three APIs behind one key (WhatsApp Meta-mirror `v24.0`, Platform, Workflows), `@kapso/whatsapp-cloud-api` SDK + `@kapso/cli`, webhooks (HMAC/buffering/auto-pause), workflows + Cloudflare-Worker functions, customer onboarding setup links, Project MCP + Docs MCP + agent runtimes (Chat SDK/OpenClaw/Hermes/n8n); ships 3 read-only `tools/` scripts + 5 companion subagents in `.claude/agents/` (see `kapso-whatsapp/AGENTS.md`) |
| `langgraph-agent/` | LangGraph agents — StateGraph, state/reducers, tool nodes, checkpointing, human-in-the-loop, multi-agent, streaming (see `langgraph-agent/AGENTS.md`) |
| `obsidian-brain/` | Obsidian vault as an LLM-maintained knowledge base — scaffold, 8 operational sub-skills, typed relations, code-KB bridge (see `obsidian-brain/AGENTS.md`) |
| `supermemory/` | Supermemory (supermemory.ai) memory/context API for agentic workflows — v3/v4 REST (documents/conversations/search/memories/profiles/container-tags/connections/settings), TS + Python SDKs, `@supermemory/tools` v2 framework wrappers, Memory MCP + Docs MCP + Claude Code plugin, self-hosted single binary on :6767; ships 3 read-only `tools/` scripts + 5 companion subagents in `.claude/agents/` (see `supermemory/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- Every immediate subdirectory must contain a `SKILL.md` matching the contract in the root `CLAUDE.md` (`name`, `description`, `license`, `compatibility`, non-empty `metadata` map; non-empty body; balanced fences).
- Naming convention here: descriptive kebab-case, typically the tool name (e.g. `graphify`).
- Directory name is the stable reference — `README.md` links to it; the SKILL.md `name:` field may differ.
- `description:` opens with `MUST USE when …` and exhaustively lists trigger phrases / file patterns — this is what auto-detection matches on.

### Testing Requirements
- **`scripts/validate-skills.sh` does NOT walk this directory** — its `DOMAIN_DIRS` covers `engineering/`, `platform-engineering/`, `operations/`, `security/`, and `networking/`, not `ai/`. After editing any SKILL.md here, manually verify:
  1. YAML frontmatter parses and contains `name`, `description`, `license`, `compatibility`, non-empty `metadata` map.
  2. Markdown body after the closing `---` is non-empty.
  3. Fenced code-block markers are even in count.
- Quick manual check (mirrors the validator logic):
  ```bash
  f=ai/<skill>/SKILL.md
  fm=$(awk '/^---$/{n++} n==1 && !/^---$/{print} n==2{exit}' "$f")
  echo "$fm" | yq eval '.' - >/dev/null && echo "yaml ok"
  grep -cE '^\s*```' "$f"   # must be even
  ```

### Common Patterns
- Body structure: non-negotiable rules first → "When to use" matrix → patterns with concrete commands/code → anti-patterns table → pre-done verification checklist.
- Tool skills enumerate exact install commands and call out install gotchas (e.g. Graphify's `graphifyy` package vs `graphify` command).

## Dependencies

### Internal
- `../scripts/validate-skills.sh` — does **not** validate this tree; its `DOMAIN_DIRS` covers `engineering/`, `platform-engineering/`, `operations/`, `security/`, and `networking/`, not `ai/`. Validate manually (or add `ai` to `DOMAIN_DIRS` to opt in).
- `../README.md` — should reference skills in this domain; add a row when a new skill lands.
- `../CLAUDE.md` — authoritative SKILL.md contract and repo layout.

## Manual Notes

<!-- MANUAL: -->
