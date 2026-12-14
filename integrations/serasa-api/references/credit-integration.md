# Credit Analysis — CreditBureau Port + Go Adapter Blueprint

Companion to `SKILL.md`. How a Serasa bureau call becomes a **domain credit signal** for the **credit
analysis of a seller/assignor (company)**, and how to wire Serasa into a Go Hexagonal/Clean service —
**paired with a second bureau adapter (e.g. a protest registry) behind the same port**.

> Credit policy (score cutoffs, which negativações disqualify, the fallback threshold, haircut, whether
> the bureau gates anything) belongs to your own policy documents. This file is the *technical*
> mechanism, not the policy. The bureau result informs the analysis; it is not a hard onboarding gate.

> Many wire details are **contract/login-gated** — see `api-reference.md`. The adapter shapes below are
> grounded in the **confirmed** auth model (usuário/senha, TLS 1.2+, REST-or-SOAP); the request/response
> field mapping is **(confirm)** and lives entirely inside the adapter, where it belongs.

---

## 1. One port, two adapters (get this boundary right)

```
application
  CreditBureau (port)  ◀── owned by the application, speaks domain credit
        ▲       ▲
        │       │
   serasa     second bureau        ← two adapters, same interface
  (this skill) (sibling skill)

  AnalyzeCredit (use case)
     1. report := serasa.AnalyzeCNPJ(cnpj)      ← Serasa FIRST
     2. if report.Clean && report.ScoreBand == Low {   ← clean-but-low-score
            report = merge(report, second.AnalyzeCNPJ(cnpj))   ← fallback
        }
     3. return verdict (the THRESHOLD is policy)
```

**Rule:** the **fallback decision is the use case's**, not the adapter's. `serasa/` knows only how to
ask Serasa and map the answer; it has no idea the second bureau exists. "Clean but low score → second
bureau" is business orchestration — it lives in `AnalyzeCredit`, and the *exact* score band / threshold
comes from policy configuration, not from a constant in the adapter.

---

## 2. Domain credit signal (no Serasa types)

```go
// internal/domain/credit.go  (illustrative)
type ScoreBand int            // Low | Medium | High — banding rule is policy

type CreditReport struct {
    Score            int            // 0–1000 (Serasa Score Positivo PJ)
    ScoreBand        ScoreBand
    Clean            bool           // no disqualifying negativação (policy decides "disqualifying")
    Negativacoes     []Negativacao  // dívidas, cheques, protestos, falências, ações
    RecommendedLimit Money          // "Serasa Recomenda" (typed Money value object, never float)
    Source           BureauSource   // Serasa | second bureau — for audit
    ConsultedAt      time.Time
}
```

No JSON/XML tags, no provider field names. The adapter maps Serasa's (REST or SOAP) payload into this;
the use case and domain never see a Serasa type.

---

## 3. Go Hexagonal/Clean adapter blueprint

Domain/application never import Serasa HTTP/SOAP types.

### Port (owned by application / domain)

```go
// internal/application/port/credit_bureau.go
package port

type CreditBureau interface {
    // One CNPJ in, one domain CreditReport out. Implemented by BOTH bureau adapters.
    AnalyzeCNPJ(ctx context.Context, cnpj domain.CNPJ) (domain.CreditReport, error)
}

// Compile-time conformance in each adapter:
//   var _ port.CreditBureau = (*Client)(nil)
```

### Adapter (`internal/adapter/outbound/external/serasa`)

```
serasa/
  client.go        // *Client: base URL, http.Client w/ TLS 1.2+ pin + timeout, CreditBureau impl
  score.go         // Consulta CNPJ + Score Positivo PJ / Score e Atributos calls
  dto.go           // request/response DTOs (private) + mapping DTO <-> domain.CreditReport
  errors.go        // status / SOAP fault -> typed errors (ErrUnauthorized, ErrTransient, ErrParse, ...)
  soap.go          // ONLY if a legacy SOAP product is required (B49C/IP20/CB27/28/PRP6/InfoMais)
  client_test.go   // httptest: usuário/senha auth asserted, TLS 1.2+ min, error mapping, NO PII logged
```

Request helper (sketch) — the load-bearing bits are the TLS pin and the credential handling:

```go
func newHTTPClient(timeout time.Duration) *http.Client {
    return &http.Client{
        Timeout: timeout,
        Transport: &http.Transport{
            TLSClientConfig: &tls.Config{MinVersion: tls.VersionTLS12}, // TLS 1.2+, never disable verify
        },
    }
}

func (c *Client) do(ctx context.Context, path string, body any) (*http.Response, error) {
    b, err := json.Marshal(body)                                 // (legacy: marshal SOAP envelope)
    if err != nil { return nil, err }
    req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.baseURL+path, bytes.NewReader(b))
    if err != nil { return nil, err }
    req.Header.Set("Content-Type", "application/json")           // legacy: text/xml + SOAPAction
    c.auth.apply(req)            // usuário/senha — (confirm exact mechanism); creds from secret store
    return c.httpc.Do(req)
}
```

- **Credentials** (`SERASA_USER` / `SERASA_PASSWORD`) come from the secret store via config; `c.auth`
  applies them. **Never** log or embed them. Exact mechanism (basic auth? token exchange? signed body?)
  is **(confirm)** — isolate it in one place so it is easy to correct.
- **TLS 1.2+** is pinned on the transport. Do not allow a downgrade; do not disable verification.
- **Map, don't leak.** `dto.go` turns the Serasa payload into `domain.CreditReport` with
  `Source: Serasa`. The use case never sees a DTO.
- **soap.go is conditional.** Only add it if a required product is legacy-SOAP-only; new work is REST.

### Use case (application) — owns the fallback

```
AnalyzeCredit(intent{cnpj, productPolicy}) -> Verdict
  1. report := serasa.AnalyzeCNPJ(cnpj)
        • auth/parse failure -> PENDING/error (fail closed, never "clean")
  2. if report.Clean && report.ScoreBand == policy.LowBand:       <- threshold from POLICY, not adapter
        second := secondBureau.AnalyzeCNPJ(cnpj)
        report = merge(report, second)
  3. decision := policy.Decide(report)    <- policy rules; the bureau is NOT a hard onboarding gate
  4. repo.SaveVerdict (idempotent, keyed by cnpj + analysis intent; no PII stored beyond the minimum)
  5. return decision (band/verdict only — never the raw score in logs)
```

The fallback thresholds and the final decision rule are **policy**. The use case wires the sequence; it
does not hardcode the cutoffs.

### Config (env)

```
SERASA_BASE_URL  = <homologação or produção base URL>      # drive env from config; homolog != prod
SERASA_USER      = <secret>                                 # secret store, never repo
SERASA_PASSWORD  = <secret>                                 # secret store, never repo
# TLS 1.2+ is pinned in code, not config. The second bureau has its own env vars (sibling skill).
```

---

## 4. Test matrix (minimum)

| Case | Expect |
|------|--------|
| auth uses usuário/senha from secret store | request carries the configured credentials; **never** logged |
| TLS minimum version | transport pins TLS 1.2+; a < 1.2 server is refused |
| valid Consulta CNPJ + score | maps to `domain.CreditReport` (`Source: Serasa`), no DTO leaks out |
| score 0–1000 banding | mapped to `ScoreBand` per the policy-driven rule, not a magic constant in the adapter |
| auth failure (bad usuário/senha) | `ErrUnauthorized`; use case yields PENDING/error, **never** "clean" |
| timeout / 5xx | `ErrTransient`; jittered backoff; use case decides fallback vs PENDING |
| unparseable response | `ErrParse`; fail closed; correlation id logged, **payload not logged** |
| **clean but low score** | use case calls the **second bureau** adapter — asserted at the **use-case** test, NOT in `serasa/` |
| Serasa unavailable, second bureau OK | use case still produces a verdict per policy (fail-closed where required) |
| homologação response | never advances a real (produção) credit decision |
| PII in logs | scan asserts no CPF/CNPJ, no score, no QSA name, no bureau payload in any log line |
| bureau result is negative | does **not** by itself block onboarding — decision is policy |

---

## 5. Gotchas

- **One port, two adapters** — both bureaus implement `CreditBureau`; keep them ignorant of each other.
- **Fallback is the use case** — "Serasa first, then the second bureau if clean-but-low" never lives in
  `serasa/`.
- **Thresholds are policy** — no score cutoffs hardcoded in the adapter or the use case.
- **TLS 1.2+ pinned, creds from the secret store** — never disable verify, never log usuário/senha.
- **Never log PII** — CPF/CNPJ, score, QSA, negativação detail stay out of logs/traces; band + id only.
- **Fail closed** — auth/timeout/parse failure is PENDING/error, never a fabricated "clean."
- **Bureau is not a gate** — the result informs the analysis; it does not block onboarding by itself.
- **REST for new work** — only touch SOAP (`soap.go`) if a required product is legacy-only.
- **Mock first, real later** — a mock behind the port is the contract for unmocking; do not assume the
  real wire shape from the mock.
- **(confirm) the wire** — REST paths, field schemas, and the exact auth mechanism are contract-gated;
  isolate them so a correction is a one-file change.
