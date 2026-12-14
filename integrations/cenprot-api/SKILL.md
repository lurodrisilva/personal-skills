---
name: cenprot-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that performs a
  **consulta de protestos** nacional (**CenProt / Central Nacional de Protesto, IEPTB**) — the base of
  +3.760 cartórios de protesto do Brasil — from an outbound adapter service. The B2B/API path is via
  **Direct Data** (`https://apiv3.directd.com.br`), the **only platform homologated by CENPROT/IEPTB**,
  at `GET /api/ProtestosOnline` — auth is a **token** (CPF/CNPJ + Token on the REST request; modos
  síncrono e assíncrono). A consulta por **CPF/CNPJ** returns a protest flag, a count, total values,
  and a per-state/per-cartório breakdown — a **strong credit-risk signal**. This skill is the
  protest-registry half of a **`CreditBureau` port**, paired with `serasa-api`: "query the bureau
  first; if clean but score low, query the protest registry" (the fallback decision lives in the use
  case, NOT the adapter). The protest signal feeds the credit analysis of a seller/assignor and
  potentially the risk of a debtor/payer. Triggers on phrases — "protesto", "consulta de protesto",
  "protesto nacional", "cenprot", "ieptb", "central nacional de protesto", "direct data", "directd",
  "consulta protestos online", "cartório de protesto", "título protestado", "CreditBureau", "análise
  de crédito". Triggers on config keys `DIRECTD_TOKEN` / `DIRECTD_BASE_URL`. Emphasizes **never logging
  CPF/CNPJ or any PII; the Token is a credential and never reaches the repo/log/trace/values file;
  pricing is pay-per-use and NOT published (cadastro/contrato with Direct Data); free consultation
  only exists for a citizen querying their own document; prefer the homologated Direct Data path over
  non-homologated resellers for auditability/legitimacy**. Risk policy (score thresholds, what a
  protest disqualifies) lives in your policy documents, never duplicated here.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: cenprot-ieptb (via directd)
  protocol: rest
  pattern: outbound-adapter
  region: brazil
---

# CenProt / IEPTB (via Direct Data) — National Protest Lookup Playbook

You are building or maintaining the outbound adapter that owns every call to the **CenProt / Central
Nacional de Protesto (IEPTB)** national protest base. A *consulta de protestos* asks, for a given
**CPF/CNPJ**, whether that person/company has títulos protestados across the +3.760 cartórios de
protesto do Brasil — and if so, how many, for how much, in which states/cartórios. It is a **strong
credit-risk signal**. The B2B/API path goes through **Direct Data**, the only platform **homologated by
CENPROT/IEPTB**. The rest of the platform never calls Direct Data directly — one adapter is the single
hop, the single holder of the token, and the single place that maps the protest payload into the
domain.

This file is the spine. The exhaustive endpoint/field catalog lives in `references/api-reference.md`;
the `CreditBureau` port placement and the Go adapter blueprint live in
`references/credit-integration.md`.

> **Scope note:** business/risk rules (what score is "low", whether a protest disqualifies a seller,
> the bureau-fallback *thresholds*, retention) belong to your own policy documents, **not here**. This
> skill is the *technical* integration contract.

---

## NON-NEGOTIABLES (flag any violation before anything else)

1. **CPF/CNPJ and every protest detail are PII — they never reach a log/trace/error/values file.**
   LGPD. Log an internal request id and the *outcome shape* (has-protest / count / which states) at
   most — never the document itself, never the names of the protested party, never the cartório debtor
   data. A protest record is sensitive financial-reputational data.
2. **The Direct Data `Token` is a credential — env/secret store only, never the repo.** It comes from
   the environment (`DIRECTD_TOKEN`, via a secret store). It never appears in code, a log line, a
   trace, a commit, or a chart values file. Treat a leaked Token as a full incident.
3. **Direct Data is the only homologated path — prefer it for auditability/legitimacy.**
   Non-homologated resellers (e.g. Infosimples, Netrin) exist and expose protest data, but only
   **Direct Data is homologated by CENPROT/IEPTB**. For a regulated credit decision, the homologated
   source is what survives audit. Do not silently swap in a non-homologated reseller.
4. **The fallback decision is a use-case concern, not the adapter's.** The rule — "query the credit
   bureau first; if clean but score low, query the protest registry" — is **business logic**. The
   CenProt adapter only answers "does this document have protests?"; *whether/when* to call it lives
   in the `CreditBureau` use case. Never bake the bureau-first ordering into the adapter.
5. **Pricing is pay-per-use and NOT published — there is a contract/cadastro with Direct Data.** Do not
   assume a free quota for B2B. The **only** free consultation is a **citizen querying their own
   CPF/CNPJ** on the public portals. Every API call is billable; do not poll, do not retry blindly,
   carry an idempotency/cache discipline.
6. **Sync vs async are different call shapes — pick deliberately.** Direct Data exposes both
   **síncrono** (the response carries the protest result) and **assíncrono** (you submit and later
   collect the result). The adapter must make the mode explicit; a use case that needs an answer
   inline must use the sync mode and must not block on a never-arriving async result.
7. **A protest result is a *signal*, not a verdict.** The adapter returns structured protest data; the
   *decision* (approve/reject/escalate) belongs to the use case + the risk policy. Never let the
   adapter encode an approval threshold.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the CenProt/Direct Data outbound adapter | **Yes** |
| Implementing the **protest-registry half of the `CreditBureau` port** | **Yes** |
| Wiring the consulta de protestos into a seller's credit analysis | **Yes** |
| Adding protest as a debtor/payer risk signal | **Yes** — technical side; the *policy* is yours |
| Choosing sync vs async Direct Data call shape | **Yes** |
| Replacing a mock protest stub with the real Direct Data integration | **Yes** |
| Debugging Token auth, missing/empty protest payloads, sync/async confusion | **Yes** |
| Deciding the bureau-fallback *thresholds* / what a protest disqualifies | **No** — business decision |
| Implementing the **Serasa** half of `CreditBureau` | **No** — use `serasa-api` |
| Generic Go Hexagonal/Clean structure unrelated to CenProt | **No** — use a Go hexagonal skill |
| NF-e fiscal validation | **No** — use `nuvem-fiscal-api` if available |
| Payments / boletos / sub-accounts | **No** — use `asaas-api` |
| A non-homologated protest reseller as the *primary* regulated source | **No** — prefer Direct Data (non-negotiable #3) |

---

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Platform                       Outbound adapter service (Go hex/clean)        CenProt / IEPTB
  ┌───────────────┐  intent      ┌──────────────────────────────────────┐   ┌─────────────────────┐
  │ onboarding    │────────────▶ │ inbound/http        application      │   │ +3.760 cartórios    │
  │ (seller)      │              │  Handler ─────────▶ AnalyzeCredit    │   │ de protesto (BR)    │
  └───────────────┘              │   (use case)          │ port:        │   └──────────▲──────────┘
                                 │                       ▼ CreditBureau │              │ homologado
                                 │                         ├─ Serasa ───┼──▶ serasa-api │
                                 │   "Bureau first; if     │            │              │
                                 │    clean but low        └─ CenProt ──┼──▶ Direct Data (apiv3)
                                 │    score → CenProt"     (decision in │ REST  GET /api/ProtestosOnline
                                 │                          the use case)│       CPF/CNPJ + Token
                                 │  outbound/external/cenprot.Client    │       (sync | async)
                                 └──────────────────────────────────────┘
```

**Invariants:**

- **The Token lives only in the adapter service.** The platform expresses *intent* ("analyse this
  company's credit"); the adapter service owns the Direct Data contract and the Token.
- **The adapter answers one question.** "Does this CPF/CNPJ have protests, and what are they?" The
  bureau-first ordering and the score thresholds are the **use case's** job, not the adapter's.
- **Outbound is a port.** The application defines a `CreditBureau` interface; the CenProt client
  implements (part of) it in `internal/adapter/outbound/external/cenprot`. Domain/application never
  import Direct Data HTTP types.
- **Mock first, real later.** A mock stub may sit behind the port during development. This skill is the
  contract the real adapter must honour when the mock is replaced.

---

## API FUNDAMENTALS

### Data source vs access path

- **Data source — CenProt / Central Nacional de Protesto (IEPTB):** the national base aggregating
  +3.760 cartórios de protesto do Brasil. A *consulta* by **CPF/CNPJ** returns whether the document has
  protests, the count, total values, and a per-estado/per-cartório breakdown.
- **Access path — Direct Data:** the **only platform homologated by CENPROT/IEPTB** for the B2B/API
  consultation. This is what the adapter talks to.
- **Citizen portals (free, self-query only):** a person/company may query **their own** document for
  free at https://www.pesquisaprotesto.com.br/ and https://protestosp.com.br/ — not a B2B path.
- **Non-homologated resellers:** Infosimples, Netrin and others also expose protest data, but are
  **not homologated**. Prefer Direct Data for auditability/legitimacy (non-negotiable #3).

### Host, auth, endpoint

```
Base:     https://apiv3.directd.com.br
Endpoint: GET /api/ProtestosOnline            # consulta de protestos (CenProt/IEPTB)
Auth:     Token (credential) + CPF/CNPJ on the REST request
Modes:    síncrono (result inline) | assíncrono (submit, then collect)
```

```bash
# Consulta de protestos by CPF/CNPJ (shape — confirm exact param names against the live docs)
curl "https://apiv3.directd.com.br/api/ProtestosOnline?CPFCNPJ=<cnpj-digits-only>&TOKEN=$DIRECTD_TOKEN"
```

> Exact query-parameter names, the sync/async toggle, and the response field names are
> provider-defined — **confirm** against the Direct Data docs: https://www.directd.com.br/protestos-ieptb

### Pricing

- **Citizen self-query:** free, on the public portals only.
- **API / B2B:** **pay-per-use, value NOT published** — you must do a **cadastro/contrato with Direct
  Data** to get the Token and the per-consulta price. Treat every call as billable.

---

## THE CONSULTA FLOW (canonical, inside the `CreditBureau` use case)

1. **Bureau first** (`serasa-api`): the use case asks the credit bureau for the score/situation. *(A
   sibling skill/adapter — not this one.)*
2. **Decide** — if the document is **clean at the bureau but the score is low**, the use case escalates
   to CenProt. (The threshold for "low" is policy.)
3. **Consulta de protestos** (this adapter) — `GET /api/ProtestosOnline` with the CPF/CNPJ + Token, sync
   or async, returns the protest flag/count/values/breakdown.
4. **Signal, not verdict** — the use case combines bureau + CenProt into a credit signal; the
   approve/reject/escalate decision applies the risk policy.

See `references/credit-integration.md` for the port placement and the Go adapter.

---

## TYPICAL USES

- **Seller (assignor) onboarding.** The `CreditBureau` port backs the credit analysis step. The
  protest signal is the CenProt half; it pairs with `serasa-api` under the same port.
- **Debtor/payer risk.** A protest signal on the payer of a receivable can feed risk scoring. The
  technical contract is the same consulta; the *policy* (does a payer protest block origination?) is
  yours.

---

## ERRORS & EDGE CASES

| Situation | Handling |
|-----------|----------|
| Wrong/missing Token | auth failure — fix the credential, do not retry-loop (billable) |
| Document has no protests | a **clean** result is a valid result, not an error — map it explicitly |
| Async result not ready | poll/collect per the async contract; bound the wait, never block forever |
| Empty/partial payload | treat as "unknown", surface to the use case — do not assume "clean" |
| Rate / quota | pay-per-use; back off, respect cache policy, never blind-retry |

> Direct Data's exact error envelope/status codes are provider-defined — **confirm** against the live
> docs and keep a `default` branch. Never log the document or the protest details on error.

---

## INTEGRATING INTO A GO SERVICE

Full hex/clean blueprint (the `CreditBureau` port, the CenProt client with Token auth + sync/async,
DTO↔domain mapping, typed errors, tests) is in `references/credit-integration.md`. Essentials:

- **Port (application/domain owns it):** `CreditBureau` — the CenProt adapter implements (part of) it.
  The fallback decision lives in the **use case**, not the adapter. Domain speaks credit/protest
  concepts, not Direct Data JSON.
- **Adapter (`internal/adapter/outbound/external/cenprot`):** the only place that knows the
  `apiv3.directd.com.br` base, the `GET /api/ProtestosOnline` path, the Token, and the sync/async
  modes. Compile-time check `var _ port.CreditBureau = (*Client)(nil)` (or the CenProt sub-port). Map
  DTOs ↔ domain here.
- **Token:** from env (`DIRECTD_TOKEN`), via the secret store — never the repo, never a log.
- **PII discipline:** never log the CPF/CNPJ or any protest detail; log an internal id + outcome shape.
- **Config:** `DIRECTD_BASE_URL`, `DIRECTD_TOKEN`, plus a sync/async mode toggle — all from env.

---

## COMPLIANCE & PII (LGPD)

- **LGPD:** CPF/CNPJ and protest records are personal/financial-reputational data. Keep them out of
  logs/traces; store the minimum required, with a documented retention period.
- **Auditability:** prefer the **homologated** Direct Data source so a credit decision survives audit;
  record, per consulta, the internal request id, the source (Direct Data), the mode (sync/async), and
  the outcome shape — **without** the document or the protest details.
- **Cost:** every B2B consulta is billable (pricing not published — contract with Direct Data); cache
  per your policy, never poll blindly.
- **Decision boundary:** the adapter returns a *signal*; the risk verdict is the use case + policy.

---

## ANTI-PATTERNS

| Anti-pattern | Why it is wrong | Do instead |
|--------------|-----------------|------------|
| Bureau-first ordering or thresholds inside the CenProt adapter | adapter must answer one question; policy leaks into transport | keep orchestration in the use case |
| Logging the CPF/CNPJ, Token, request URL or protest detail | LGPD breach / credential leak (the Token is in the query string) | log request id + outcome shape; never the URL |
| Treating an empty/partial payload as "clean" | fabricates a clean verdict | map it to "unknown" |
| Blind retry or polling | every call is billable | bounded retry on transient errors, cache per policy |
| Blocking forever on an async result | hangs the use case | bound the wait |
| Silently swapping in a non-homologated reseller | fails audit | use Direct Data; change source only by explicit decision |
| Encoding an approval threshold in the adapter | a signal is not a verdict | return structured data; decide in the use case |
| Assuming a free B2B quota | only citizen self-query is free | budget for pay-per-use |

---

## PRE-DONE CHECKLIST

- [ ] `DIRECTD_TOKEN` only from the environment / secret store; none in repo, logs, traces or values
- [ ] The request URL (contains the Token and document) is never logged
- [ ] Clean result, empty/partial payload ("unknown") and error are three distinct outcomes
- [ ] Sync and async modes explicit; async wait bounded
- [ ] No bureau dependency inside the adapter; fallback tested at the use-case level
- [ ] Money mapped to a typed value object, not float
- [ ] No PII in any log line (scan test)
- [ ] All `(confirm)` parameter and field names verified against the live Direct Data docs

---

## REFERENCES

- `references/api-reference.md` — the Direct Data `GET /api/ProtestosOnline` endpoint, the request
  params (CPF/CNPJ + Token), sync vs async, the protest response shape (flag/count/values/breakdown),
  the source vs access-path map, the portal/reseller list, and pricing.
- `references/credit-integration.md` — the `CreditBureau` port placement (protest-registry half;
  fallback in the use case, not the adapter) and the Go Hexagonal/Clean adapter blueprint (Token
  client, sync/async, DTO↔domain, typed errors, tests).

**Official documentation (verify against these — the API evolves):**

- Direct Data — Protestos IEPTB: https://www.directd.com.br/protestos-ieptb
- Citizen portals (free self-query): https://www.pesquisaprotesto.com.br/ · https://protestosp.com.br/

**Related skills:** `serasa-api` (the credit-bureau half of the `CreditBureau` port — paired with this
one), `asaas-api` (payments sibling).
