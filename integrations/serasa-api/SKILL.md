---
name: serasa-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to **Serasa
  Experian** — the Brazilian **PJ credit bureau** used for the **credit analysis of a seller/assignor
  (company)** in onboarding, behind a single outbound adapter. Covers the bureau products: **Consulta
  CNPJ** (cadastral RFB + QSA), **Serasa Score Positivo PJ** (0–1000), **negativações**
  (dívidas/pendências financeiras, cheques sem fundo, protestos, falências/recuperação judicial, ações
  judiciais), recomendação de limite (**"Serasa Recomenda"**), **Score e Atributos via API** (score
  isolado + atributos como capacidade de pagamento, pontualidade, comprometimento), and antifraude via
  **Connect**. Covers the **two API generations** — the legacy bureau line (Concentre, Credit Bureau,
  Crednet, Relatório Básico/Avançado PJ, Credit Rating, Combo Concessão), much of it **SOAP/XML** over
  protocol codes like B49C, IP20, CB27/CB28, PRP6, InfoMais — and the newer **developer portal**
  (https://developer.serasaexperian.com.br/apis) exposing **REST/JSON**; prefer REST for new work.
  Authentication is **HTTPS POST over TLS 1.2+ with usuário/senha credentials** (`SERASA_USER` /
  `SERASA_PASSWORD`, base URL `SERASA_BASE_URL`), and **homologação is mandatory** before production.
  Triggers on phrases — "serasa", "serasa experian", "consulta cnpj", "score pj", "score positivo",
  "serasa recomenda", "negativação", "protesto", "pefin/refin", "credit bureau", "concentre",
  "crednet", "credit rating", "score e atributos", "serasa connect", "análise de crédito",
  "consulta o serasa primeiro", "bureau fallback". Triggers on config keys `SERASA_USER` /
  `SERASA_PASSWORD` / `SERASA_BASE_URL`. **Serasa API pricing is contract-only ("fale com o
  representante comercial") — NOT public**; treat any public web price as non-binding for the API.
  **Secrets and PII (CPF/CNPJ, score, bureau payloads) never reach the repo, a log, or a trace.**
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: serasa-experian
  protocol: rest + soap/xml
  pattern: outbound-adapter
  region: brazil
---

# Serasa Experian — PJ Credit Bureau Playbook

You are building or maintaining the outbound adapter that owns every call to **Serasa Experian**.
Serasa is the **PJ credit bureau**; it is used to run the **credit analysis of a company (the seller /
assignor)** during onboarding — cadastral data (Consulta CNPJ), a **Score Positivo PJ** (0–1000), the
negativação picture (dívidas, cheques, protestos, falências, ações judiciais), and a recommended limit
("Serasa Recomenda"). The rest of the platform never calls Serasa directly — one adapter is the single
hop, the single holder of the credentials, and the single place that maps a bureau response into a
domain credit signal.

This file is the spine. The product/endpoint catalog (REST dev portal + legacy SOAP protocols) lives in
`references/api-reference.md`; the `CreditBureau` port and the Go adapter blueprint (paired with a
second bureau adapter) live in `references/credit-integration.md`.

> **Scope note:** business rules (the credit policy — score cutoffs, which negativações are
> disqualifying, haircut, whether the bureau gates anything, the fallback thresholds to a second
> bureau) belong to your own policy documents, **not here**. This skill is the *technical* integration
> contract.

> **Honesty note:** the Serasa API surface is largely **contract / login-gated** — exact REST paths,
> request/response field schemas, and SOAP envelope shapes are **not public**. This skill states what
> is confirmable (products, score range, protocol family, auth model, pricing posture) and marks
> everything else **(confirm)** with a doc link. Do **not** treat a `(confirm)` field as a settled
> contract — verify against the developer portal / your commercial integration kit before pinning it.

---

## NON-NEGOTIABLES (flag any violation before anything else)

1. **Credentials (`SERASA_USER` / `SERASA_PASSWORD`) never reach the repo, a log line, a trace, or a
   values file.** They come from the environment / a secret store. Serasa authenticates with
   **usuário/senha over HTTPS POST** — leaking them leaks the bureau account.
2. **TLS 1.2+ only.** Serasa requires HTTPS with TLS 1.2 or above. Pin the minimum version on the HTTP
   client; never disable verification, never fall back to a weaker protocol.
3. **CPF/CNPJ, razão social, QSA names, score, and the bureau payload never reach a log/trace/error.**
   LGPD: a credit-bureau response is sensitive personal/financial data. Log a correlation id and the
   *verdict* (e.g. `bureau=serasa decision=clean score_band=low`) — never the score number, the CNPJ,
   or the negativação detail behind it.
4. **Homologação before production — always.** Serasa requires a homologation pass before granting
   production access to a product. Drive the base URL from config (`SERASA_BASE_URL`) and never let a
   homologação response advance a real credit decision.
5. **The bureau result informs; policy decides.** The Serasa result feeds the credit analysis; it does
   not by itself block onboarding. Do not wire a hard bureau gate into the adapter — the decision
   belongs to the use case and the business policy.
6. **The fallback to a second bureau is use-case logic, not adapter logic.** "Query Serasa first; if
   clean but low score, query the second bureau" is orchestration. It lives in an `AnalyzeCredit` use
   case behind the `CreditBureau` port — **never** inside the Serasa adapter. The adapter only knows
   how to ask Serasa and map the answer.
7. **Two API generations — prefer REST for new work.** Many legacy products are **SOAP/XML** (protocol
   codes B49C, IP20, CB27/CB28, PRP6, InfoMais …); the developer portal exposes **REST/JSON**. Pick the
   REST dev-portal API for anything new; only touch SOAP when a required product exists *only* there.
8. **API pricing is contract-only — never assume a public price.** Serasa's API is "fale com o
   representante comercial." Public web prices (the consulta CNPJ *web* product, not the API) do **not**
   reflect API contract pricing. Don't hardcode cost assumptions.
9. **Fail closed on uncertainty, never fabricate a verdict.** A bureau timeout, an auth failure, or an
   unparseable response is `PENDING`/error — not "clean." A credit decision derived from a missing
   bureau answer is a money risk.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the Serasa outbound adapter | **Yes** |
| Consulta CNPJ (cadastral RFB + QSA) for a company | **Yes** |
| Reading the Score Positivo PJ (0–1000) / Score e Atributos via API | **Yes** |
| Interpreting negativações (dívidas, cheques, protestos, falências, ações) | **Yes** |
| Implementing the Serasa side of a `CreditBureau` port | **Yes** |
| Choosing REST dev-portal vs a legacy SOAP product (B49C/IP20/CB27…) | **Yes** |
| Debugging a TLS / usuário-senha auth failure against Serasa | **Yes** |
| Deciding the fallback threshold to a second bureau | **No** — use case + business policy, not this adapter |
| Setting score cutoffs / which negativação disqualifies / haircut | **No** — business decision |
| The protest-registry (CenProt) half of the analysis | **No** — use the sibling `cenprot-api` skill |
| Generic Go Hexagonal/Clean structure unrelated to Serasa | **No** — use a Go hexagonal skill |
| NF-e fiscal validation | **No** — use `nuvem-fiscal-api` if available |
| Payments / boletos / sub-accounts | **No** — use `asaas-api` |
| A different bureau (Boa Vista/Equifax, SPC, Quod) | **No** — wrong provider; the port pattern transfers, the wire contract does not |

---

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Platform                       Outbound adapter service (Go hex/clean)        Serasa Experian
  ┌───────────────┐  intent      ┌──────────────────────────────────────┐   ┌─────────────────────┐
  │ onboarding    │────────────▶ │ application                          │   │ REST dev portal     │
  │ (seller)      │              │  AnalyzeCredit (use case)            │   │                     │
  └───────────────┘              │     │ orchestrates fallback          │   │  Consulta CNPJ       │
                                 │     ▼ port: CreditBureau ────────────┼─▶ │  Score e Atributos   │
                                 │        ├─ serasa adapter ────────────┼───┤  (Score Positivo PJ) │
                                 │        └─ second-bureau adapter      │   │  negativações        │
                                 │  outbound/external/serasa.Client     │   └──────────┬──────────┘
                                 │   - HTTPS POST, TLS 1.2+             │              │
                                 │   - usuário/senha (SERASA_USER/PW)   │   legacy SOAP: B49C, IP20,
                                 │   - REST/JSON (new) | SOAP/XML       │   CB27/28, PRP6, InfoMais
                                 │   - DTO <-> domain credit signal     │
                                 └──────────────────────────────────────┘
```

**Invariants:**

- **Credentials live only in the adapter service.** The platform expresses *intent* ("analyse this
  company"); the adapter owns the Serasa contract and the usuário/senha.
- **One port, two adapters.** The application defines a single `CreditBureau` port; the Serasa adapter
  and a second-bureau adapter each implement it. The use case picks which to call and when.
- **Fallback is orchestration.** `AnalyzeCredit` runs Serasa first and decides whether to call the
  second bureau — the adapters stay dumb.
- **Domain never imports Serasa types.** REST/SOAP DTOs are mapped to a domain credit signal in the
  adapter; the use case and domain speak credit, not Serasa JSON/XML.

---

## API FUNDAMENTALS

### Hosts, auth, transport

```
Developer portal (REST/JSON, new work):  https://developer.serasaexperian.com.br/apis
Portal de integração (legacy/general):   https://www.serasaexperian.com.br/portal-integracao/

SERASA_BASE_URL = <env-specific>          # homologação vs produção — drive from config
Auth:  usuário/senha over HTTPS POST      # NOT a public bearer token; TLS 1.2+ required
Transport: REST/JSON (dev portal)  |  SOAP/XML (legacy protocols)   # prefer REST for new work
```

> The exact REST endpoint paths, the OAuth/token-exchange shape (if any) layered over usuário/senha,
> and the SOAP WSDLs are **contract/login-gated** — **(confirm)** against the developer portal and your
> commercial integration kit. See `references/api-reference.md` for the product → protocol mapping.

### The two generations

```
LEGACY bureau line (SOAP/XML, protocol codes)        NEW developer portal (REST/JSON)
  • Concentre                                           • Consulta CNPJ
  • Credit Bureau / Crednet                             • Score e Atributos via API
  • Relatório Básico / Avançado PJ                      • (modern productized endpoints)
  • Credit Rating · Combo Concessão                     prefer this for new integrations
  • protocols: B49C, IP20, CB27/CB28, PRP6, InfoMais
```

---

## THE PRODUCTS (summary — full detail in `references/api-reference.md`)

- **Consulta CNPJ** — cadastral data from the Receita Federal base + **QSA** (quadro de sócios e
  administradores). The cadastral backbone of the company check.
- **Serasa Score Positivo PJ** — a **0–1000** score expressing default probability. Higher = lower
  risk. Used as the primary numeric signal.
- **Negativações** — dívidas/pendências financeiras (Pefin/Refin), cheques sem fundo, **protestos**,
  **falências / recuperação judicial**, **ações judiciais**. The "is it clean?" picture.
- **"Serasa Recomenda"** — a recommended credit limit derived by Serasa.
- **Score e Atributos via API** — score in isolation **plus attributes**: capacidade de pagamento,
  pontualidade, comprometimento. Lets you consume just the signals you need.
- **Connect (antifraude)** — fraud-prevention layer. *(confirm scope/endpoints.)*
- **Legacy products** — Concentre, Credit Bureau, Crednet, Relatório Básico/Avançado PJ, Credit
  Rating, Combo Concessão (mostly SOAP). Use only when a needed product is legacy-only.

---

## TYPICAL FLOW — SELLER CREDIT ANALYSIS

The canonical orchestration: *query Serasa first; if the result is clean but the score is low, query a
second bureau (protest registry).* The Serasa half is this skill; the protest-registry half is the
sibling `cenprot-api` skill. The decision and thresholds are use-case + business policy — see
non-negotiable #6. The bureau **informs** the analysis; it does not by itself block onboarding.

---

## MOCK CONTRACT (for local/test environments)

Until a real contract and homologação exist, wire the `CreditBureau` port to a mock HTTP server (e.g.
WireMock). The mock shape is **not** the confirmed real Serasa wire — see the `(confirm)` markers in
`references/api-reference.md`. Keep one neutral fixture set so every test exercises the same paths:

| Fixture | Result | Exercises |
|---------|--------|-----------|
| `ok` | score high, clean, recommended limit present | approve, no fallback |
| `high-risk` | score low, negativado (Pefin + protesto), not clean | high risk |
| `clean-but-low` | score low, **clean** | **clean-but-low → second-bureau fallback** |
| `not-found` | 404 | not found |
| `unauthorized` | 401 | auth failure |
| `slow` | 200 after a 60 s delay | timeout / backoff |
| `partial` | 200 without the score block | partial payload → fail closed |

Mask CPFs in any QSA fixture (e.g. `***456789**`); use fake CNPJs only.

---

## PRICING POSTURE (keep the tiers separate)

1. **API (this skill's surface) — contract-only.** "Fale com o representante comercial." Not public.
   Treat API cost as defined by the commercial contract; never hardcode it.
2. **Public web storefront (consulta CNPJ *web*, NOT the API)** — self-service prices exist publicly,
   but they are the *web product* and do **not** reflect API contract pricing.
3. **Your own running cost** — whatever your operation currently pays per query is operational
   context, not a quote.

Do not merge these. When asked "what does Serasa cost?", the API answer is *under contract*.

---

## ERRORS & RESILIENCE

- **Auth/TLS failure** → typed error, never a "clean" verdict. Surface `PENDING`/error to the use case.
- **Timeouts** → per-request timeout + jittered backoff on transient/5xx; the use case decides whether
  to fall back to the second bureau or mark `PENDING`.
- **Unparseable / unexpected response** → fail closed; log a correlation id (no PII), not the payload.
- Exact Serasa error codes/HTTP statuses are **(confirm)** against the live docs — map them to typed
  domain errors in `errors.go`.

---

## INTEGRATING INTO A GO SERVICE

Full hex/clean blueprint (the `CreditBureau` port, the Serasa adapter, the `AnalyzeCredit` use case
owning the fallback, config, tests) is in `references/credit-integration.md`. Essentials:

- **Port (application owns it):** a single `CreditBureau` interface (e.g.
  `AnalyzeCNPJ(ctx, cnpj) (domain.CreditReport, error)`); the Serasa and second-bureau adapters both
  implement it. Domain speaks credit (`Score`, `ScoreBand`, `Negativacoes`, `RecommendedLimit`,
  `Clean bool`), not Serasa JSON/XML.
- **Adapter (`internal/adapter/outbound/external/serasa`):** the only place that knows the
  usuário/senha auth, the TLS 1.2+ pin, the REST paths (or SOAP envelopes), and the DTO↔domain mapping.
  Compile-time check `var _ port.CreditBureau = (*Client)(nil)`.
- **Use case (`AnalyzeCredit`):** runs Serasa first; on **clean-but-low-score**, calls the second
  bureau — the fallback decision lives **here**, never in the adapter.
- **Resilience:** per-request timeout, jittered backoff on transient errors, fail-closed on auth/parse
  failure.
- **Config:** `SERASA_BASE_URL`, `SERASA_USER`, `SERASA_PASSWORD` — all from env, secrets from a
  secret store.
- **Never log PII:** no CPF/CNPJ, no score, no bureau payload — correlation id + verdict only.

---

## COMPLIANCE & PII (LGPD)

- **LGPD:** a bureau response is sensitive personal/financial data. Keep CPF/CNPJ, names (incl. QSA),
  score, and negativação detail out of logs/traces; store the minimum the decision requires, with a
  documented retention period.
- **Credit/risk policy:** score cutoffs, disqualifying negativações and the fallback threshold live in
  your policy documents, **referenced not duplicated** in code.
- **Decision validity:** only **produção** drives a real credit decision; homologação is for wiring.
- **Auditability:** record, per analysis, the correlation id, which products were called, the
  environment, and the verdict band — without the personal/financial data behind it.

---

## ANTI-PATTERNS

| Anti-pattern | Why it is wrong | Do instead |
|--------------|-----------------|------------|
| Fallback to the second bureau inside the Serasa adapter | adapters must not know each other; policy leaks into transport | put orchestration in the use case |
| Treating timeout/auth/parse failure as "clean" | fabricates a verdict on a money decision | return `PENDING`/error, fail closed |
| Logging score, CNPJ or payload "for debugging" | LGPD breach | log correlation id + verdict band |
| Hardcoding score cutoffs in the adapter | policy is not transport | inject policy into the use case |
| Disabling TLS verification or allowing < 1.2 | credentials and PII in transit | pin `MinVersion: tls.VersionTLS12` |
| Using a homologação response for a real decision | not real data | gate on environment, record it |
| Starting a new integration on SOAP | legacy surface | use the REST dev-portal API unless a product is SOAP-only |
| Hardcoding a price from the public web storefront | not the API contract price | cost lives in the commercial contract |
| Treating `(confirm)` fields as a settled contract | wire details are login-gated | verify against the portal / integration kit |

---

## PRE-DONE CHECKLIST

- [ ] Credentials only from the environment / secret store; none in repo, logs or traces
- [ ] TLS 1.2+ pinned; verification never disabled
- [ ] Base URL from config; homologação cannot drive a production decision
- [ ] DTO ↔ domain mapping isolated in the adapter; domain has no Serasa types
- [ ] Auth/timeout/5xx/parse failures mapped to typed errors; fail closed
- [ ] Fallback to a second bureau lives in the use case, with a use-case test
- [ ] No PII, score or payload in any log line (scan test)
- [ ] All `(confirm)` wire details verified against the portal / integration kit
- [ ] Pricing assumptions not hardcoded

---

## REFERENCES

- `references/api-reference.md` — the product catalog (Consulta CNPJ, Score Positivo PJ, Score e
  Atributos via API, negativações, Serasa Recomenda, Connect, legacy SOAP products), the two-generation
  REST-vs-SOAP map, protocol codes, the auth/transport model, and the pricing posture — with the
  unconfirmable wire details honestly marked **(confirm)**.
- `references/credit-integration.md` — the `CreditBureau` port (one port, two adapters), the Go
  Hexagonal/Clean Serasa adapter blueprint, the `AnalyzeCredit` use case that owns the fallback,
  config/env table, and the test matrix.

**Official documentation (verify against these — the API is contract/login-gated and evolves):**

- Developer portal (REST APIs): https://developer.serasaexperian.com.br/apis
- Portal de integração: https://www.serasaexperian.com.br/portal-integracao/
- Consulta CNPJ: https://www.serasaexperian.com.br/solucoes/consulta-cnpj/
- Score e Atributos via API: https://www.serasaexperian.com.br/solucoes/score-e-atributos-api/

**Related skills:** `cenprot-api` (the sibling bureau adapter behind the same `CreditBureau` port),
`asaas-api` (payments sibling).
