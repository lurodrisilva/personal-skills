# CenProt Credit Integration — `CreditBureau` Port + Go Adapter Blueprint

Companion to `SKILL.md`. Where the CenProt consulta sits in the `CreditBureau` port, and how to wire
Direct Data into a Go Hexagonal/Clean service.

> Risk policy (what score is "low", the bureau-fallback *thresholds*, whether a protest disqualifies a
> seller or a payer, caching/retention) belongs to your own policy documents. This file is the
> *technical* mechanism, not the policy.

---

## 1. Where CenProt sits in the `CreditBureau` port

```
application: AnalyzeCredit (use case)
   │  business rule (NOT in the adapter):
   │  "query the credit bureau first; if clean but score low, query the protest registry"
   │
   ▼ port.CreditBureau
   ├── Bureau half   → serasa-api adapter          (sibling skill — not this one)
   └── CenProt half  → cenprot adapter (this one)   → Direct Data GET /api/ProtestosOnline
```

**Rule:** the **fallback decision is a use-case concern**. The CenProt adapter answers exactly one
question — "does this CPF/CNPJ have protests, and what are they?" — and returns a structured signal.
*Whether* and *when* to call it (bureau-first, only-if-low-score) is the use case applying the policy
thresholds. Never encode the ordering or any approval threshold in the adapter.

During development the whole `CreditBureau` port may be a **mock** (e.g. WireMock). This blueprint is
what the real CenProt adapter must honour when the mock is replaced.

---

## 2. PII & cost safety

| Concern | Mechanism |
|---------|-----------|
| CPF/CNPJ + protest detail are PII | never log/trace them; log an internal request id + outcome shape only |
| Token is a credential | env only (`DIRECTD_TOKEN`), secret store; never repo/log/values file |
| Pay-per-use, price not published | every call billable; cache per policy; never blind-retry |
| Clean != unknown | a "no protests" result is valid; an empty/partial payload is "unknown" |
| Async hang | bound the wait; never block forever on an async result |
| Decision boundary | adapter returns a signal; the verdict is the use case + policy |

---

## 3. Go Hexagonal/Clean adapter blueprint

Domain/application never import Direct Data HTTP types.

### Port (owned by application / domain)

```go
// internal/application/port/credit_bureau.go
package port

// CreditBureau is the credit-analysis port. The bureau-first fallback decision
// lives in the use case, NOT in any adapter.
type CreditBureau interface {
    // ConsultarProtestos returns the protest signal for a document (protest-registry half).
    ConsultarProtestos(ctx context.Context, in domain.ConsultaProtesto) (domain.ProtestoResult, error)
    // (the bureau half — score/situation — is implemented by the serasa-api adapter)
}

// Compile-time conformance in the adapter:
//   var _ port.CreditBureau = (*Client)(nil)
```

```go
// domain side (no Direct Data types here)
type ConsultaProtesto struct { Documento domain.Documento }   // CPF/CNPJ value object

type ProtestoResult struct {
    TemProtesto bool
    Quantidade  int
    ValorTotal  domain.Money              // reais decimal value object, never float
    Detalhes    []ProtestoDetalhe         // per-estado/cartório
    Conhecido   bool                      // false => "unknown" (empty/partial payload)
}
```

### Adapter (`internal/adapter/outbound/external/cenprot`)

```
cenprot/
  client.go        // *Client: DIRECTD_BASE_URL, Token, http.Client w/ timeout, CreditBureau impl
  protestos.go     // GET /api/ProtestosOnline — sync + async call shapes
  dto.go           // request/response DTOs (private) + mapping DTO <-> domain
  errors.go        // status/payload -> typed errors (ErrUnauthorized, ErrUnavailable, ErrAsyncPending...)
  client_test.go   // httptest: Token auth asserted, sync path, async submit/collect path,
                   //           clean result, empty=unknown, no-PII-in-logs
```

Request helper (sketch) — Token auth + never log the document:

```go
func (c *Client) consultar(ctx context.Context, doc string, async bool) (*http.Response, error) {
    q := url.Values{}
    q.Set("CPFCNPJ", doc)          // PII — must never be logged
    q.Set("TOKEN", c.token)        // credential — must never be logged
    if async { q.Set("modo", "assincrono") } // confirm exact param against Direct Data docs
    u := c.baseURL + "/api/ProtestosOnline?" + q.Encode()

    req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil) // no body on GET
    if err != nil { return nil, err }
    req.Header.Set("User-Agent", c.userAgent)
    // NOTE: log an internal request id + outcome shape only — never u, doc, or token.
    return c.httpc.Do(req)
}
```

Because the Token travels in the query string, also make sure `*url.Error` values returned by
`http.Client.Do` are not logged as-is — they embed the full URL. Wrap or strip them before logging.

### Config (env)

```
DIRECTD_BASE_URL = https://apiv3.directd.com.br
DIRECTD_TOKEN    = <Direct Data token>     # secret store, never repo
# sync/async mode toggle (per-call or config-default) — confirm exact param vs Direct Data docs
```

| Env | Purpose | Source |
|-----|---------|--------|
| `DIRECTD_BASE_URL` | Direct Data host | config |
| `DIRECTD_TOKEN` | consulta credential | **secret store** (never repo/log) |
| (mode) | sync vs async call shape | config / per-call |

---

## 4. Test matrix (minimum)

| Case | Expect |
|------|--------|
| Token auth | request carries the Token (param/header per docs); missing Token -> auth error |
| sync consulta with protests | `ProtestoResult{TemProtesto:true, Quantidade>0, ValorTotal, Detalhes}` |
| sync consulta, clean | `TemProtesto:false`, `Conhecido:true` — not an error |
| async submit/collect | submit returns a handle; collect resolves the result; bounded wait |
| empty/partial payload | `Conhecido:false` ("unknown"), not assumed clean |
| CPF/CNPJ never logged | assert no test log line contains the document or the Token |
| money mapping | `valorTotal` mapped to a Money value object (reais decimal), not float / not centavos |
| upstream error | typed error surfaced; no PII in the error; `default` branch kept |
| fallback ordering | **not** in this adapter — assert the adapter has no bureau dependency |

---

## 5. Gotchas

- **The fallback (bureau -> CenProt) is use-case logic, not the adapter's** — the adapter only consults.
- **Token is a credential** — `DIRECTD_TOKEN` from the secret store; never repo/log/trace.
- **Never log CPF/CNPJ or protest detail** — log an internal id + outcome shape.
- **Pay-per-use, price not published** — every call billable; cache per policy; never blind-retry.
- **Clean != unknown** — a "no protests" result is valid; an empty/partial payload is "unknown".
- **Sync vs async are different shapes** — pick deliberately; bound the async wait.
- **Prefer the homologated source** — Direct Data, not a non-homologated reseller, for auditability.
- **It is a signal, not a verdict** — the credit decision is the use case + the risk policy.
