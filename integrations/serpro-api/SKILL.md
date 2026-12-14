---
name: serpro-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to the
  **Serpro APIs** — the two products a Brazilian onboarding/KYC backend typically consumes from a
  single provider (same OAuth credentials): **Consulta CNPJ** (the official Receita Federal (RFB)
  cadastral source) and **Datavalid** (PF identity validation against RFB/Senatran bases). Covers
  **Consulta CNPJ** production base `https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-v2/`
  and trial `https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-trial/v2/` (mock data), with its
  three tiers — **Básica** (`situacao_cadastral`, endereço, `cnae_fiscal`, `natureza_juridica`,
  telefone), **QSA** (Básica + quadro societário + opção MEI/Simples), **Empresa** (Básica + QSA +
  CPF/CNPJ dos sócios) — and **Datavalid (V4)** for PF identity: dados cadastrais (CPF/nome/
  nascimento), facial + liveness (prova de vida), up to 10 fingerprints, and CNH QR Code decode.
  Covers the shared **OAuth2** auth: a **Consumer Key + Consumer Secret** pair → `POST` to the token
  endpoint → **Bearer token valid for 1h** sent as `Authorization: Bearer <token>` and renewed when
  a call returns `401` (cache and reuse the token, never one token per request). Triggers on phrases
  — "serpro", "serpro api", "consulta cnpj", "consulta cnpj serpro", "datavalid", "prova de vida",
  "liveness serpro", "biometria facial serpro", "qsa", "quadro societário", "situação cadastral",
  "cnae", "natureza jurídica", "validação cadastral pf", "consumer key consumer secret",
  "apiserpro", "gateway.apiserpro". Triggers on config keys like `SERPRO_CONSUMER_KEY` /
  `SERPRO_CONSUMER_SECRET` / `SERPRO_BASE_URL` and on Go files under
  `internal/adapter/outbound/external/serpro/`. Emphasizes **never sending `Authorization: Bearer`
  without first minting a token from the key/secret pair, caching the 1h token and refreshing on
  `401`, keeping the trial host (mock data) impossible to confuse with production, never logging
  CPF/CNPJ payloads or the key/secret, and using the cadastral result as a registry-validation gate
  (not a credit bureau)**.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: serpro
  protocol: rest
  pattern: outbound-adapter
  region: brazil
---

# Serpro APIs — Consulta CNPJ + Datavalid Playbook

You are building or maintaining a backend service that owns every outbound call to **Serpro**.
Serpro is the Brazilian federal data provider; an onboarding/KYC flow typically uses two of its
products, both behind the **same provider and the same OAuth credentials**:

- **Consulta CNPJ** — the official **Receita Federal (RFB)** cadastral source. It is the **national
  cadastral gate** for onboarding a company, and the source of the **CNAE** (economic activity
  code) used for sector matching.
- **Datavalid (V4)** — **PF identity validation** against RFB/Senatran bases (dados cadastrais,
  facial + liveness / prova de vida, digitais, CNH QR Code decode). It validates the **legal
  representative (PF)** at onboarding.

Keep one service as the single hop to Serpro: the single holder of the Consumer Key/Secret and the
single place that mints and caches the Bearer token.

This file is the spine. The exhaustive endpoint/field catalog, the tier matrix, and the pricing table
live in `references/api-reference.md`; the validation flow and the Go adapter blueprint live in
`references/go-integration.md`.

> **Scope note:** business rules (which CNPJs may onboard, what `situacao_cadastral` blocks, which
> CNAE sectors are allowed, whether Datavalid facial is required, credit policy) belong to your
> compliance/risk owners, **not here**. This skill is the *technical* integration contract.

## NON-NEGOTIABLES (flag any violation before anything else)

1. **There is no bare API key — you mint a Bearer token from the Consumer Key + Secret.** Serpro
   authenticates with **OAuth2**: send the `Consumer Key` + `Consumer Secret` pair to the **token
   endpoint** once, receive a **Bearer token valid for 1h**, then send `Authorization: Bearer <token>`
   on every API call. Sending the raw key/secret on an API call, or a `Bearer` with no minted token,
   yields `401`.
2. **Cache the token and reuse it; refresh on `401`.** A token is good for ~1h. Mint once, cache it in
   memory with its expiry, reuse across requests, and proactively refresh shortly before expiry. On a
   `401` (token expired/revoked) clear the cache, re-mint, and replay the request **once**. One token
   per request is wrong (it wastes the token endpoint and may be throttled).
3. **Consumer Key, Consumer Secret, and the Bearer token never reach the repo, a log line, a trace, or
   a Helm values file.** They come from the environment / secret store: `SERPRO_CONSUMER_KEY`,
   `SERPRO_CONSUMER_SECRET`. Never log the token either — it is a 1h credential.
4. **Trial and production must be impossible to confuse.** The **trial** Consulta CNPJ host
   (`…/consulta-cnpj-df-trial/v2/`) returns **mock data** — it must never advance a real onboarding
   decision. Drive the host from config (`SERPRO_BASE_URL`), stamp the environment on every audit
   record, and never let a trial response approve a real company.
5. **CPF, CNPJ, full name, birth date, the QSA, and any biometric payload never reach a log/trace/
   error.** LGPD. Log the **operation** and your **internal reference id** — never the cadastral or
   biometric data behind it. Datavalid facial/liveness/digital payloads are especially sensitive: keep
   them out of logs and persist only what your retention policy requires.
6. **Consulta CNPJ is a registry-validation gate, not a credit bureau.** The cadastral result
   (`situacao_cadastral`, CNAE, natureza jurídica, QSA) answers "does this company exist and is it
   active?". It is **not** a credit score or default-history source (Serasa/CenProt-style bureaus) —
   keep those two ports distinct (`RegistryValidator` vs `CreditBureau`).
7. **Pick the cheapest tier that answers the question.** Consulta CNPJ is **pay-per-use** and priced
   per tier — Básica < QSA < Empresa. Do not call **Empresa** when **Básica** answers the onboarding
   gate. (Pricing table in `references/api-reference.md`.)
8. **Fail closed on a non-`200`.** A `200` with the cadastral body is the only "valid" answer; treat a
   `4xx`/`5xx`, a missing field, or a `situacao_cadastral` that is not active per your policy as a
   non-approval. Never approve on a guess.
9. **Datavalid validates the *legal representative (PF)*, not the company.** Consulta CNPJ answers "is
   this company real and active?"; Datavalid answers "is this person who they claim to be?". They are
   two products with one credential — do not conflate their results.
10. **Retry idempotently on `429`/`5xx`; back off with jitter.** Serpro is a shared government gateway;
    respect rate limits. Reads are safe to retry; carry your own request reference for auditability.

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the Serpro outbound adapter in a Go (or other) backend service | **Yes** |
| Validating a CNPJ at company onboarding (the cadastral gate) | **Yes** |
| Reading CNAE / natureza jurídica / QSA for sector matching | **Yes** |
| Validating a legal representative (PF) via Datavalid (cadastral / facial / liveness / digitais / CNH QR) | **Yes** |
| Implementing the OAuth token mint + 1h cache + refresh-on-401 | **Yes** |
| Choosing the Consulta CNPJ tier (Básica / QSA / Empresa) for a use case | **Yes** |
| Debugging a `401` (no minted token / expired), trial-vs-prod mix-up, missing field | **Yes** |
| Deciding which `situacao_cadastral` blocks / which CNAE is allowed / whether facial is required | **No** — policy decision, not an API question |
| Credit score / default history (Serasa/CenProt-style `CreditBureau`) | **No** — different port; not Serpro |
| Generic Go Hexagonal/Clean structure unrelated to Serpro | **No** — use a Go Hexagonal/Clean skill |
| NF-e fiscal validation (notas fiscais) | **No** — a different provider |
| A different cadastral/identity provider (BigDataCorp, idwall, Serasa cadastral) | **No** — wrong provider; pattern transfers, wire contract does not |

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Backend service · onboarding domain (Go hex/clean)                       Serpro
  ┌──────────────────────────────────────────────────────┐    ┌────────────────────────┐
  │ application/onboarding                                 │    │ gateway.apiserpro.      │
  │   UseCases ─────▶ ports:                               │    │   serpro.gov.br         │
  │              ▼ RegistryValidator / PFIdentityValidator │    │                         │
  │  adapter/outbound/external/serpro.Client ── OAuth ───▶ │    │  POST /token (key+sec)  │
  │   token.go: mint once, cache 1h, refresh on 401       │────▶│   → Bearer (1h)         │
  │   cnpj.go: Básica / QSA / Empresa                     │REST │  GET consulta-cnpj-df-  │
  │   datavalid.go: PF cadastral/facial/liveness/CNH      │────▶│      v2/{tier}/{cnpj}   │
  │   Authorization: Bearer <cached token>               │    │  POST datavalid/v4/...  │
  └──────────────────────────────────────────────────────┘    └────────────────────────┘
```

**Invariants:**

- **Credentials live in one service.** Other services express *intent* ("validate this CNPJ",
  "validate this representative"); the owning service holds the Serpro contract, the Consumer
  Key/Secret, and the cached Bearer token.
- **One token, shared.** A single token source mints from the key/secret pair, caches for ~1h, and is
  shared by both products (Consulta CNPJ and Datavalid use the same OAuth credential).
- **Outbound is a port.** The application defines a `RegistryValidator` port (and a PF-identity port
  for Datavalid); the client implements them in `internal/adapter/outbound/external/serpro`.
  Domain/application never import Serpro HTTP types.
- **No inbound from Serpro.** Serpro is request/response only — there is **no webhook**.
  Reconciliation is the synchronous response plus your persisted verdict.

## API FUNDAMENTALS

### Hosts, auth, headers

```
Consulta CNPJ — production:  https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-v2/
Consulta CNPJ — trial:       https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-trial/v2/   # MOCK data
Datavalid (V4):              https://gateway.apiserpro.serpro.gov.br/datavalid/v4/   (confirm exact base/path)

# 1) mint a token (once; cache ~1h)
POST https://gateway.apiserpro.serpro.gov.br/token   # confirmed (quick-start doc)
  Authorization: Basic base64(ConsumerKey:ConsumerSecret)
  Content-Type: application/x-www-form-urlencoded
  grant_type=client_credentials
  → { "access_token": "...", "token_type": "Bearer", "expires_in": 3600 }

# 2) call the API with the minted token
Authorization: Bearer <access_token>        # NOT the raw key/secret
Accept:        application/json
```

> The token-mint mechanism above is the standard Serpro gateway (WSO2) OAuth2 pattern. The
> **token-endpoint URL is confirmed** (`/token` on the gateway, per the quick-start doc); the
> **Datavalid base path** is still `(confirm)` against the official docs before pinning it.

```bash
# Consulta CNPJ — Básica (trial host = mock data; never advances a real decision)
# <trial-sample-cnpj> = one of the sample CNPJs listed in the vendor quick-start for the trial host
curl https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-trial/v2/basica/<trial-sample-cnpj> \
  -H "Authorization: Bearer $SERPRO_TOKEN" \
  -H "Accept: application/json"
```

### Two products, one credential

```
Consumer Key + Consumer Secret  ── SERPRO_CONSUMER_KEY / SERPRO_CONSUMER_SECRET (secret store)
   │  POST /token  → Bearer token (1h)  ── cached in memory, refreshed on 401
   ├── Consulta CNPJ   → company cadastral gate (Básica / QSA / Empresa)
   └── Datavalid (V4)  → legal representative (PF) identity validation
```

### Access and trial (how the credential is obtained)

- **Demonstração (mock)** — no login; test the trial host in the Swagger demo immediately. Mock data,
  never a real decision.
- **Degustação (real trial)** — **30 dias / 3.000 consultas** free; yields a **real Consumer
  Key/Secret** in the Área do Cliente (`cliente.serpro.gov.br`). Cancel by day 30 / on the cap.
- **Contracting needs an `e-CNPJ`** (PJ digital certificate, prefer **A1 arquivo** for server/CI use)
  to sign online; no e-CNPJ → manual form. A personal CPF/`e-CPF` only runs the mock demo — it does
  **not** sign the company contract. Step-by-step and certificate guidance in
  `references/api-reference.md` (Contratação e trial).

## CONSULTA CNPJ — THE CADASTRAL GATE (summary — full detail in `references/api-reference.md`)

The official RFB cadastral source. **Three tiers**, cheapest first — pick the one that answers the
question:

- **Básica** — `situacao_cadastral` + endereço + **CNAE** (`cnae_fiscal`) + **natureza jurídica** +
  telefone. Enough for the "is the company real and active" check and for CNAE sector matching.
- **QSA** — Básica **+ quadro societário** (sócios/administradores) **+ opção MEI / Simples**.
- **Empresa** — Básica **+ QSA + CPF/CNPJ dos sócios**. The most complete (and most expensive) tier.

Use this result as the registry-validation verdict. Your policy decides which `situacao_cadastral` /
natureza jurídica blocks onboarding; the API just reports it.

Docs: https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/

## DATAVALID (V4) — PF IDENTITY (summary — full detail in `references/api-reference.md`)

Validates a **person (PF)** against RFB/Senatran bases. Capabilities:

- **Dados cadastrais** — CPF + nome + data de nascimento (and related cadastral fields) → match/no-match.
- **Biometria facial + liveness (prova de vida)** — compare a face / confirm the person is live.
- **Até 10 digitais** — fingerprint validation.
- **Decode de QR Code de CNH** — read/validate the QR on a digital CNH.

It validates the **legal representative (PF)** at onboarding. Facial/liveness may be out of scope for
an MVP that relies on document upload only; Datavalid facial is the path for when that requirement
flips. Treat exact Datavalid sub-endpoints/fields as `(confirm)` against the docs.

Docs: https://apicenter.estaleiro.serpro.gov.br/documentacao/datavalid/

## TYPICAL ONBOARDING USES

- **Company onboarding:** Consulta CNPJ (Básica) is the cadastral gate — the real implementation of a
  `RegistryValidator` port (replacing a mock). Datavalid validates the **legal representative (PF)**.
- **Institutional/fund onboarding:** the same Consulta CNPJ gate validates the entity's CNPJ.
- **Sector matching:** the **CNAE** returned by Consulta CNPJ (Básica) can be checked against allowed
  or vetoed sectors in a mandate or credit policy.

The validation flow, verdict states and where each port plugs in are in
`references/go-integration.md`.

## ERRORS

| Status | Meaning | Typical cause |
|--------|---------|---------------|
| 400 | Bad request | malformed CNPJ/CPF or params |
| 401 | Unauthorized | no minted token, expired/revoked token, or raw key/secret instead of a Bearer |
| 403 | Forbidden | the credential lacks access to that product/tier |
| 404 | Not found | CNPJ/PF not in base |
| 422 | Validation | inspect the message |
| 429 | Too many requests | gateway rate limit — back off with jitter |
| 5xx | Provider/base unavailable | RFB/Senatran or gateway down — retry, fail closed (no approval) |

On `401`, refresh the token and retry **once**. On `429`/`5xx`, jittered backoff. Log the status and
your internal reference id — **never** the cadastral/biometric payload.

## TESTING AND MOCKS

- **Trial host (`…consulta-cnpj-df-trial/v2/`)** returns mock data for the sample CNPJs listed in the
  vendor quick-start (an active company with QSA, an alphanumeric CNPJ, a suspended company for the
  non-active case). Use it to wire the integration; never to approve a real decision.
- **Unit tests:** an `httptest.Server` that asserts the token mint (Basic `key:secret`), then
  `Authorization: Bearer <tok>` on API calls, a `401` followed by re-mint and a single replay, tier
  paths, `429` backoff, and `5xx` → pending (never approved).
- **Mock server for staging:** a WireMock-style stub of the token endpoint and the `basica`/`qsa`
  paths keeps CI offline and deterministic. Use obviously fake identifiers (`<cnpj>`, `<cpf>`).
- Full test matrix in `references/go-integration.md`.

## INTEGRATING FROM A GO SERVICE

Full hex/clean blueprint (ports, client with token cache + refresh-on-401, DTO↔domain mapping, typed
errors, tests) is in `references/go-integration.md`. Essentials:

- **Port (application/domain owns it):** `RegistryValidator` with a method like
  `ValidateCNPJ(ctx, cnpj, tier) (domain.CadastralResult, error)`. Datavalid gets its own PF-identity
  port. Domain speaks cadastral/identity concepts, not Serpro JSON.
- **Adapter (`internal/adapter/outbound/external/serpro`):** the only place that knows the token-mint,
  the `Authorization: Bearer` header, the per-tier paths, and the trial-vs-prod host. Compile-time
  check `var _ port.RegistryValidator = (*Client)(nil)`. Map DTOs ↔ domain here.
- **Token source:** one `tokenSource` mints from key/secret, caches with expiry (~1h), refreshes
  proactively and on `401`; shared by Consulta CNPJ and Datavalid.
- **Resilience:** per-request timeout, jittered backoff on `429`/`5xx`, retry-once on `401`, fail
  closed on non-`200`.
- **Config:** `SERPRO_BASE_URL`, `SERPRO_CONSUMER_KEY`, `SERPRO_CONSUMER_SECRET` (plus the token URL /
  Datavalid base, the latter `(confirm)`) — all from env.

## COMPLIANCE AND PII

- **LGPD:** CPF/CNPJ, nome, nascimento, QSA, and every biometric payload are personal data. Keep them
  out of logs/traces; store the minimum your policy requires. Datavalid facial/liveness/digital data
  is the most sensitive surface — minimize and protect it.
- **Trial = mock:** only the **production** host returns real cadastral data. Trial is for wiring/tests
  and must never advance a real onboarding decision.
- **Cost discipline:** pay-per-use — pick the cheapest tier that answers the gate; do not over-call.
- **Auditability:** record, per operation, the Serpro product + tier, the environment (trial/prod), the
  status, and your internal reference id — **without** the cadastral/biometric data.

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do this instead |
|--------------|--------------|-----------------|
| Sending the raw Consumer Key/Secret as the API credential | `401` — Serpro wants a minted Bearer | `POST /token` with Basic `key:secret`, then Bearer |
| Minting a token per request | Wastes the token endpoint, may be throttled | One cached token (~1h), refresh on expiry/`401` |
| Looping on `401` | Hammers the gateway when credentials are really wrong | Refresh once, replay once, then fail |
| Pointing production config at the trial host | Mock data approves a real company | `SERPRO_BASE_URL` per environment; stamp the environment on every verdict |
| Calling **Empresa** for a gate that **Básica** answers | Roughly 2x the cost per call | Cheapest tier that answers the question |
| Treating Consulta CNPJ as a credit check | It reports registry status, not creditworthiness | Separate `RegistryValidator` and `CreditBureau` ports |
| Approving on a `5xx` or missing field | Wrong approvals during provider outages | Fail closed; verdict `PENDING` and retry |
| Conflating Datavalid (person) and Consulta CNPJ (company) results | Wrong subject validated | Two ports, two verdicts |
| Logging CPF/CNPJ/QSA/biometrics or the token | LGPD breach, credential leak | Log status + internal reference id only |
| Skipping the local check-digit validation | Pays for junk lookups | Validate CNPJ/CPF check digits locally before any call |
| Waiting for a webhook | Serpro has none | Use the synchronous response and persist the verdict |

## PRE-DONE CHECKLIST

- [ ] Token minted from key+secret (Basic), cached ~1h, refreshed proactively and on `401` (replay once)
- [ ] `Authorization: Bearer <minted token>` on every API call; raw key/secret never sent as the API credential
- [ ] Key, secret and token come from a secret store and never appear in logs, traces or the repo
- [ ] Host driven by config; trial can never approve a real onboarding; environment stamped on verdicts
- [ ] Cheapest tier used; verdicts cached/short-circuited per (identifier, environment)
- [ ] CNPJ/CPF check digits validated locally before any API call
- [ ] Non-`200`/missing field fails closed; `5xx`/`429` retried with jitter and yield `PENDING`
- [ ] Registry (company) and identity (person) ports kept separate; neither treated as credit bureau
- [ ] No CPF/CNPJ/QSA/biometrics in logs; only status and internal reference id
- [ ] Datavalid base path and any `(confirm)` field verified against the live docs

## REFERENCES

- `references/api-reference.md` — Consulta CNPJ endpoint catalog + the Básica/QSA/Empresa field and
  tier matrix, the Datavalid (V4) capability surface, the OAuth token contract, the **pricing table**,
  contracting/trial steps, and the error table.
- `references/go-integration.md` — the validation flow, idempotency rules, and the Go Hexagonal/Clean
  adapter blueprint (`RegistryValidator` port, token-cache client, cnpj/datavalid/dto/errors files,
  refresh-on-401, tests).

**Official documentation (verify against these — the API evolves):**

- Consulta CNPJ: https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/
- Consulta CNPJ — quick start (token + trial curl): https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/quick_start/
- Consulta CNPJ — como contratar: https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/como_contratar/
- Consulta CNPJ — demonstração v2 (Swagger mock): https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/demonstracao-v2/
- Datavalid: https://apicenter.estaleiro.serpro.gov.br/documentacao/datavalid/
- Loja Serpro (contratação): https://www.loja.serpro.gov.br/consulta-cnpj/product/consultacnpj · https://loja.serpro.gov.br/datavalid
- Área do Cliente (Consumer Key/Secret): https://cliente.serpro.gov.br/
- API Center (provider portal): https://apicenter.estaleiro.serpro.gov.br/
