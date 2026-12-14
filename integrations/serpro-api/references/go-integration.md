# Serpro in an Onboarding Flow — Validation Flow + Go Adapter Blueprint

Companion to `SKILL.md`. How Consulta CNPJ and Datavalid become a **go / no-go** verdict in an
onboarding flow, and how to wire Serpro into a Go Hexagonal/Clean backend service.

> Onboarding/credit policy (which `situacao_cadastral` blocks, which CNAE sectors are allowed or
> vetoed, whether Datavalid facial is required, analysis SLAs) belongs to your compliance/risk
> owners. This file is the *technical* mechanism, not the policy.

---

## 1. Where Serpro plugs into an onboarding flow

| Step | What Serpro answers | Port | Tier / product |
|------|---------------------|------|----------------|
| Company onboarding | Is this company real and active? (cadastral gate) | **`RegistryValidator`** (replaces a mock) | Consulta CNPJ **Básica** (escalate to QSA/Empresa only if you need partners) |
| Legal representative | Is this person who they claim to be? | **PF-identity port** (`PFIdentityValidator`) | Datavalid (cadastral; facial/liveness when required) |
| Institutional entity onboarding | Is the entity's CNPJ real and active? | **`RegistryValidator`** | Consulta CNPJ **Básica** |
| Sector matching | The company's **CNAE** | reuses the `RegistryValidator` cadastral result | Consulta CNPJ **Básica** (`cnae_fiscal`) |

**The pivotal fact:** `RegistryValidator` is often a **mock** (for example behind WireMock) until the
real integration exists. **Serpro Consulta CNPJ is its real implementation.** Keep it distinct from a
`CreditBureau` port (Serasa/CenProt-style) — Serpro does **not** implement `CreditBureau`.

---

## 2. The validation flow (fail closed)

```
CNPJ (14) / CPF
   │  ① local validation (check digit, structure)           ─ reject junk, no API call
   ▼
② token: mint from key+secret if cache cold/expired        ─ Bearer, ~1h, shared
   ▼
③ Consulta CNPJ {tier}  (or Datavalid {recurso})            ─ pick cheapest tier that answers
   ▼
④ require 200 + expected fields                             ─ 4xx/5xx / missing field → fail closed
   ▼
⑤ map situacao_cadastral / CNAE / QSA (or PF match) → domain verdict per your policy
   ▼
⑥ persist verdict (idempotent, keyed by identifier+environment, with product/tier + timestamp)
```

**Verdict states:** `APPROVED` · `REJECTED` · `PENDING` (transient — gateway/base down → retry, never
APPROVED). Only **production** (not the trial mock host) may produce a real `APPROVED`.

---

## 3. Idempotency and safety

| Concern | Mechanism |
|---------|-----------|
| Junk CNPJ/CPF | local check-digit validation **before** any API call |
| Token churn | one cached token (~1h), shared by both products; refresh on `401` |
| Trial vs prod | `SERPRO_BASE_URL` drives the host; stamp the environment on every verdict; trial never approves |
| Over-billing | pick the cheapest Consulta CNPJ tier; cache/short-circuit a verdict already concluded |
| Re-validation | the use case persists a verdict keyed by `(identifier, environment)`; short-circuit a repeat |
| Fail closed | non-`200` / missing field → never APPROVED |
| PII in logs | never log CPF/CNPJ payloads, QSA, or biometric data — log status + internal id only |

---

## 4. Go Hexagonal/Clean adapter blueprint

Domain/application never import Serpro HTTP types.

### Ports (owned by application / domain)

```go
// internal/application/port/registry_validator.go
package port

type CNPJTier int

const (
	TierBasica CNPJTier = iota
	TierQSA
	TierEmpresa
)

// RegistryValidator is the onboarding port for company cadastral validation.
// Serpro Consulta CNPJ is its real implementation.
type RegistryValidator interface {
	ValidateCNPJ(ctx context.Context, cnpj domain.CNPJ, tier CNPJTier) (domain.CadastralResult, error)
}

// PFIdentityValidator is the port for person validation (Datavalid). Add it when PF validation is
// in scope; one serpro adapter can implement both ports.
type PFIdentityValidator interface {
	ValidatePF(ctx context.Context, in domain.PFIdentityCheck) (domain.PFIdentityResult, error)
}

// Compile-time conformance in the adapter package:
//   var _ port.RegistryValidator   = (*Client)(nil)
//   var _ port.PFIdentityValidator = (*Client)(nil)
```

`domain.CadastralResult` carries cadastral concepts only: `CNPJ`, `SituacaoCadastral`, `CNAE`
(principal + secondary), `NaturezaJuridica`, `Endereco`, `QSA []domain.Socio` (when the tier provides
it), `Environment`, `ConsultedAt`. No JSON tags, no provider types.

### Adapter (`internal/adapter/outbound/external/serpro`)

```
serpro/
  client.go        // *Client: base URL, http.Client w/ timeout, token source, both port impls
  token.go         // OAuth2: mint from key+secret (Basic), in-memory cache (~1h), refresh, retry-on-401
  cnpj.go          // GET consulta-cnpj-df-v2/{tier}/{cnpj} — Básica / QSA / Empresa
  datavalid.go     // POST datavalid/v4/... — PF cadastral / facial / liveness / digitais / CNH QR
  dto.go           // request/response DTOs (private) + mapping DTO <-> domain
  errors.go        // HTTP status -> typed errors (ErrUnauthorized, ErrRateLimited, ErrNotFound, ...)
  client_test.go   // httptest server: Bearer asserted, token refresh on 401, tier paths, 429 backoff
```

Token cache (sketch) — mint once, reuse, refresh on expiry/`401`:

```go
func (t *tokenSource) get(ctx context.Context) (string, error) {
	t.mu.RLock()
	if t.tok != "" && time.Until(t.exp) > t.skew {
		defer t.mu.RUnlock()
		return t.tok, nil
	}
	t.mu.RUnlock()
	t.mu.Lock()
	defer t.mu.Unlock()
	// double-check, then POST grant_type=client_credentials with
	//   Authorization: Basic base64(key:secret)
	// store tok + exp (now + expires_in - skew). One token, shared by cnpj.go and datavalid.go.
	return t.tok, nil
}
```

Request helper (sketch) — the header is the thing people get wrong:

```go
func (c *Client) do(ctx context.Context, method, path string, body any) (*http.Response, error) {
	tok, err := c.tokens.get(ctx)
	if err != nil {
		return nil, err
	}
	var r io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		r = bytes.NewReader(b)
	}
	req, _ := http.NewRequestWithContext(ctx, method, c.baseURL+path, r)
	req.Header.Set("Authorization", "Bearer "+tok) // Bearer a MINTED token, not key/secret
	req.Header.Set("Accept", "application/json")
	if r != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	resp, err := c.httpc.Do(req)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode == http.StatusUnauthorized { // token expired/revoked -> refresh + replay once
		resp.Body.Close()
		c.tokens.invalidate()
		return c.retryOnce(ctx, method, path, body)
	}
	return resp, nil
}
```

> **Never log** the token, the key/secret, or the cadastral/biometric payload — only the status and an
> internal reference id (LGPD).

### Config (env, Viper-bound)

```
SERPRO_BASE_URL          = https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-v2/   # trial: .../consulta-cnpj-df-trial/v2/
SERPRO_DATAVALID_URL     = https://gateway.apiserpro.serpro.gov.br/datavalid/v4/          # (confirm)
SERPRO_TOKEN_URL         = https://gateway.apiserpro.serpro.gov.br/token                  # confirmed (quick-start)
SERPRO_CONSUMER_KEY      = <secret>          # secret store, never repo
SERPRO_CONSUMER_SECRET   = <secret>          # secret store, never repo
SERPRO_ENVIRONMENT       = production        # production | trial (trial = mock data)
```

---

## 5. Test matrix (minimum)

| Case | Expect |
|------|--------|
| CNPJ with bad check digit | reject locally, **no** API call |
| first call, cache cold | token minted once (Basic key:secret), then `Authorization: Bearer <tok>` |
| API call carries auth | request asserts `Authorization: Bearer …`, **not** raw key/secret |
| token expired → `401` | cache invalidated, token re-minted, request replayed **once**, success |
| Consulta CNPJ Básica `200`, `situacao_cadastral` active | mapped to `CadastralResult`, verdict per policy |
| tier selection | Básica path hit for the gate; QSA/Empresa only when partners are needed |
| `404` (CNPJ not found) | `ErrNotFound`, verdict not APPROVED |
| `429` | jittered backoff, retried |
| `5xx` (base down) | verdict `PENDING`, never APPROVED |
| trial host response | never marks a production onboarding approved |
| same `(identifier, environment)` validated twice | second call short-circuits (idempotent) |
| Datavalid PF cadastral `200` | mapped to `PFIdentityResult`; payload never logged |
| any call | token / key-secret / CPF / CNPJ / biometrics absent from logs |

---

## 6. Gotchas

- **No bare API key** — mint a Bearer from the Consumer Key + Secret; `Bearer` with no minted token → `401`.
- **Cache the 1h token, refresh on `401`** — one token per request is wrong and may be throttled.
- **One credential, two products** — Consulta CNPJ and Datavalid share the same token.
- **Trial returns mock data** — never let a trial response advance a real onboarding decision.
- **Cheapest tier wins** — don't call Empresa when Básica answers the gate (pay-per-use).
- **Serpro is the real `RegistryValidator`** — and is **not** a `CreditBureau`.
- **Datavalid validates the PF, Consulta CNPJ the company** — don't conflate the two verdicts.
- **No webhook** — Serpro is request/response; the response + your persisted verdict are the reconciliation.
- **Fail closed** — any non-`200`/missing field is a non-approval, never a guess.
- **PII out of logs** — CPF/CNPJ/QSA/biometrics never logged; only status + internal id.
