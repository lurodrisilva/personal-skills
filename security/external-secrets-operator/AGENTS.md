<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# external-secrets-operator

**Parent context:** `../AGENTS.md`

## Purpose
Secret delivery from **AWS Secrets Manager** to Kubernetes pods with the **External Secrets Operator** — the path (JSON payload → ClusterSecretStore → ExternalSecret → Secret → pod), Pod Identity / IRSA auth, IAM prefix allowlist, adding keys, rotation with `force-sync` + rollout restart, `creationPolicy` vs `deletionPolicy`, and the traps that make a sync look green while the pod keeps the old value.

## Key Files
| File | Description |
|------|-------------|
| `SKILL.md` | The skill — frontmatter (`name: external-secrets-operator`, `description`, `license`, `compatibility`, `metadata` with `metadata.domain`, `metadata.platform`, `metadata.provider`, `metadata.tool`, `metadata.pattern`) and body |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- Keep the skill generic: no organisation names, account IDs, hostnames, IP addresses or channel names.
- The frontmatter `name` (`external-secrets-operator`) is the install identifier used by `npx skills add --skill`; do not rename it without updating `docs/skills/security/external-secrets-operator.md`.
- Verify version-sensitive API claims against current official documentation before changing them.

### Testing Requirements
- `scripts/validate-skills.sh` covers `security/` — frontmatter, a non-empty body, and an even number of code fences.
- After editing the frontmatter, check that `yq '.description | type' SKILL.md` returns `!!str`.

### Common Patterns
- Rules first, then examples; code blocks are complete and copy-pasteable.

## Dependencies

### Internal
- `../../scripts/validate-skills.sh` — validator.
- `../../README.md` — skill table row.
- `../../docs/skills/security/external-secrets-operator.md` — install page.

### External
- None at runtime — this skill is documentation.

## Manual Notes

<!-- MANUAL: -->
