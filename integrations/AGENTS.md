<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-14 | Updated: 2026-12-14 -->

# integrations

**Parent context:** `../AGENTS.md`

## Purpose
Third-party **vendor API integration** skills — the technical contract for calling an
external provider safely from a backend service: auth and environments, endpoints and
fields, status machines, errors, webhooks (signature validation, idempotency, retries),
mock/test contracts, a neutral outbound-adapter blueprint (Go hexagonal), and generic
LGPD/PII guidance. The current set covers Brazilian payment, e-signature, credit-bureau,
registry, fiscal and messaging providers. Each subdirectory contains exactly one
`SKILL.md` plus a `references/` folder with the exhaustive endpoint catalogue.

## Key Files
None at this level — all content lives in subdirectories.

## Subdirectories
| Directory | Purpose |
|-----------|---------|
| `asaas-api/` | **Asaas** payments / BaaS — boleto issuing flow, customers, Pix, sub-accounts, environment-specific API keys, webhook reconciliation, sandbox (see `asaas-api/AGENTS.md`) |
| `clicksign-api/` | **ClickSign API v3** e-signature — envelopes, documents, signers, requirements, notifications, HMAC-signed webhooks and the event catalogue (see `clicksign-api/AGENTS.md`) |
| `serasa-api/` | **Serasa Experian** PJ credit bureau — Consulta CNPJ, Score Positivo PJ, negativação, recommended limit; REST vs legacy SOAP, contract-gated access, `CreditBureau` port (see `serasa-api/AGENTS.md`) |
| `serpro-api/` | **Serpro** Consulta CNPJ (Receita Federal cadastral gate, CNAE, QSA) + **Datavalid** biometric/identity validation, shared OAuth client credentials (see `serpro-api/AGENTS.md`) |
| `bigdatacorp-api/` | **BigDataCorp** datasets-on-demand — CNPJ/CPF cadastral, QSA/UBO enrichment, compliance datasets, two-header auth, per-dataset cost model (see `bigdatacorp-api/AGENTS.md`) |
| `jucesp-api/` | **JUCESP / Prodesp** São Paulo company-registry APIs — situação, representatives and powers, CNAEs; SP-only enrichment layer (see `jucesp-api/AGENTS.md`) |
| `cenprot-api/` | **CenProt / IEPTB** national protest lookup via **Direct Data** `ProtestosOnline` — token auth, sync vs async, protest signal for credit analysis (see `cenprot-api/AGENTS.md`) |
| `nuvem-fiscal-api/` | **Nuvem Fiscal** NF-e consultation — OAuth2 client credentials, Distribuição DF-e with NSU cursors, manifestação do destinatário, cStat table, access-key check digit (see `nuvem-fiscal-api/AGENTS.md`) |
| `twilio-api/` | **Twilio** notification channels — SendGrid email, Programmable Messaging SMS, WhatsApp via the Content API, webhook signature validation, outbox worker (see `twilio-api/AGENTS.md`) |

## For AI Agents

### Working In This Directory
- Every immediate subdirectory must contain a `SKILL.md` matching the contract in the
  root `CLAUDE.md`; `scripts/validate-skills.sh` walks this domain (it is in `DOMAIN_DIRS`).
- Naming: `<vendor>-api` in kebab-case; frontmatter `name:` equals the directory name.
- **Public repo.** Never commit real API keys, tokens, webhook secrets (sandbox ones
  included), real CPF/CNPJ values, account ids, IPs or organisation-specific service
  names. Examples use placeholders (`<cnpj>`, `<API_KEY>`) and `example.com`.
- Do not invent vendor facts: claims come from the vendor's public documentation; when
  a wire detail is contract-gated or unverified, keep the "(confirm)" caveat.
- Business/risk policy (score thresholds, what disqualifies a company) is out of scope —
  these skills are the technical integration contract.

### Testing Requirements
- `./scripts/validate-skills.sh` from the repo root.

## Dependencies

### External
- None at runtime — these skills are documentation.

## Manual Notes

<!-- MANUAL: -->
