<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# bedrock-python

**Parent context:** `../AGENTS.md`

## Purpose
Python + **Amazon Bedrock** with boto3 — the Converse API (primary) and ConverseStream, `invoke_model`, tool use / function calling, guardrails, multi-modal inputs (documents, images), async inference, retries and error handling.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: bedrock-python`, `description`, `license`, `compatibility`, `metadata` with `metadata.language`, `metadata.platform`, `metadata.service`, `metadata.sdk`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`bedrock-python`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/ai/bedrock-python.md`.
- Verify version-sensitive API claims against current official documentation before changing them.

### Testing Requirements
- `scripts/validate-skills.sh` does **not** walk `ai/`; check by hand: `yq '.description | type' SKILL.md` returns `!!str` and `grep -c '^\s*```'` is even in `SKILL.md`.

### Common Patterns
- Rules first, then examples; code blocks are complete and copy-pasteable.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator (does not cover `ai/`).
- `../../README.md` — skill table row.
- `../../docs/skills/ai/bedrock-python.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
