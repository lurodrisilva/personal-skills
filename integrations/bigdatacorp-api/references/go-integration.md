# BigDataCorp — Onboarding Fit + Go Adapter Blueprint

Companion to `SKILL.md`. How BigDataCorp slots into an onboarding flow (cadastral / QSA gate) and how
to wire it into a Go Hexagonal/Clean backend service.

> Business policy (which dataset gates approval, what situação RFB approves a company, QSA/UBO
> requirements, score thresholds, retention) belongs to your compliance/risk owners. This file is the
> *technical* mechanism, not the policy.

## 1. Where BigDataCorp fits (aggregator, not the official source)

```
Onboarding (seller company / fund)
   │  needs: CNPJ cadastral + quadro societário (QSA)  [+ optional UBO / score]
   ▼
RegistryValidator port
   ├── Serpro Consulta CNPJ  → OFFICIAL RFB source (system of record)
   └── BigDataCorp           → AGGREGATOR: cheap, self-service alternative + enrichment
            • Dados Básicos   → cadastral gate          (R$ 0,02)
            • QSA dinâmico    → quadro societário (RFB) (R$ 0,09, sem teto)
            • Relacionamentos → UBO / beneficiário final (R$ 0,03)
```

**Rule of thumb:** BigDataCorp is the **low-cost gate + enrichment** layer. Where a step needs the
**authoritative** RFB answer, that is Serpro (the system of record) — the use case decides; the
adapter never pretends to be the official source.

## 2. Dataset selection per step (cost-aware)

| Step | Datasets to request | Why |
|------|---------------------|-----|
| Company CNPJ cadastral gate | Dados Básicos | cheap situação RFB / CNAE / endereço check |
| Quadro societário | QSA dinâmico | sócios + administradores (RFB real time) |
| Fund CNPJ + administração | Dados Básicos + QSA dinâmico | same gate for the fund |
| UBO / beneficiário final | Relacionamentos | rede societária beyond first-level QSA |
| Credit score (when the flow requires) | marketplace dataset | 3rd-party score — credit policy is a business decision |

**Cost reminder:** `nº de chamadas × nº de datasets por chamada`. Requesting Dados Básicos + QSA
dinâmico in one call bills both. Never default to "all datasets".

## 3. Safety and correctness

| Concern | Mechanism |
|---------|-----------|
| PII leak | never log CPF/CNPJ/razão social/QSA — log call id + dataset names only |
| Over-cost | request only the datasets the step needs; count datasets per call |
| Empty/partial data | map "no data" explicitly (CNPJ outside base → public fallback may be partial) |
| Aggregator vs official | record the source per lookup; escalate to Serpro where the rule requires authoritative RFB |
| Retries | lookups are read-only → safe to retry on `429`/`5xx`; no write-idempotency key needed |
| Secrets | both tokens from secret store; never in repo/logs |

## 4. Go Hexagonal/Clean adapter blueprint

Domain/application never import BigDataCorp HTTP types.

### Port (owned by application / domain)

```go
// internal/application/port/registry_validator.go
package port

type DatasetSet []string // explicit per call — cost = calls × len(datasets)

type RegistryValidator interface {
	LookupCompany(ctx context.Context, doc domain.Document, datasets DatasetSet) (domain.Company, error)
	LookupQSA(ctx context.Context, doc domain.Document) (domain.QSA, error)
	LookupRelations(ctx context.Context, doc domain.Document) (domain.Relations, error)
}

// Compile-time conformance in the adapter:
//   var _ port.RegistryValidator = (*Client)(nil)
```

> BigDataCorp implements the **existing** `RegistryValidator` / enrichment port — it is one possible
> backend (alongside a Serpro adapter and a mock). Do not invent a new bespoke gateway.

### Adapter (`internal/adapter/outbound/external/bigdatacorp`)

```
bigdatacorp/
  client.go        // *Client: base URL, http.Client w/ timeout, sets AccessToken + TokenId headers
  companies.go     // Dados Básicos + QSA dinâmico + Relacionamentos lookups
  dto.go           // request/response DTOs (private) + mapping DTO <-> domain
  errors.go        // status + error body -> typed errors (ErrUnauthorized, ErrNoData, ErrRateLimited)
  client_test.go   // httptest: asserts AccessToken + TokenId headers, dataset-count cost note,
                   //           empty-dataset mapping, 429 backoff, no PII logged
```

Request helper (sketch) — the **two** headers are the thing people get wrong:

```go
func (c *Client) do(ctx context.Context, datasets port.DatasetSet, body any) (*http.Response, error) {
	b, _ := json.Marshal(body)
	req, _ := http.NewRequestWithContext(ctx, http.MethodPost, c.baseURL+"/empresas", bytes.NewReader(b))
	req.Header.Set("AccessToken", c.accessToken) // header #1 — NOT Authorization: Bearer
	req.Header.Set("TokenId", c.tokenID)         // header #2 — both required
	req.Header.Set("Content-Type", "application/json")
	// cost = calls × len(datasets): observe it, never default to "all datasets"
	c.obs.RecordDatasetCount(len(datasets))
	return c.httpc.Do(req)
}
```

### Config (env)

| Env var | Purpose |
|---------|---------|
| `BIGDATACORP_BASE_URL` | API base (`https://plataforma.bigdatacorp.com.br`, confirm exact base/version) |
| `BIGDATACORP_ACCESS_TOKEN` | auth header `AccessToken` — secret store, never repo |
| `BIGDATACORP_TOKEN_ID` | auth header `TokenId` — secret store, never repo |

## 5. Test matrix (minimum)

| Case | Expect |
|------|--------|
| auth headers | request carries `AccessToken` **and** `TokenId`, not `Authorization` |
| someone uses `Authorization: Bearer` | guarded/rejected in test |
| single-dataset call | one dataset requested → cost note records 1 |
| multi-dataset call (Dados Básicos + QSA) | **dataset count = 2** asserted (cost = calls × datasets) |
| CNPJ outside internal base | "no data"/partial mapped explicitly, not a panic |
| empty dataset block | mapped to `ErrNoData` / empty domain value, not a crash |
| `429` | jittered backoff, retried (read-only → safe) |
| PII logging | CPF/CNPJ/QSA never appear in log/trace output |
| aggregator marker | lookup records source = BigDataCorp (aggregator), not "official" |

## 6. Gotchas

- **Two auth headers** (`AccessToken` + `TokenId`), not one, not `Bearer` — the #1 BigDataCorp mistake.
- **Cost = calls × datasets** — every dataset in a call is billed; never request "all".
- **Aggregator, not the official source** — Serpro is authoritative RFB; BigDataCorp is the cheap
  gate + enrichment. Escalate where the rule requires authoritative data.
- **~100% coverage, but defensive mapping** — public-source fallback may be empty/partial; map "no
  data" explicitly.
- **Never log CPF/CNPJ/QSA** — the QSA is named-individual PII.
- **Read-only lookups** — retries are safe; no write-idempotency key needed.
- **Free tier** — 500 consultas/mês em datasets internos before pay-as-you-use kicks in.
