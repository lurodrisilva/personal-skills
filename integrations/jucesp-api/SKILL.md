---
name: jucesp-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to the
  **JUCESP / Prodesp** APIs (the **portal de APIs do estado de SP**) — typically from a backend service
  acting as the outbound adapter. These are **SP state government** company-registry APIs used as a
  **high-trust enrichment / verification layer for São Paulo companies**, layered on top of a national
  source — **NOT a national onboarding gate**. Covers the three JUCESP products on the Prodesp portal:
  **`jucesp-rfb`** (situação da empresa na Receita Federal — RFB is national by nature, but whether THIS
  product is exposed nationally or only via the SP/REDESIM pipeline is **(confirm)** / unverified),
  **`cdesp-empresas`** (validação de **representantes/sócios e seus poderes** — input NIRE e/ou CNPJ;
  **SP-only**), and **`jucesp-cnaes`** (CNAEs principal+secundárias por **NIRE**; **SP-only**; requires a
  prior NIRE-by-CNPJ lookup via the sibling `jucesp-empresas-por-cnpj`). Covers the portal and access
  model: registro de aplicação em `https://api.prodesp.sp.gov.br/` → **Client ID + Secret Token** issued by
  **IDP.SP.GOV.BR** (OAuth **client_credentials**); JUCESP/REDESIM integration by **convênio/credenciamento
  governamental** (adesão à REDESIM — VRE|REDESIM), homologação→produção environments, **governo-a-governo**
  as the primary case. **Pricing is not public / agreement-based** — per-transaction (volume) charge + a
  one-off development fee per API, by agreement with Prodesp; **not necessarily free**. The **DECISIVE
  LIMITATION**: `cdesp-empresas` and `jucesp-cnaes` cover only companies registered at the **SP Junta
  Comercial** — companies of other Juntas (JUCERJA, JUCEMG…) **do not appear** — so JUCESP is enrichment
  over a national source (e.g. a national CNPJ lookup), never the primary gate for a national book. Most
  valuable use: **validating a representative's powers** at a contract-signature step. Triggers on phrases
  — "jucesp", "prodesp", "redesim", "situação receita", "representantes da empresa", "poderes do
  representante", "cnae da empresa", "integrador sp", "portal de apis sp", "convênio prodesp",
  "idp.sp.gov.br", "nire". Triggers on config keys like `PRODESP_CLIENT_ID` / `PRODESP_CLIENT_SECRET` and
  on Go files under `internal/adapter/outbound/external/jucesp/`. Emphasizes **never logging or persisting
  CNPJ/CPF/NIRE/representative PII; falling back to the national source when a company is not
  SP-registered; treating these gov pages as JS-rendered/login-gated so confirmed vs inferred detail is
  explicit; and never confusing homologação with produção**. Secrets and PII never in the repo.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: jucesp-prodesp
  protocol: rest
  pattern: outbound-adapter
  region: brazil
---

# JUCESP / Prodesp APIs — SP Registry Enrichment Playbook

You are building or maintaining the **outbound adapter** for the **JUCESP / Prodesp** APIs (the *portal de
APIs do estado de SP*). JUCESP (Junta Comercial do Estado de São Paulo), served through **Prodesp**,
exposes company-registry data for **São Paulo** companies: situação na Receita Federal,
representantes/sócios and their powers, and CNAEs. Use it as a **high-trust enrichment / verification
layer for SP companies** — *not* as the primary national onboarding gate. Keep one integration service as
the single hop, the single holder of the convênio credentials, and the single place that decides SP vs
national fallback.

This file is the spine. The exhaustive endpoint/field catalog lives in `references/api-reference.md`; the
onboarding wiring and the Go adapter blueprint live in `references/onboarding-integration.md`.

> **Scope note:** business rules (which companies must be enriched, when JUCESP is required vs
> nice-to-have, retention) are a product/compliance decision and live outside this skill. This skill is
> the *technical* integration contract.

> **Confidence note:** the Prodesp/JUCESP portal pages are **JS-rendered and partly login/convênio-gated**.
> Concrete paths, field names, and exact product behavior were **not directly captured** and are marked
> **(confirm)** throughout. Treat anything not marked confirmed as **inferred** — verify against the live
> portal and the convênio documentation before pinning an integration.

---

## NON-NEGOTIABLES (flag any violation before anything else)

1. **JUCESP is SP-only enrichment, NOT the primary gate.** `cdesp-empresas` and `jucesp-cnaes` only know
   companies registered at the **SP Junta Comercial**. A company registered in JUCERJA, JUCEMG, or any
   other Junta **does not exist** to these APIs. The **primary** cadastral source is national (a national
   CNPJ lookup); JUCESP layers high-trust SP data on top. **Never make a national onboarding decision
   conditional on a JUCESP hit** — a miss usually means "not an SP company", not "invalid company".
2. **SP-coverage guard before every JUCESP call.** Decide SP-vs-not from the national source (UF / Junta
   of registration) *before* calling Prodesp, and **fall back to the national source** when the company is
   not SP-registered. The adapter must never treat a "not found in SP" as a hard failure of the company.
3. **Credentials (Client ID + Secret Token) never reach the repo, a log line, a trace, or a values file.**
   They are issued by **IDP.SP.GOV.BR** for your registered application and come from the environment /
   secret store: `PRODESP_CLIENT_ID`, `PRODESP_CLIENT_SECRET`. The OAuth access token they mint is equally
   secret — cache it in memory, never persist or log it.
4. **CNPJ, CPF, NIRE, representative names, and powers are PII — never log/trace/persist beyond need.**
   LGPD. Log a **correlation id** and the *outcome* (e.g. "SP company, powers confirmed") — never the
   personal data behind it. Representative/poderes data is especially sensitive.
5. **homologação and produção must be impossible to confuse.** The convênio provisions a homologação
   environment first, then produção. Drive the host/credentials from config, stamp the environment on
   every audit record, and never let a homologação response advance a real cadastral/credit decision.
6. **`jucesp-cnaes` is keyed by NIRE, not CNPJ — chain the lookup.** You cannot call `jucesp-cnaes` with a
   CNPJ. First resolve the **NIRE** via the sibling `jucesp-empresas-por-cnpj` (CNPJ → NIRE), then call
   `jucesp-cnaes` with that NIRE. Skipping the chaining step is the #1 JUCESP integration mistake.
7. **Access is by convênio/credenciamento governamental, not self-serve.** Beyond the app registration on
   the portal, JUCESP/REDESIM integration requires **adesão à REDESIM** (VRE|REDESIM) — a government
   convênio. **Governo-a-governo is the primary case.** Do not assume a private company can simply sign up
   and call produção; that is a contractual/onboarding gate, not just a technical one. *(confirm the exact
   path for a private company via the convênio docs.)*
8. **Pricing is not public / agreement-based — do not assume it is free.** The model is **(a)** a
   per-transaction charge (by volume) **+ (b)** a one-off development fee per API, defined by agreement
   with Prodesp. Costs and SLA are **not published**. State this to anyone planning capacity or unit
   economics.
9. **`jucesp-rfb` national exposure is UNVERIFIED.** RFB situação is national *by nature*, but whether
   **this Prodesp product** is exposed nationally or only inside the SP/REDESIM pipeline is **(confirm)**.
   Do not build a national flow on `jucesp-rfb` until confirmed — use the national source for national RFB
   situação.
10. **Tolerate the gaps.** Because the contract is convênio-gated and partly unverified, every JUCESP call
    path must degrade gracefully: timeout, fall back to the national source, and never block a journey on a
    JUCESP detail that is itself marked `(confirm)`.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the JUCESP/Prodesp outbound adapter | **Yes** |
| Enriching an **SP** company's cadastro with situação RFB / CNAE | **Yes** |
| Validating **representative powers** before a signature via `cdesp-empresas` | **Yes** |
| Resolving NIRE-by-CNPJ then chaining to `jucesp-cnaes` | **Yes** |
| Implementing the SP-coverage guard + national-source fallback | **Yes** |
| OAuth `client_credentials` against IDP.SP.GOV.BR + token cache | **Yes** |
| Debugging a `not found` that is really "not an SP company" | **Yes** |
| Deciding the national cadastral gate / who must onboard / credit policy | **No** — business decision |
| National CNPJ situação / QSA as the **primary** source | **No** — use the national source |
| Generic Go Hexagonal/Clean structure unrelated to JUCESP | **No** — a Go hex/clean skill |
| NF-e fiscal validation | **No** — use `nuvem-fiscal-api` |
| E-signature document flow | **No** — an e-signature skill (JUCESP only *verifies who may sign*) |

---

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Internal platform              Integration service (Go hex/clean)              Prodesp / JUCESP (SP)
  ┌───────────────┐  enrich      ┌──────────────────────────────────────┐    ┌────────────────────────┐
  │ onboarding /  │────────────▶ │ application                          │    │ api.prodesp.sp.gov.br  │
  │ signature     │              │   UseCases                           │    │  IDP.SP.GOV.BR (OAuth) │
  │ service       │              │     │ ports:                          │    │   client_credentials   │
  └───────────────┘              │     ├─ RegistryEnrichment ───────────┼──▶ │  jucesp-rfb (confirm)  │
                                 │     └─ RepresentativePowers ─────────┼──▶ │  jucesp-empresas-por-  │
                                 │  outbound/external/jucesp.Client     │REST│    cnpj (NIRE lookup)  │
                                 │   - OAuth token cache (IDP.SP)       │────▶│  jucesp-cnaes (by NIRE)│
                                 │   - SP-coverage guard ──┐            │    │  cdesp-empresas        │
                                 │   - fallback to national│ source     │    │    (representantes)    │
                                 │   Client ID + Secret per env         │    └────────────────────────┘
                                 └──────────────────────────────────────┘
                                       │ not SP-registered → national source (national CNPJ lookup)
```

**Invariants:**

- **Credentials live only in the integration service.** Other services express *intent* ("enrich this SP
  company", "confirm this signatory has powers"); the adapter owns the Prodesp contract and the convênio
  creds.
- **SP-coverage is decided before the call.** The adapter (or its caller) knows the company's Junta/UF from
  the national source and only calls JUCESP for SP companies; otherwise it falls back to the national
  source.
- **Outbound is a port.** The application defines `RegistryEnrichment` / `RepresentativePowers`
  interfaces; the client implements them in `internal/adapter/outbound/external/jucesp`.
  Domain/application never import Prodesp HTTP/JSON types.
- **Enrichment is advisory.** A JUCESP miss enriches less; it does not invalidate the company. Only a
  national source can fail a national onboarding.

---

## API FUNDAMENTALS

### Portal, auth, environments

```
Portal de APIs:        https://api.prodesp.sp.gov.br/
Cadastro de aplicação: https://api.prodesp.sp.gov.br/cadastro-de-aplicacao
Catálogo JUCESP:       https://api.prodesp.sp.gov.br/portaldeapis/category/cat%C3%A1logo-de-apis/apis-para-governo/jucesp
Integrador estadual:   https://integrador.sp.gov.br/

Auth:        OAuth 2.0 client_credentials at IDP.SP.GOV.BR (confirm exact token endpoint)
Credentials: Client ID + Secret Token, issued by IDP.SP.GOV.BR for your registered application
Call header: Authorization: Bearer <access_token>   (confirm)
Environments: homologação → produção (provisioned via the convênio)
```

```bash
# 1) Mint an access token (client_credentials) — exact endpoint/params are (confirm)
curl -X POST "https://idp.sp.gov.br/oauth/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials" \
  -d "client_id=$PRODESP_CLIENT_ID" \
  -d "client_secret=$PRODESP_CLIENT_SECRET"        # (confirm token URL, scopes, expiry)

# 2) Call a JUCESP product with the bearer token (path is (confirm))
curl -X GET "https://api.prodesp.sp.gov.br/.../jucesp-empresas-por-cnpj?cnpj=<cnpj>" \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

### The convênio / credenciamento gate (access core)

```
1. Register your application on the Prodesp portal  → app + Client ID + Secret (IDP.SP.GOV.BR)
2. Adesão à REDESIM / convênio (VRE|REDESIM)        → grants JUCESP/REDESIM integration  (confirm path for a private company)
3. Homologação                                       → wire & test
4. Produção                                          → real cadastral data
```

- **Governo-a-governo is the primary case** — the convênio model is built for state/municipal integrators.
- **Self-serve does not get you to produção** — registration alone is not the convênio.
- **Pricing**: not public; per transaction + one-off dev fee per API; **not necessarily free**.

---

## THE THREE JUCESP PRODUCTS (summary — full detail in `references/api-reference.md`)

| Product | What it returns | Input | Coverage |
|---------|-----------------|-------|----------|
| **`jucesp-rfb`** | Situação da empresa na **Receita Federal** | CNPJ *(confirm)* | RFB is national by nature; **whether THIS product is exposed nationally or only via the SP/REDESIM pipeline is (confirm)** |
| **`cdesp-empresas`** | **Representantes/sócios e seus poderes** (who may sign, with what powers) | **NIRE and/or CNPJ** *(confirm)* | **SP-only** — companies of other Juntas do not appear |
| **`jucesp-cnaes`** | **CNAEs** principal + secundárias | **NIRE** (requires prior `jucesp-empresas-por-cnpj` CNPJ→NIRE lookup) | **SP-only** |

- **`jucesp-empresas-por-cnpj`** is the **sibling lookup** that maps **CNPJ → NIRE**; it is the prerequisite
  for `jucesp-cnaes` (and possibly for `cdesp-empresas` when you only have a CNPJ). *(confirm exact name/path.)*
- The standout value is **`cdesp-empresas` poderes do representante** — confirming that the person signing
  a contract actually has the powers per the Junta record.

---

## CANONICAL FLOWS (full detail in `references/api-reference.md`)

1. **SP-coverage decision (always first).** From the national source, read the company's Junta/UF. If not
   SP → **stop, use the national source**. If SP → proceed to JUCESP enrichment.
2. **Situação RFB** — `jucesp-rfb` for the SP company *(or the national source if `jucesp-rfb` national
   exposure is unconfirmed)*.
3. **NIRE resolution** — `jucesp-empresas-por-cnpj` (CNPJ → NIRE).
4. **CNAEs** — `jucesp-cnaes` with the NIRE → principal + secundárias.
5. **Powers** — `cdesp-empresas` (NIRE and/or CNPJ) → representantes e poderes; match against the intended
   signatory at the signature step.

Each step degrades gracefully (timeout → fall back to national source / mark enrichment incomplete). See
`references/onboarding-integration.md` for the flow wiring and the Go adapter.

---

## ERRORS (inferred — confirm against the live portal)

| Status | Likely meaning | Typical cause |
|--------|----------------|---------------|
| 400 | Bad request | malformed CNPJ/NIRE, missing required param |
| 401 | Unauthorized | bad/expired token, wrong Client ID/Secret, not Bearer |
| 403 | Forbidden | convênio/scope not granted for this product or environment |
| 404 | Not found | **often "not an SP company"**, not "invalid company" — fall back, don't fail |
| 429 | Too many requests | rate/quota limit (per-transaction billing) — back off with jitter |
| 5xx | Upstream outage | timeout + fall back to national source |

Treat `404` on `cdesp-empresas` / `jucesp-cnaes` as **"company not registered in SP"** → fall back, never a
hard onboarding failure. Map only the *category* of error into logs (no CNPJ/NIRE/PII).

---

## INTEGRATING INTO A GO SERVICE

Full hex/clean blueprint (ports, OAuth token-cache client, NIRE chaining, SP-coverage guard, typed errors,
tests) is in `references/onboarding-integration.md`. Essentials:

- **Ports (application owns them):** `RegistryEnrichment` (situação RFB + CNAEs for an SP company) and
  `RepresentativePowers` (representantes e poderes). Domain speaks company/registry concepts, not Prodesp
  JSON.
- **Adapter (`internal/adapter/outbound/external/jucesp`):** the only place that knows the IDP.SP OAuth
  flow, the Prodesp paths, the NIRE chaining, and the SP-coverage guard. Compile-time check
  `var _ port.RepresentativePowers = (*Client)(nil)`. Map DTOs ↔ domain here.
- **OAuth token cache:** mint via IDP.SP `client_credentials`, cache in memory until expiry, refresh on `401`.
- **SP-coverage guard:** the caller passes the Junta/UF (from the national source); the adapter refuses (or
  the use case skips) JUCESP for non-SP companies and falls back to the national source.
- **Resilience:** per-request timeout, jittered backoff on `429`/`5xx`, `404`→fallback (not failure).
- **Config:** `PRODESP_CLIENT_ID`, `PRODESP_CLIENT_SECRET`, `PRODESP_BASE_URL`, `PRODESP_TOKEN_URL`,
  `PRODESP_ENV` (homolog|prod) — all from env.
- **Testing:** use `httptest` or a mock server; assert `client_credentials`, token reuse, refresh on `401`,
  NIRE chaining, 404-as-fallback and no PII in logs. Treat homologação responses as non-authoritative.

---

## COMPLIANCE & PII (LGPD)

- **LGPD:** CNPJ, CPF, NIRE, representative names and powers are personal/sensitive data. Keep them out of
  logs/traces; persist the **minimum** required; define retention in your compliance policy.
- **Convênio:** access is governed by a government convênio (REDESIM/VRE). Honor its terms; *who may use it
  and for what* is a business/legal decision.
- **Decision validity:** only **produção** carries real cadastral data; homologação is for wiring/tests.
- **Auditability:** record, per call, a correlation id, the product called, the environment, the
  SP-vs-national routing decision, and the outcome — **without** the CNPJ/NIRE/representative data.

---

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do instead |
|--------------|--------------|------------|
| Using JUCESP as the national onboarding gate | Non-SP companies appear "not found" | National source gates; JUCESP enriches |
| Failing a company on JUCESP `404` | Usually "not an SP company" | Fall back to the national source |
| Calling `jucesp-cnaes` with a CNPJ | Product is keyed by NIRE | Chain `jucesp-empresas-por-cnpj` first |
| Calling JUCESP without an SP-coverage check | Wasted paid transactions, false misses | Decide SP-vs-not from the national source first |
| Building a national flow on `jucesp-rfb` | National exposure unverified | Use the national source for RFB situação |
| Logging CNPJ/CPF/NIRE/representative names | LGPD exposure | Log correlation id + outcome only |
| Persisting or logging the OAuth token/Client Secret | Credential leak | In-memory cache; secret store |
| Letting a homologação response drive a real decision | Fake data in a real decision | Environment from config, stamped on audit |
| Assuming self-serve access or free usage | Blocked rollout / surprise cost | Plan for the convênio and per-transaction fees |
| Pinning paths/fields marked `(confirm)` as fact | Breaks on live portal | Verify against the portal/convênio docs |

---

## PRE-DONE CHECKLIST

- [ ] National source is the gate; JUCESP only enriches SP companies; miss → fallback, not failure.
- [ ] SP-coverage guard runs before every JUCESP call.
- [ ] `jucesp-cnaes` is only called with a NIRE obtained via the CNPJ→NIRE lookup.
- [ ] OAuth token cached in memory, refreshed on `401`; Client ID/Secret from a secret store.
- [ ] No CNPJ/CPF/NIRE/representative data in logs, traces or error messages.
- [ ] Environment (homolog|prod) from config and stamped on audit records.
- [ ] Timeout + jittered backoff on `429`/`5xx`; every `(confirm)` item verified or flagged.
- [ ] Convênio status and pricing implications communicated to the owner of the rollout.

---

## REFERENCES

- `references/api-reference.md` — the portal/auth model, the three products + the NIRE sibling lookup, field
  tables, the SP-coverage decision, and the (inferred) error table — with confirmed vs `(confirm)` clearly
  marked.
- `references/onboarding-integration.md` — the onboarding/signature wiring and the Go Hexagonal/Clean
  adapter blueprint (ports, OAuth token-cache client, NIRE chaining, SP-coverage guard, typed errors,
  tests).

**Official documentation (verify against these — partly JS-rendered / login-gated):**

- Portal de APIs Prodesp: https://api.prodesp.sp.gov.br/
- Cadastro de aplicação: https://api.prodesp.sp.gov.br/cadastro-de-aplicacao
- Catálogo JUCESP: https://api.prodesp.sp.gov.br/portaldeapis/category/cat%C3%A1logo-de-apis/apis-para-governo/jucesp
- Integrador estadual SP: https://integrador.sp.gov.br/
