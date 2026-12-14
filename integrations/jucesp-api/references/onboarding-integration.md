# JUCESP / Prodesp — Onboarding Wiring + Go Adapter Blueprint

Companion to `SKILL.md`. How JUCESP enrichment plugs into onboarding and signature flows and how to wire
it into a Go Hexagonal/Clean service.

> Business policy (when JUCESP is required, who must be enriched, retention) is a product/compliance
> decision outside this skill. This file is the *technical* mechanism. Wire-level paths/fields are partly
> `(confirm)` — see `references/api-reference.md`.

---

## 1. JUCESP is enrichment, layered on a national source (get this right)

```
                      ┌──────────────────────────────────────────────────────────┐
  onboarding intent ──▶ national source (national CNPJ lookup)  ── PRIMARY GATE   │
  (CNPJ)              │   → situação RFB (national) + QSA + Junta/UF              │
                      └───────────────┬──────────────────────────────────────────┘
                                      │ Junta/UF
                          ┌───────────┴───────────┐
                          │ SP?                    │
                  yes ────┤                        ├──── no ──▶ stop: national source only (no JUCESP)
                          ▼
            JUCESP enrichment (SP-only, high trust)
              • jucesp-rfb           situação RFB        (confirm national exposure)
              • jucesp-empresas-por-cnpj  CNPJ → NIRE
              • jucesp-cnaes (NIRE)  CNAEs principal+sec
              • cdesp-empresas       representantes e poderes  ◀── used at signature
```

**Rule:** the **national source is the gate**; JUCESP adds high-trust SP data on top. A JUCESP miss reduces
enrichment, it never invalidates the company. The adapter/use case decides SP-vs-not **before** calling
JUCESP.

---

## 2. Flow wiring

| Flow | JUCESP role | Product(s) |
|------|-------------|-----------|
| **Seller / assignor onboarding** | SP cadastral enrichment (situação RFB, CNAE); the national CNPJ check remains the real gate | `jucesp-rfb`, `jucesp-empresas-por-cnpj`→`jucesp-cnaes` |
| **Institutional investor onboarding** | SP cadastral enrichment when the company is SP-registered | same as above |
| **Assignment / contract signature** | **validate the representative's powers** — confirm the signatory has powers per the Junta record before activating the signature envelope | **`cdesp-empresas`** |

> **Open question to settle before wiring a real flow:** where the powers validation is performed today
> (onboarding vs signature step) — it decides where this adapter is called.

---

## 3. Safety & resilience

| Concern | Mechanism |
|---------|-----------|
| Company not SP-registered | SP-coverage guard from national source → skip JUCESP, fall back |
| `404` on cdesp/cnaes | treat as "not SP" → fall back, NOT a hard failure |
| `jucesp-cnaes` needs NIRE | chain `jucesp-empresas-por-cnpj` (CNPJ→NIRE) first |
| Token expiry | client_credentials token cached in memory, refreshed on `401` |
| PII (CNPJ/CPF/NIRE/representantes) | never logged/persisted beyond need; log decision + correlation id |
| homolog vs prod | environment from config, stamped on every audit record |
| Rate/quota (per-transaction billing) | jittered backoff on `429`/`5xx`; per-request timeout |

---

## 4. Go Hexagonal/Clean adapter blueprint

Domain/application never import Prodesp HTTP/JSON types.

### Ports (owned by application / domain)

```go
// internal/application/port/jucesp.go
package port

type Coverage struct {            // decided from the national source BEFORE calling JUCESP
    IsSP bool
    UF   string                   // Junta/UF of registration
}

// Enrichment: situação RFB + CNAEs for an SP company (advisory).
type RegistryEnrichment interface {
    SituacaoRFB(ctx context.Context, cnpj domain.CNPJ) (domain.Situacao, error)        // jucesp-rfb (confirm)
    CNAEs(ctx context.Context, cnpj domain.CNPJ) (domain.CNAEs, error)                 // chains CNPJ→NIRE→cnaes
}

// RepresentativePowers: who may sign, with what powers (SP-only). Used at the signature step.
type RepresentativePowers interface {
    Powers(ctx context.Context, cnpj domain.CNPJ) ([]domain.Representante, error)       // cdesp-empresas (confirm)
}

// Compile-time conformance in the adapter:
//   var _ port.RegistryEnrichment   = (*Client)(nil)
//   var _ port.RepresentativePowers = (*Client)(nil)
```

The use case owns the **SP-coverage guard**: it reads `Coverage` from the national-source adapter and only
calls these ports when `IsSP`, otherwise it falls back to the national source.

### Adapter (`internal/adapter/outbound/external/jucesp`)

```
jucesp/
  client.go        // *Client: base URL, http.Client w/ timeout, IDP.SP OAuth token cache, port impls
  empresas.go      // CNPJ→NIRE (jucesp-empresas-por-cnpj) → CNAEs (jucesp-cnaes); rfb; cdesp powers
  dto.go           // request/response DTOs (private) + mapping DTO ↔ domain
  errors.go        // status + body → typed errors (ErrNotSP/404, ErrUnauthorized, ErrRateLimited, ...)
  client_test.go   // httptest: client_credentials asserted, NIRE chaining, SP-coverage guard / 404 fallback,
                   //           token refresh on 401, 429 backoff, no-PII-in-logs
```

OAuth token cache + request helper (sketch) — the chaining and the bearer are the things people get wrong:

```go
func (c *Client) token(ctx context.Context) (string, error) {
    if c.cached.valid() { return c.cached.access, nil }     // in-memory only, never persisted/logged
    // POST client_credentials to IDP.SP (PRODESP_CLIENT_ID / PRODESP_CLIENT_SECRET)  (confirm token URL)
    tok, err := c.mintIDP(ctx)
    if err != nil { return "", err }
    c.cached = tok
    return tok.access, nil
}

func (c *Client) get(ctx context.Context, path string, q url.Values) (*http.Response, error) {
    access, err := c.token(ctx)
    if err != nil { return nil, err }
    req, _ := http.NewRequestWithContext(ctx, http.MethodGet, c.baseURL+path+"?"+q.Encode(), nil)
    req.Header.Set("Authorization", "Bearer "+access)        // (confirm header)
    return c.httpc.Do(req)
}

// CNAEs MUST chain CNPJ→NIRE first — there is no CNPJ entry point to jucesp-cnaes.
func (c *Client) CNAEs(ctx context.Context, cnpj domain.CNPJ) (domain.CNAEs, error) {
    nire, err := c.nireByCNPJ(ctx, cnpj)                     // jucesp-empresas-por-cnpj (confirm)
    if err != nil { return domain.CNAEs{}, err }             // 404 → ErrNotSP → caller falls back
    return c.cnaesByNIRE(ctx, nire)                          // jucesp-cnaes (confirm)
}
```

### Config (env)

```
PRODESP_BASE_URL    = https://api.prodesp.sp.gov.br            # confirm per-product paths
PRODESP_TOKEN_URL   = https://idp.sp.gov.br/oauth/token        # (confirm exact URL)
PRODESP_CLIENT_ID   = <client id>                              # secret store, never repo
PRODESP_CLIENT_SECRET = <secret token>                         # secret store, never repo
PRODESP_ENV         = homolog                                  # homolog | prod
```

---

## 5. Test matrix (minimum)

| Case | Expect |
|------|--------|
| auth uses `client_credentials` | request to IDP.SP carries `grant_type=client_credentials` + client id/secret |
| token cached | second call reuses cached token, no second IDP round-trip |
| token expired / `401` | token refreshed once, request retried |
| CNAEs for a CNPJ | NIRE chaining: `jucesp-empresas-por-cnpj` called, then `jucesp-cnaes` with that NIRE |
| `jucesp-cnaes` called with a CNPJ | never happens — only NIRE; guarded in the adapter |
| company **not SP-registered** | SP-coverage guard skips JUCESP; national source used |
| `404` on cdesp/cnaes | mapped to `ErrNotSP` → caller falls back, no hard failure |
| `cdesp-empresas` powers | representantes mapped to domain; signatory match decided by the caller |
| `429` | jittered backoff, retried |
| logging | no CNPJ/CPF/NIRE/representante names in any log/trace; only correlation id + outcome |
| homolog vs prod | environment from config stamped on the audit record |

---

## 6. Gotchas

- **JUCESP is SP-only enrichment, not the national gate** — a miss ≠ an invalid company; fall back.
- **`jucesp-cnaes` is keyed by NIRE** — chain `jucesp-empresas-por-cnpj` (CNPJ→NIRE) first. #1 mistake.
- **`404` usually means "not an SP company"** — fall back to the national source, don't fail onboarding.
- **Access is convênio-gated** — registration alone is not produção; governo-a-governo is the primary case.
- **Pricing is not public / per transaction** — not necessarily free; matters for capacity & unit economics.
- **`jucesp-rfb` national exposure is unverified** — use the national source for non-SP RFB situação.
- **Credentials + token never in repo/logs** — Client ID/Secret from secret store; token in memory only.
- **PII discipline** — CNPJ/CPF/NIRE/representantes never logged/persisted beyond need (LGPD).
- **homolog ≠ prod** — never let a homologação response advance a real cadastral/credit decision.
