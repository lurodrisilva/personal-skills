---
name: nuvem-fiscal-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to the
  **Nuvem Fiscal API** for **NF-e consultation / validation** (NOT emission) — typically from a backend
  service acting as the outbound adapter that validates notas fiscais to back **antecipação de
  recebíveis** (receivables anticipation). Covers the REST API base `https://api.nuvemfiscal.com.br`,
  **OAuth2 `client_credentials`** auth at `https://auth.nuvemfiscal.com.br/oauth/token` (credentials in the
  form-urlencoded body, scopes like `nfe`, `nfce`, `nfse`, `cte`, `mdfe`, `empresa`, `cnpj`, `cep`, and
  `distribuicao-nfe`, token `expires_in` up to 30 days → cache & reuse), and the hard prerequisite of
  **cadastrar a empresa + certificado digital A1** before any SEFAZ call. Covers the consultation surface
  — `GET /nfe`, `GET /nfe/{id}`, `GET /nfe/{id}/xml`, `GET /nfe/{id}/pdf`, `GET /nfe/{id}/cancelamento`,
  `GET /nfe/{id}/carta-correcao`, and `GET /nfe/sefaz/status` (status do serviço SEFAZ) — and the
  **Distribuição DF-e** flow that is the only way to pull notes you are **not the emitter of**:
  `POST /distnfe/distribuicoes` (body `cpf_cnpj` + `ambiente` + one of `ult_nsu` | `nsu` | `chave`),
  `GET /distnfe/distribuicoes`, `GET /distnfe/documentos` (paged `$top`/`$skip`/`$inlinecount`, returns
  resumos, NF-e completas e eventos). Covers the **manifestação do destinatário** events (Ciência 210210,
  Confirmação da Operação 210200, Desconhecimento 210220, Operação não Realizada 210240) — Confirmação both
  proves the debtor acknowledges the operation and **blocks the issuer from cancelling the NF-e**, the
  cornerstone of a safe receivable backing. Covers **NSU incremental control** (persist `ult_nsu` per CNPJ,
  never replay from 0 — SEFAZ throttles distribuição and returns *consumo indevido* cStat 656 if hammered),
  the **antecipação validation pipeline** (chave mod-11 check → status `cStat 100` Autorizada → not
  cancelled (101/110) → manifestação → continuous re-consulta for late cancellation), `ambiente`
  `producao` vs `homologacao` (homologação has NO fiscal value), pagination, error/`cStat` handling,
  idempotent decisions, and wiring into a **Go Hexagonal/Clean service** as an outbound adapter (port owned
  by the application layer, adapter in `internal/adapter/outbound/external/nuvemfiscal`). Triggers on
  phrases — "nuvem fiscal", "nuvemfiscal", "consulta nf-e", "consultar nota fiscal", "validar nota
  fiscal", "distribuição dfe", "distnfe", "manifestação do destinatário", "antecipação de recebíveis",
  "lastro nf-e", "nota fria", "NfeDistribuicaoDFe", "cStat 100", "chave de acesso 44 dígitos",
  "certificado a1 nuvem fiscal". Triggers on config keys like `NUVEM_FISCAL_CLIENT_ID` /
  `NUVEM_FISCAL_CLIENT_SECRET` / `NUVEM_FISCAL_BASE_URL` / `NUVEM_FISCAL_SCOPES` and on Go files under
  `internal/adapter/outbound/external/nuvemfiscal/`. Emphasizes **never logging the certificate,
  `client_secret`, access token, CNPJ or commercial values; caching the 30-day token instead of minting one
  per request; persisting NSU to avoid consumo indevido; never anticipating on a resumo alone; never
  confusing producao with homologacao; and treating cancellation/manifestação as a continuous monitor, not
  a one-shot check**.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: nuvem-fiscal
  protocol: rest-oauth2-client-credentials
  pattern: outbound-adapter
  region: brazil
---

# Nuvem Fiscal API — NF-e Consultation Playbook (Receivables Backing)

You are building or maintaining the **outbound adapter** for **Nuvem Fiscal**, used for **consulting and
validating NF-e** (Nota Fiscal Eletrônica de mercadoria, modelo 55). Nuvem Fiscal is the aggregator that
fronts SEFAZ over a clean REST API; use it to answer one question with fiscal authority: **"is this NF-e
authentic, authorized, not cancelled, and acknowledged by the buyer?"** — the gate that lets a receivable
backed by that note be anticipated.

This skill is the **consultation / validation** contract. It is *not* about emitting notes. The exhaustive
endpoint/field catalog lives in `references/api-reference.md`; the anticipation decision pipeline and the Go
adapter blueprint live in `references/receivables-integration.md`. This file is the spine.

> **Scope note:** the *credit policy* — which notes qualify, haircut, concentration limits, who the debtor
> must be, retention — is a business decision outside this skill. This skill is the *technical* integration
> contract.

> **Why an aggregator and not direct SEFAZ:** Nuvem Fiscal abstracts the SOAP/mTLS/per-UF SEFAZ webservices
> behind REST + OAuth2 and manages the A1 certificate handshake. SEFAZ remains the source of truth; Nuvem
> Fiscal is the hop. If the integration ever moves direct-to-SEFAZ, the *port* stays and only the adapter
> changes. Confirm all field names against the live documentation before pinning.

---

## NON-NEGOTIABLES (flag any violation before anything else)

1. **The A1 certificate, `client_secret`, and the access token never reach the repo, a log line, a trace
   attribute, or a values file.** The certificate is uploaded to Nuvem Fiscal once (per empresa) and held
   there; `NUVEM_FISCAL_CLIENT_ID` / `NUVEM_FISCAL_CLIENT_SECRET` come from the environment / secret
   store. A certificate or secret in git is a reportable incident.
2. **The OAuth2 token is cached and reused, never minted per request.** `expires_in` is up to **30 days**
   (2 592 000 s). Fetch once, store in memory, refresh proactively before expiry (e.g. at 80 % of
   lifetime) or reactively on a `401`. Minting a token per call wastes the auth endpoint and leaks
   credentials into more places. Never log the token.
3. **Distribuição is incremental by NSU — persist `ult_nsu` per CNPJ and never replay from 0.** SEFAZ
   distributes documents sequentially by NSU (Número Sequencial Único). Each pull advances a cursor; store
   the last `maxNSU` you consumed per (CNPJ, ambiente) and resume from it. Replaying from 0 or polling too
   aggressively triggers SEFAZ **"consumo indevido" (cStat 656)** and gets the CNPJ throttled. Respect the
   distribuição interval (≈1 pull/hour per CNPJ unless new documents arrive).
4. **Never anticipate on a `resumo` (resNFe) alone.** Distribuição first returns a **resumo** of the NF-e
   (chave, valor, emitente, situação). The resumo is a signal, not proof. Before releasing funds you need
   the note **Autorizada (`cStat 100`)**, confirmed **not cancelled**, and — for credit safety — a
   **Confirmação da Operação** by the debtor. Treat resumo-only as "pending validation".
5. **`ambiente: producao` and `ambiente: homologacao` must be impossible to confuse.** Homologação notes
   have **no fiscal value** — they are test data. Drive `ambiente` from config, stamp it on every audit
   record, and never let a homologação response advance a real receivable.
6. **Validation is a continuous monitor, not a one-shot check.** A note can be **cancelled after** you
   anticipated, within the legal cancellation window. After the initial approval, keep pulling distribuição
   (NSU cursor) for the assignor's CNPJ to catch late **cancelamento (110111)** and **manifestação** events
   for the chaves you are exposed to. A one-time consult is a credit hole.
7. **CNPJ, emitente/destinatário identity, chave de acesso and commercial values are sensitive.** LGPD plus
   commercial-confidential data. Log the **chave** only where strictly needed (and never the full XML or
   values) — prefer an internal opaque id for the receivable. Redact request/response bodies in HTTP debug
   logging.
8. **Every decision is idempotent and keyed by the chave de acesso.** A retry (network blip, redeploy,
   redelivered distribuição doc) must not double-process a note or double-release funds. Dedupe by
   (chave, ambiente) and persist the validation verdict + the NSU it came from.
9. **Read `cStat`, don't guess from HTTP status.** HTTP `200` from Nuvem Fiscal means "the call succeeded",
   **not** "the note is good". The SEFAZ verdict is in the body's `cStat`/`status` (`100` = autorizada,
   `101` = cancelada, `110`/`301`/`302` = denegada, `656` = consumo indevido, …). Branch on `cStat`, keep a
   `default` for unknown codes, and fail closed (do **not** anticipate) on anything you don't explicitly
   recognize as good.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the Nuvem Fiscal outbound adapter | **Yes** |
| Consulting an NF-e by chave / id to validate it before anticipating a receivable | **Yes** |
| Pulling notes issued **against** a CNPJ via Distribuição DF-e (third-party access) | **Yes** |
| Handling manifestação do destinatário (ciência / confirmação / desconhecimento) | **Yes** — technical side; the *policy* is a business decision |
| Building the anticipation validation pipeline (chave → cStat → manifestação → monitor) | **Yes** |
| Wiring OAuth2 token caching, NSU cursor persistence, consumo-indevido backoff | **Yes** |
| Debugging a `401`, a `cStat 656` (consumo indevido), or empty distribuição results | **Yes** |
| **Emitting** an NF-e / NFC-e / NFS-e through Nuvem Fiscal | **No** — consultation-only; emission is a different surface |
| Deciding the credit policy / haircut / who qualifies for anticipation | **No** — business decision |
| Generic Go Hexagonal/Clean structure unrelated to Nuvem Fiscal | **No** — a Go hex/clean skill |
| A different fiscal aggregator | **No** — wrong provider; the adapter pattern transfers, the wire contract does not |
| The e-signature / assignment document flow | **No** — an e-signature skill |

---

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Internal platform              Integration service (Go hex/clean)             Nuvem Fiscal → SEFAZ
  ┌───────────────┐  validate    ┌──────────────────────────────────────┐    ┌────────────────────┐
  │ receivables / │  intent      │ inbound/http        application       │    │ api.nuvemfiscal     │
  │ credit        │────────────▶ │  ValidateHandler ─▶ ValidateNFe       │    │  .com.br            │
  │ service       │              │                      UseCase           │    │                     │
  └───────────────┘              │                        │ port:         │    │  GET  /nfe/{id}     │
                                 │                        ▼ FiscalGateway ──▶  │  GET  /nfe/sefaz/   │
                                 │  outbound/external/nuvemfiscal.Client  │REST│        status        │
                                 │   - GET  /nfe/{id}                     │OAuth  POST /distnfe/    │
                                 │   - GET  /nfe/sefaz/status             │────▶│        distribuicoes │
                                 │   - POST /distnfe/distribuicoes        │    │  GET  /distnfe/      │
                                 │   - GET  /distnfe/documentos           │    │        documentos    │
                                 │   Authorization: Bearer <cached token> │    └─────────┬───────────┘
                                 │                                        │              │ SEFAZ
                                 │  scheduler / worker                    │   cStat 100/101/110/656…
                                 │   NSU cursor per CNPJ ──────────────────────────────┘ resumo+NFe+eventos
                                 │   late-cancel / manifestação monitor   │
                                 └──────────────────────────────────────┘
```

**Invariants:**

- **Credentials live only in the integration service.** The receivables/credit service expresses *intent*
  ("validate this note backing this receivable"); the integration service owns the Nuvem Fiscal contract,
  the token, and the NSU cursors.
- **Outbound is a port.** The application layer defines a `FiscalGateway` interface; the Nuvem Fiscal
  client implements it in `internal/adapter/outbound/external/nuvemfiscal`. Domain/application never import
  Nuvem Fiscal HTTP types. See `references/receivables-integration.md`.
- **The NSU cursor is durable state.** Persist `(cnpj, ambiente) → ult_nsu` in a store, advance it
  transactionally with the documents you processed. It is the backbone of both completeness and
  consumo-indevido avoidance.
- **Hot path is cheap; monitoring is scheduled.** The initial validation is a small number of calls; the
  late-cancellation/manifestação watch is a scheduled distribuição sweep, not per-request polling.

---

## API FUNDAMENTALS

### Hosts, auth, headers

```
API base:     https://api.nuvemfiscal.com.br
Auth server:  https://auth.nuvemfiscal.com.br/oauth/token

Authorization: Bearer <access_token>            # on every API call
Accept:        application/json
Content-Type:  application/json                  # on writes (POST)
```

### OAuth2 — `client_credentials` (credentials in the form body)

```bash
curl -X POST https://auth.nuvemfiscal.com.br/oauth/token \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials" \
  -d "client_id=$NUVEM_FISCAL_CLIENT_ID" \
  -d "client_secret=$NUVEM_FISCAL_CLIENT_SECRET" \
  -d "scope=nfe distribuicao-nfe empresa"
# → { "access_token": "...", "token_type": "Bearer", "expires_in": 2592000, "scope": "nfe distribuicao-nfe empresa" }
```

- Credentials go in the **body** (form-urlencoded), **not** Basic auth.
- `scope` is **space-separated**. Request only what you use. Known scopes include `empresa`, `cep`, `cnpj`,
  `nfe`, `nfce`, `nfse`, `cte`, `mdfe`, and **`distribuicao-nfe`** (required for the Distribuição DF-e
  surface). Confirm the exact distribuição scope string against the live reference before pinning it.
- `expires_in` is up to **30 days** — cache and reuse (non-negotiable #2).

### Prerequisite — empresa + certificado A1 (do this once, before any SEFAZ call)

SEFAZ consultation and distribuição require the company to be registered in Nuvem Fiscal **with its A1
digital certificate uploaded** (scope `empresa`). For the receivables case the relevant CNPJ is the
**assignor/seller** (the note's emitter / the party you have authorization to act for) — distribuição only
returns documents for a CNPJ whose certificate Nuvem Fiscal holds. Without this, every consult fails. The
empresa + certificate provisioning steps are in `references/api-reference.md` → Pré-requisitos.

---

## CONSULTATION SURFACE (notes you emitted / have by id)

| Method | Path | Returns |
|--------|------|---------|
| `GET` | `/nfe` | List NF-e (paged) |
| `GET` | `/nfe/{id}` | NF-e detail + current SEFAZ situação (`cStat`/`status`) |
| `GET` | `/nfe/{id}/xml` | Authorized NF-e XML |
| `GET` | `/nfe/{id}/pdf` | DANFE PDF |
| `GET` | `/nfe/{id}/cancelamento` | Cancellation status / event |
| `GET` | `/nfe/{id}/carta-correcao` | Carta de correção |
| `GET` | `/nfe/sefaz/status` | **Status do serviço na SEFAZ Autorizadora** — health gate before a batch |

> `{id}` is Nuvem Fiscal's internal NF-e id (returned when a note is emitted/registered through Nuvem
> Fiscal). **To validate a note you are NOT the emitter of (the receivables case), you do not have an
> `{id}` — go through Distribuição DF-e below.** Use `/nfe/sefaz/status` as a pre-flight: if SEFAZ is down,
> fail to "pending", never to "approved".

---

## DISTRIBUIÇÃO DF-e — the third-party access path (the core of the backing check)

This is how you obtain notes and events for a CNPJ over which you have authorization, **without being the
emitter**. It is the API equivalent of SEFAZ `NFeDistribuicaoDFe`.

### 1. Request a distribution — `POST /distnfe/distribuicoes`

```jsonc
// Content-Type: application/json   — pick exactly ONE distribution mode
{
  "cpf_cnpj": "<cnpj>",            // CNPJ whose documents to pull (cert must be registered)
  "ambiente": "producao",          // "producao" | "homologacao"
  "ult_nsu": "<nsu>"     // resume from last consumed NSU (incremental sweep)
  // OR "nsu":   "<nsu>" // fetch one specific NSU
  // OR "chave": "<44-digit key>"  // fetch by a specific NF-e access key
}
// → returns the distribution batch (documents available from ult_nsu onward, plus the new maxNSU)
```

- **`ult_nsu` mode** is the normal incremental sweep: pass your stored cursor, get everything since,
  advance the cursor to the returned `maxNSU`. This is what the monitor runs on a schedule.
- **`chave` mode** fetches a single note by its 44-digit access key — useful for an on-demand validation of
  a specific receivable, when allowed for the CNPJ.
- Persist the returned cursor; **never** loop back to `ult_nsu: 0` (non-negotiable #3, `cStat 656`).

### 2. List distributions / documents

| Method | Path | Notes |
|--------|------|-------|
| `GET` | `/distnfe/distribuicoes` | List distribution requests made |
| `GET` | `/distnfe/documentos` | Distributed documents — query `cpf_cnpj`, `ambiente`; paged `$top` (1–100), `$skip`, `$inlinecount` |

Distributed documents come in three shapes (full schemas in `references/api-reference.md`):

- **`resNFe` — resumo da NF-e**: chave, emitente, valor, `cSitNFe` (situação). A *signal*, not proof.
- **NF-e completa (procNFe)**: the full authorized XML — available once the destinatário has given
  **Ciência** or **Confirmação** (or you are the emitter).
- **Eventos (resEvento / procEvento)**: cancelamento (110111), carta de correção (110110), and the
  manifestação events below.

---

## MANIFESTAÇÃO DO DESTINATÁRIO (the credit-safety lever)

Manifestação is the destinatário (the **debtor/payer**) declaring their relationship to a note. For
receivables it is the difference between "status looks fine" and "the debtor acknowledges the operation".

| Event | Code | Meaning | Effect for the backing check |
|-------|------|---------|------------------------------|
| Ciência da Operação | `210210` | "I'm aware of this note" | Unlocks full XML download; weak signal |
| **Confirmação da Operação** | **`210200`** | "Operation happened, goods received" | **Strong: operation acknowledged AND issuer can no longer cancel the NF-e** |
| Desconhecimento da Operação | `210220` | "I did not request this" | **Kill switch** — possible nota fria; do not anticipate |
| Operação não Realizada | `210240` | "Requested but not completed" | **Kill switch** — refuse |

> **Confirmação da Operação (210200)** is the gold standard before releasing funds: it both confirms the
> receivable is real (anti-fraud) and **locks the issuer out of cancelling** — closing the "cancel after
> assignment" hole. The exact endpoint/body for *registering* a manifestação event in Nuvem Fiscal is in
> `references/api-reference.md` → Manifestação; confirm the path against the live reference. Whether to
> require Confirmação (vs accept Ciência) per product is a business decision.

---

## THE ANTICIPATION VALIDATION PIPELINE (summary — full detail in `references/receivables-integration.md`)

Run in order; fail **closed** (do not anticipate) on any miss:

1. **Local chave check** — 44 digits, structure (UF/AAMM/CNPJ/modelo/série/nº/tpEmis/cNF), **mod-11 check
   digit**. Reject junk before hitting the API.
2. **SEFAZ pre-flight** — `GET /nfe/sefaz/status`. If down → verdict `pending`, retry later.
3. **Fetch the note** — by `chave` via distribuição (third-party) or `GET /nfe/{id}` (emitter).
4. **Require `cStat 100` (Autorizada)** — reject `101` (cancelada), `110`/`301`/`302` (denegada).
5. **Check events** — no cancelamento (110111); read carta de correção (110110) if present.
6. **Require manifestação per policy** — ideally **Confirmação (210200)**; hard-stop on Desconhecimento
   (210220) / Operação não Realizada (210240).
7. **Record verdict idempotently** — keyed by (chave, ambiente), with the NSU it came from.
8. **Schedule the monitor** — keep sweeping distribuição for the CNPJ during the risk window to catch late
   cancellation / manifestação; reverse/flag the receivable on a kill event.

---

## RATE LIMITS & "CONSUMO INDEVIDO"

- **Nuvem Fiscal API** has its own request limits (plan-dependent) — back off on `429`, prefer the
  scheduled NSU sweep over tight polling.
- **SEFAZ distribuição** independently throttles: pulling too often / replaying NSUs returns **`cStat 656`
  "Consumo Indevido"**, which temporarily blocks the CNPJ. The contract: **one sweep per ~hour per CNPJ**
  unless a new-document signal says otherwise, always resuming from the stored `ult_nsu`. Treat `656` as
  "back off hard and lengthen the interval", not "retry now".

---

## ERRORS & `cStat` HANDLING

- **HTTP layer (Nuvem Fiscal):** `400` malformed, `401` bad/expired token (refresh & retry once), `403`
  scope/permission, `404` unknown id, `422` validation, `429` rate limit (back off).
- **SEFAZ layer (`cStat` in the body):** `100` Autorizada (good) · `101` Cancelada · `110`/`301`/`302`
  Denegada · `656` Consumo Indevido · plus rejection codes. **Branch on `cStat`, keep a `default`, fail
  closed.** Full table in `references/api-reference.md`.
- Never echo a raw SEFAZ/Nuvem Fiscal error containing CNPJ/values straight into logs — log the `cStat`, the
  HTTP status, and your internal receivable id.

---

## TESTING & MOCKS

- Use `httptest` or a mock server for the token endpoint, `/nfe/*` and `/distnfe/*`; cover `cStat`
  100/101/656, paged distribuição, `401` → refresh, and `429`. Mocks do not prove SEFAZ behavior — validate
  against the `homologacao` environment, and remember it has no fiscal value.

---

## INTEGRATING INTO A GO SERVICE

Full hex/clean blueprint (port interface, client struct, token cache, NSU cursor store, the validation use
case, the scheduled monitor, retries/backoff, idempotency, tests) is in
`references/receivables-integration.md`. The essentials:

- **Port (application/domain owns it):** `FiscalGateway` with methods like
  `ConsultByChave(ctx, chave, ambiente) (NFeStatus, error)`, `ConsultByID(ctx, id) (NFeStatus, error)`,
  `SefazStatus(ctx, ambiente)`, `Distribute(ctx, cnpj, ambiente, cursor) (Batch, error)`. The domain speaks
  fiscal concepts (chave, situação, manifestação), **not** Nuvem Fiscal JSON.
- **Adapter (`internal/adapter/outbound/external/nuvemfiscal`):** the only place that knows the OAuth2 dance,
  the cached token, the `/nfe` and `/distnfe` paths. Compile-time check
  `var _ port.FiscalGateway = (*Client)(nil)`. Map DTOs ↔ domain here; never leak them inward.
- **Token cache + NSU store:** in-memory token with proactive refresh; durable `(cnpj, ambiente) → ult_nsu`
  cursor advanced transactionally with processed documents.
- **Resilience:** per-request timeout, retry-once on `401` after refresh, jittered backoff on `429`/`5xx`,
  hard backoff on `cStat 656`, idempotent verdict keyed by chave.
- **Config:** `NUVEM_FISCAL_BASE_URL`, `NUVEM_FISCAL_AUTH_URL`, `NUVEM_FISCAL_CLIENT_ID`,
  `NUVEM_FISCAL_CLIENT_SECRET`, `NUVEM_FISCAL_SCOPES`, `NUVEM_FISCAL_AMBIENTE` — all from env.

---

## COMPLIANCE & DATA (LGPD)

- **LGPD + commercial confidentiality:** CNPJ, emitente/destinatário identity, chave, and NF-e values are
  sensitive. Keep them out of logs/traces; store the minimum the credit decision requires, for as long as
  required by your retention policy.
- **Fiscal validity:** only `ambiente: producao` notes are real. Homologação is for wiring/tests — never let
  a homologação verdict back a real receivable.
- **Legal authorization:** consulting a third party's notes needs a legal basis (e.g. power of attorney /
  mandate) — a legal decision; the API only requires the certificate to be registered.
- **Auditability:** record, per validated receivable, the chave, the `cStat`, the manifestação state, the
  `ambiente`, and the NSU/timestamp the verdict came from — so a credit decision can be reconciled without
  re-fetching the full note.

---

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do instead |
|--------------|--------------|------------|
| Minting an OAuth token per request | Auth endpoint abuse, secret exposure | Cache up to 30 days; refresh on `401` |
| Replaying distribuição from NSU 0 | `cStat 656`, throttled CNPJ | Persist `ult_nsu` per (CNPJ, ambiente) |
| Anticipating on a `resNFe` alone | Signal, not proof | Require `cStat 100` + events + manifestação |
| Trusting HTTP `200` as "note is good" | Verdict is in `cStat` | Branch on `cStat`, default fail closed |
| One-shot validation | Late cancellation is the real risk | Scheduled monitor sweep |
| Mixing `homologacao` and `producao` | Test data backs real money | `ambiente` from config, stamped on audit |
| Advancing the NSU before the batch is durably processed | A crash skips documents | Advance transactionally after processing |
| Logging chave/XML/values or the secret | LGPD + commercial exposure | Opaque internal id, redaction |
| Treating `656` as "retry now" | Deeper throttling | Back off hard, lengthen the interval |
| Using this skill for emission | Different surface | Consult the emission docs |

---

## PRE-DONE CHECKLIST

- [ ] Empresa + A1 certificate registered; scopes minimal (`nfe distribuicao-nfe empresa`).
- [ ] Token cached, refreshed proactively or on `401`; never logged.
- [ ] NSU cursor durable per (CNPJ, ambiente); advanced transactionally; no replay from 0.
- [ ] Chave mod-11 check runs before any API call; verdict idempotent by (chave, ambiente).
- [ ] `cStat 100` required; `default` branch fails closed; `656` handled with hard backoff.
- [ ] Manifestação per policy; Desconhecimento/Não Realizada are hard stops.
- [ ] Monitor scheduled for late cancellation/manifestação.
- [ ] `ambiente` from config and stamped on audit records; no PII/secrets in logs.
- [ ] Field names / the manifestação path confirmed against the live OpenAPI.

---

## REFERENCES

- `references/api-reference.md` — full endpoint catalog (auth, empresa/certificado pré-requisitos, the
  `/nfe` consultation surface, the `/distnfe` distribuição surface with request/response schemas,
  manifestação events, pagination, `cStat` table, rate limits).
- `references/receivables-integration.md` — the anticipation decision pipeline in depth (chave mod-11, state
  machine, kill events) and the Go Hexagonal/Clean adapter blueprint (port, client, token cache, NSU cursor,
  scheduled monitor, idempotency, tests).

**Official documentation (verify against these — the API evolves):**

- Docs index: https://dev.nuvemfiscal.com.br/docs/
- Autenticação (OAuth2): https://dev.nuvemfiscal.com.br/docs/autenticacao
- NF-e (visão geral): https://dev.nuvemfiscal.com.br/docs/nfe/
- Distribuição NF-e: https://dev.nuvemfiscal.com.br/docs/distribuicao-nfe
- API reference: https://dev.nuvemfiscal.com.br/docs/api
- Suporte: https://suporte.nuvemfiscal.com.br
