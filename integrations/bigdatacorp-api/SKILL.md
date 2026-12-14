---
name: bigdatacorp-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to the
  **BigDataCorp** platform — the datasets-on-demand provider used as the cheap, self-service
  **alternative / enrichment** to Serpro for the **CNPJ + QSA** cadastral gate of company
  onboarding. Covers the BigDataCorp Plataforma REST API (https://docs.bigdatacorp.com.br/plataforma),
  **token-based auth with two headers** (`AccessToken` + `TokenId` — the BigDataCorp standard, NOT
  `Authorization: Bearer`), and the **datasets-on-demand** model where one call requests one or more
  *datasets* over a document and you are billed **nº de chamadas × nº de datasets por chamada**.
  Covers the company-onboarding datasets: **Empresas / Dados Básicos** (CNPJ cadastral — razão
  social, situação RFB, CNAE, endereço), **QSA dinâmico / QSA de Recência Configurável** (quadro
  societário + administração pulled from the Receita Federal in real time — endpoint
  `empresas_dynamic_qsa_data`), **Relacionamentos** (rede societária / UBO), compliance & risco
  datasets, and a **marketplace de scores de crédito** de terceiros (ex.: SCR Score Positivo, Credit
  Bureau Data). Cobertura ~100% das empresas BR; um CNPJ fora da base interna é buscado em fonte
  pública em tempo real sem custo extra. Pricing is **PUBLIC, pay-as-you-use** (500 consultas
  grátis/mês em datasets internos): Dados Básicos R$ 0,02, QSA de Recência Configurável R$ 0,09,
  Relacionamentos R$ 0,03, compliance/risco R$ 0,05–0,41, marketplace de crédito até ~R$ 13. Use it
  as the **self-service, low-cost alternative to Serpro Consulta CNPJ** for the cadastral/QSA gate of
  seller and fund onboarding and for **QSA/UBO enrichment** — but BigDataCorp is an **aggregator, NOT
  the official RFB source** like Serpro: say so. Triggers on phrases — "bigdatacorp", "big data
  corp", "bigdata corp", "datasets on demand", "QSA dinâmico", "qsa de recência", "dados básicos
  empresa", "relacionamentos societários", "rede societária", "consulta CNPJ alternativa",
  "enriquecimento QSA", "UBO", "beneficiário final", "marketplace de score", "AccessToken TokenId".
  Triggers on config keys `BIGDATACORP_ACCESS_TOKEN` / `BIGDATACORP_TOKEN_ID` /
  `BIGDATACORP_BASE_URL` and on Go files under `internal/adapter/outbound/external/bigdatacorp/`.
  Emphasizes **never logging CPF/CNPJ/QSA or any sócio PII; counting datasets per call because cost
  scales with them; treating BigDataCorp as an aggregator (enrichment / cheap gate), not the
  authoritative source; and keeping both auth tokens out of the repo**.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: bigdatacorp
  protocol: rest
  pattern: outbound-adapter
  region: brazil
---

# BigDataCorp API — Datasets-on-Demand Playbook

You are building or maintaining a backend service that owns every outbound call to **BigDataCorp**.
BigDataCorp is a **datasets-on-demand** platform — you POST a document (CNPJ/CPF) and the set of
*datasets* you want, and it returns cadastral, societário, compliance and credit data, aggregated from
internal bases and public sources. Use it as the **cheap, self-service alternative to Serpro** for the
**CNPJ + QSA** cadastral gate of company onboarding, and for **QSA / UBO enrichment**. The rest of the
platform never calls BigDataCorp directly — one service is the single hop and the single holder of the
two auth tokens.

This file is the spine. The exhaustive dataset/endpoint catalog and the pricing table live in
`references/api-reference.md`; the onboarding fit and the Go adapter blueprint live in
`references/go-integration.md`.

> **Scope note:** business rules (which datasets gate which onboarding step, what situação RFB
> approves a company, QSA/UBO policy, retention) belong to your compliance/risk owners, **not here**.
> This skill is the *technical* integration contract.

## NON-NEGOTIABLES (flag any violation before anything else)

1. **CPF/CNPJ, razão social, and every QSA/sócio field are PII — they never reach a log, trace,
   error, or values file.** LGPD. Log the *call id* and the *dataset names requested* — never the
   document queried or the people behind it. The QSA is a list of named individuals; treat it as the
   most sensitive payload in this service.
2. **Auth is two tokens, not one, and not `Authorization: Bearer`.** BigDataCorp authenticates with
   `AccessToken: <token>` **and** `TokenId: <id>` headers (the BigDataCorp standard). Both come from
   the environment / secret store (`BIGDATACORP_ACCESS_TOKEN`, `BIGDATACORP_TOKEN_ID`) — never the
   repo, a log, or a manifest. Missing/wrong either one → auth failure.
3. **Cost scales with datasets per call: `nº de chamadas × nº de datasets por chamada`.** Each call
   bills for *every dataset you ask for*. Request only the datasets a given step actually needs; do
   not fan out "all datasets" by default. The dataset count is a first-class concern of the adapter
   and is asserted in tests.
4. **BigDataCorp is an aggregator, NOT the official source.** Serpro Consulta CNPJ reads the Receita
   Federal directly and is *authoritative*. BigDataCorp aggregates internal bases and pulls public
   sources (incl. RFB) in real time — excellent coverage and price, but it is **enrichment / a cheap
   self-service gate**, not the system of record. Where a step requires an authoritative RFB answer,
   that is a business decision — flag it, don't silently treat BigDataCorp as official.
5. **Only request the datasets the step needs.** Dados Básicos for the cadastral check; QSA dinâmico
   for the quadro societário; Relacionamentos / marketplace de crédito only when the flow calls for
   UBO depth or a score. Over-requesting is both a cost bug and a PII-minimization violation.
6. **Treat the response defensively — coverage is ~100% but not guaranteed.** A CNPJ outside the
   internal base is fetched from a public source in real time; a dataset may come back empty or
   partial. Map "no data" explicitly; never assume every field is present.
7. **Field/QSA details that are not pinned here are `(confirm)` against the live docs.** The exact
   request body shape, dataset slugs, and QSA field names evolve; verify against
   https://docs.bigdatacorp.com.br/plataforma before pinning an integration.

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the BigDataCorp outbound adapter in a backend service | **Yes** |
| Cadastral CNPJ check (Dados Básicos) as the cheap gate for company onboarding | **Yes** |
| Pulling the QSA dinâmico (quadro societário / administração) in real time | **Yes** |
| QSA / UBO enrichment via Relacionamentos (rede societária) | **Yes** |
| Choosing which datasets to request for a given onboarding step (cost-aware) | **Yes** |
| Wiring the two-token (`AccessToken` + `TokenId`) auth correctly | **Yes** |
| Debugging an auth failure, an empty dataset, or an unexpected cost | **Yes** |
| Deciding *which* dataset gates approval / situação-RFB policy / score thresholds | **No** — business decision |
| Needing the **authoritative** RFB answer (system of record) | **No (alone)** — that is Serpro; BigDataCorp is the aggregator alternative |
| Generic Go Hexagonal/Clean structure unrelated to BigDataCorp | **No** — use a Go Hexagonal/Clean skill |
| NF-e fiscal validation (notas fiscais) | **No** — a different provider |
| BaaS / payments | **No** — a different provider |
| E-signature document flow | **No** — a different provider |

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Internal platform              Backend service (Go hex/clean)                BigDataCorp
  ┌───────────────┐  validate     ┌──────────────────────────────────────┐   ┌────────────────────┐
  │ onboarding    │────────────▶  │ inbound/http        application       │   │ plataforma API     │
  │ domain        │               │  Handler ─────────▶ UseCases          │   │                     │
  └───────────────┘               │                       │ ports:        │   │  POST <datasets>    │
                                  │                       ▼ RegistryValidator/ │   - Dados Básicos  │
                                  │                         Enricher  ─────▶ │REST│  - QSA dinâmico    │
                                  │  outbound/external/bigdatacorp.Client   │───▶│  - Relacionamentos │
                                  │   - LookupCompany  (Dados Básicos)      │   │  - compliance/risco │
                                  │   - LookupQSA      (QSA dinâmico)        │   │  - marketplace score│
                                  │   - LookupRelations(Relacionamentos)    │   └────────────────────┘
                                  │   AccessToken: <token>  TokenId: <id>   │   billed: calls × datasets
                                  │   counts datasets per call (cost)       │
                                  └──────────────────────────────────────┘
```

**Invariants:**

- **Tokens live only in the owning service.** Other services express *intent* ("validate this CNPJ",
  "enrich this QSA"); the owning service holds the BigDataCorp contract and both tokens.
- **It fits an existing port, not a new one.** The cadastral check plugs into the same
  `RegistryValidator` outbound port a Serpro adapter would implement; QSA/UBO enrichment plugs into an
  enrichment port. Domain/application never import BigDataCorp HTTP types.
- **Dataset selection is explicit per call.** The adapter takes the dataset set as input and never
  defaults to "all" — because cost = calls × datasets.
- **Aggregator boundary is explicit.** Where a step needs the authoritative RFB answer, the use case
  decides Serpro vs BigDataCorp; the adapter never pretends to be the official source.

## API FUNDAMENTALS

### Host, auth, headers

```
Base:  https://plataforma.bigdatacorp.com.br        # confirm exact base/version against the docs

AccessToken: <BIGDATACORP_ACCESS_TOKEN>   # auth header #1 — NOT "Authorization: Bearer"
TokenId:     <BIGDATACORP_TOKEN_ID>       # auth header #2 — both required
Content-Type: application/json            # on writes
```

```bash
# Lookup Dados Básicos + QSA dinâmico for a CNPJ (two datasets → billed for two)
curl -X POST https://plataforma.bigdatacorp.com.br/empresas \
  -H "AccessToken: $BIGDATACORP_ACCESS_TOKEN" \
  -H "TokenId: $BIGDATACORP_TOKEN_ID" \
  -H "Content-Type: application/json" \
  -d '{ "Datasets": "basic_data, qsa_data", "q": "doc{<cnpj>}" }'   # shape (confirm)
```

### The datasets-on-demand model (cost core)

```
ONE call  ── document (CNPJ/CPF)  +  N datasets
   │
   ├── Dados Básicos        → cadastral (razão social, situação RFB, CNAE, endereço)
   ├── QSA dinâmico         → quadro societário + administração (RFB, real time)
   ├── Relacionamentos      → rede societária / UBO
   ├── compliance / risco   → sanctions / risk datasets
   └── marketplace de crédito → 3rd-party scores (SCR, Credit Bureau, …)

cost(call) = Σ price(dataset)         # billed per dataset, every call
total      = nº de chamadas × nº de datasets por chamada
```

- **500 consultas grátis/mês** em datasets internos; daí em diante **pay-as-you-use** (see the pricing
  table in `references/api-reference.md`).
- **Cobertura ~100% das empresas BR.** Um CNPJ fora da base interna é buscado em **fonte pública em
  tempo real sem custo extra** — but treat the result defensively (may be partial).

## DATASETS FOR COMPANY ONBOARDING (summary — full catalog in `references/api-reference.md`)

- **Empresas / Dados Básicos** — CNPJ cadastral: razão social, nome fantasia, situação cadastral RFB,
  natureza jurídica, CNAE principal/secundários, endereço, data de abertura. The **cheap gate**:
  R$ 0,02/consulta. *(exact field names: confirm against the docs.)*
- **QSA dinâmico / QSA de Recência Configurável** — quadro de sócios e administradores, pulled from the
  **Receita Federal in real time**; "recência configurável" lets you tune freshness. Endpoint
  `empresas_dynamic_qsa_data`
  (https://docs.bigdatacorp.com.br/plataforma/reference/empresas_dynamic_qsa_data). R$ 0,09/consulta,
  **sem teto**. The QSA is named-individual PII — handle accordingly.
- **Relacionamentos** — rede societária (sócios de sócios), the basis for **UBO / beneficiário final**
  resolution. R$ 0,03/consulta.
- **Compliance / risco** — sanctions, PEP, risk datasets. R$ 0,05–0,41/consulta.
- **Marketplace de scores de crédito** — 3rd-party scores billed per dataset, e.g. SCR Score Positivo
  (~R$ 7,00), Credit Bureau Data (~R$ 13,01). Use only when the flow calls for a score; the *credit
  policy* is a business decision.

## USE IN ONBOARDING FLOWS

BigDataCorp is the **self-service, low-cost alternative to Serpro Consulta CNPJ** for the
**cadastral / QSA gate** of:

- **Seller (assignor) company onboarding:** the CNPJ cadastral check (Dados Básicos) + the quadro
  societário (QSA dinâmico) for the company-validation step. Which situação RFB / fields gate approval
  is a policy decision.
- **Institutional / fund onboarding:** the same cadastral/QSA gate for the fund's CNPJ + its
  administração.
- **QSA / UBO enrichment:** Relacionamentos to resolve the rede societária / beneficiário final
  beyond the first-level QSA.

> BigDataCorp is an **aggregator**, not the official RFB source (that is Serpro). Use it as the cheap
> gate + enrichment layer; escalate to the authoritative source where the business rule requires it.

## ERRORS

| Symptom | Likely cause |
|--------|--------------|
| Auth failure | wrong/missing `AccessToken` **or** `TokenId`, or `Authorization: Bearer` used by mistake |
| Empty / partial dataset | CNPJ outside internal base (public-source fallback) or dataset has no data — map explicitly |
| Unexpected cost | too many datasets per call — cost = calls × datasets |
| 4xx validation | malformed document / dataset slug — read the error body (no PII in logs) |
| 429 / throttling | back off with jitter, retry idempotently (lookups are read-only → safe to retry) |

Lookups are **read-only**: retries are safe and need no write-idempotency key. Log error *codes* and
the *dataset names*, never the document or the QSA.

## TESTING AND MOCKS

- **Unit tests:** an `httptest.Server` that asserts both `AccessToken` and `TokenId` are present and
  `Authorization` is absent, asserts the dataset count per call, maps an empty dataset block to a
  "no data" error/value, and exercises `429` backoff.
- **Mock server:** a WireMock-style stub of the `/empresas` path keeps CI offline and deterministic.
  Use obviously fake identifiers (`<cnpj>`, `<cpf>`) and fake sócio names.
- Full test matrix in `references/go-integration.md`.

## INTEGRATING FROM A GO SERVICE

Full hex/clean blueprint (port fit, client with both auth headers, dataset-count cost handling,
tests) is in `references/go-integration.md`. Essentials:

- **Port (application/domain owns it):** a `RegistryValidator` / enrichment port with methods like
  `LookupCompany(ctx, doc, datasets) (domain.Company, error)`,
  `LookupQSA(ctx, doc) (domain.QSA, error)`, `LookupRelations(ctx, doc) (domain.Relations, error)`.
  Domain speaks empresa/sócio concepts, not BigDataCorp JSON.
- **Adapter (`internal/adapter/outbound/external/bigdatacorp`):** the only place that knows the
  `AccessToken` + `TokenId` headers, the dataset slugs, and the request body. Compile-time check
  `var _ port.RegistryValidator = (*Client)(nil)`. Map DTOs ↔ domain here.
- **Dataset count is explicit:** the call takes the dataset set; the client never defaults to "all"
  and the cost (datasets per call) is observable for auditing.
- **Resilience:** per-request timeout, jittered backoff on `429`/`5xx`, safe retries (read-only).
- **Config:** `BIGDATACORP_BASE_URL`, `BIGDATACORP_ACCESS_TOKEN`, `BIGDATACORP_TOKEN_ID` — all from
  env, secret-store backed.

## COMPLIANCE AND PII

- **LGPD:** CPF/CNPJ, razão social, and the entire QSA (named sócios/administradores) are personal
  data — keep them out of logs/traces; store the minimum required, with a retention policy.
- **Aggregator vs official source:** record, per lookup, whether the answer came from BigDataCorp
  (aggregator) vs an authoritative source — the audit trail must not blur the two.
- **Cost as audit:** record datasets requested per call (cost = calls × datasets) without the
  document/QSA payload.
- **Secrets:** both tokens live only in the secret store. Never in the repo.

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do this instead |
|--------------|--------------|-----------------|
| `Authorization: Bearer <token>` | BigDataCorp does not use it → auth failure | `AccessToken` + `TokenId` headers |
| Sending only one of the two tokens | auth failure | Both headers on every call |
| Requesting "all datasets" by default | Cost multiplies; PII over-collection | Explicit dataset set per step |
| Treating the response as official RFB | It is an aggregator; may be partial | Escalate to Serpro where authority is required |
| Assuming every field is present | Public-source fallback can be partial | Map "no data" explicitly |
| Logging the document or QSA | LGPD breach | Log call id + dataset names only |
| Hard-coding prices | Prices vary and change | Confirm on the price table; keep as config/notes |
| Committing the tokens | Credential leak | Secret store / environment only |

## PRE-DONE CHECKLIST

- [ ] Both `AccessToken` and `TokenId` sent; no `Authorization` header
- [ ] Tokens come from a secret store and never appear in logs, traces or the repo
- [ ] Dataset set is explicit per call; dataset count recorded/asserted
- [ ] Empty/partial datasets mapped to an explicit "no data" outcome
- [ ] Aggregator source recorded per lookup; authoritative escalation path defined where needed
- [ ] No CPF/CNPJ/QSA in logs; only call id and dataset names
- [ ] `429`/`5xx` retried with jitter (read-only → safe)
- [ ] Request shape, slugs and prices verified against the live docs

## REFERENCES

- `references/api-reference.md` — host/auth, the datasets-on-demand request model, the dataset
  catalog (Dados Básicos, QSA dinâmico, Relacionamentos, compliance/risco, marketplace de crédito),
  and the **pricing table**.
- `references/go-integration.md` — the onboarding fit (aggregator vs Serpro) and the Go
  Hexagonal/Clean adapter blueprint (port fit, two-token client, dataset-count cost, tests).

**Official documentation (verify against these — the API evolves):**

- Plataforma: https://docs.bigdatacorp.com.br/plataforma
- Tabela de preços: https://docs.bigdatacorp.com.br/plataforma/docs/tabela-de-precos
- QSA dinâmico (reference): https://docs.bigdatacorp.com.br/plataforma/reference/empresas_dynamic_qsa_data
