# Asaas × Go — Adapter Blueprint

Companion to `SKILL.md`. Neutral package names; adapt to your layout. Three parts:

1. **§1–§4 — the boleto adapter.** Port, worker, HTTP client, test matrix.
2. **§5 — the webhook receiver.**
3. **§6 — the sub-account (BaaS) model**, reference only.

> Business policy (grace periods, fees, who gets charged, retention) is your product's decision. This
> file is the *technical* mechanism.

---

## 1. The port (consumer-defined)

The application layer declares the interface it needs; the adapter satisfies it. Domain and
application never import Asaas HTTP types.

```go
type BoletoRequest struct {
    ChargeID    string    // → payments.externalReference (correlation key)
    PayerCNPJ   string    // → customers lookup/creation
    PayerName   string    // → customer "name" (required by Asaas)
    AmountCents int64     // centavos — the adapter converts to reais decimal
    DueDate     time.Time // → dueDate YYYY-MM-DD
}

type Boleto struct {
    Provider       string // "mock" | "asaas"
    NossoNumero    string // ← identificationField response
    LinhaDigitavel string // ← identificationField response
    PaymentID      string // ← payment.id — the webhook's correlation key
}

type BoletoIssuer interface {
    Issue(ctx context.Context, req BoletoRequest) (Boleto, error)
}
```

**Why payer CNPJ/name can be empty at request time:** a snapshot row that carries only the payer's id
cannot fill them inside the originating transaction. Only the worker fills them, resolving through a
reader port immediately before the call.

**Wiring by mode:**

| `mode` | `BoletoIssuer` wired in the request path? | Where boleto fields are filled |
|---|---|---|
| `mock` | yes — in-process mock | inside the request transaction (zero I/O) |
| `sandbox` \| `production` | **nil** — the handler skips the call entirely | by the worker, outside any TX |

A nil issuer in the real modes is the enforcement mechanism for "no network in the TX" — structural, not
a convention. Do not "fix" it by wiring the HTTP client into the request handler.

Config keys (names illustrative): `integrations.asaas.mode` (`mock | sandbox | production`),
`base_url`, `api_key`, `webhook_token`, `timeout` (default 10 s), `emit_interval` (default 30 s).
`mode` is validated at boot: `sandbox|production` without `base_url` + `api_key` fails to start. Keep
the key and webhook token in a secret store, never in values files.

---

## 2. The worker

Tick = `emit_interval`. Per tick:

```
ClaimPendingEmission(limit, lease)     -- atomic lease claim, multi-replica safe
  UPDATE charges SET emission_claimed_at = now
  WHERE id IN (SELECT id FROM charges
               WHERE provider='asaas' AND boleto_nosso_numero IS NULL
                 AND (emission_claimed_at IS NULL OR emission_claimed_at < now-lease)
               ORDER BY created_at
               FOR UPDATE SKIP LOCKED LIMIT $n)
  RETURNING …
   ↓ per claimed row
PayerReader.Payer(payer_id) → { CNPJ, Name }
   ↓
BoletoIssuer.Issue(BoletoRequest)  → the 5 HTTP calls (§3)
   ↓
FillBoletoCAS(id, boleto)  -- compare-and-set, returns won bool
```

**Why the lease, not a plain `SELECT`:** without it two replicas list and then both emit the *same*
pending row — a duplicate live boleto. Back it with a partial index on the pending predicate.

**Why CAS on the write:** `FillBoletoCAS` returns `won bool` instead of silently no-op'ing, so a
concurrent fill is observable rather than invisible.

**Failure posture:** an error leaves the row unfilled; the lease expires and the next tick retries.
Because the HTTP flow starts with a lookup, a crash mid-emission is safe — the retry finds the live
payment and resumes. Persist `payment.id` even when later steps fail.

---

## 3. The HTTP client

The only place that knows the `access_token` header, the `/v3` paths and the wire DTOs.

```go
func (c *Client) Issue(ctx context.Context, req BoletoRequest) (Boleto, error) {
    // 1.   resolve payment:  GET /payments?externalReference=&limit=10 (skip deleted) — runs FIRST
    // 2-3. resolve customer: GET /customers?cpfCnpj= → POST /customers if empty (only if 1 is empty)
    // 4.                     POST /payments billingType=BOLETO if none live
    // 5.   GET /payments/{id}/identificationField
}
```

### Request helper — the header is what people get wrong

```go
func (c *Client) doOnce(ctx context.Context, method, path string, body []byte) (int, []byte, error) {
    var r io.Reader
    if body != nil && method != http.MethodGet { // NEVER a body on GET (Asaas 403)
        r = bytes.NewReader(body)
    }
    httpReq, err := http.NewRequestWithContext(ctx, method, c.baseURL+path, r)
    if err != nil { return 0, nil, err }
    httpReq.Header.Set("access_token", c.apiKey)   // NOT Authorization: Bearer
    httpReq.Header.Set("Accept", "application/json")
    httpReq.Header.Set("User-Agent", c.userAgent)  // my-service/<version> (Go; <mode>)
    if r != nil { httpReq.Header.Set("Content-Type", "application/json") }
    // ... c.httpc.Do(httpReq), read a length-limited body
}
```

Setting `User-Agent` explicitly is doc conformance. Observed: Go's `net/http` writes
`Go-http-client/1.1` when it is unset and a sandbox account accepted it, so a missing explicit UA is not
what breaks an integration — but do not depend on the implicit default.

### Retry policy

| Method | Retried? | Why |
|--------|----------|-----|
| `GET` | yes, backoff with jitter | idempotent by definition |
| `POST` | **never** | a retried `POST /payments` is a second live boleto |

On `429`, back off blind — a live `200` carries no `RateLimit-*` header, so there is nothing to read
`RateLimit-Reset` from.

### Error semantics on the lookups (do not soften)

**Any non-200 — including `404` — is an error and propagates.** These are *listing* endpoints; a 404
there means misconfiguration (a missing mock stub, a wrong base path), never "nothing found". Falling
through to `POST /payments` on a broken lookup would defeat the whole guard.

### Money conversion

`AmountCents int64` → `value` reais decimal via an explicit helper emitting a `json.RawMessage`.
**Never** through `float64` — `125000` cents must serialise as `1250.00`; a float round-trip is how you
ship an off-by-a-cent to a real payer.

---

## 4. Test matrix

| Case | Expect |
|------|--------|
| auth header is `access_token` | request carries `access_token`, never `Authorization` |
| `GET` with a body | client never attaches one (would be `403`) |
| customer exists (same cpfCnpj) | lookup hit, no `POST /customers` |
| customer absent | `POST /customers`, id reused downstream |
| live payment exists for `externalReference` | reused, **no second POST** — also exercise this end to end, not only in unit tests |
| listing returns only a `deleted: true` row | treated as absent → POST is correct |
| lookup returns `404` | error propagates, **no** fallthrough POST |
| `value: 125000` cents | serialised `1250.00` |
| `429` | jittered backoff on GET; POST never retried |
| `User-Agent` present | header set |
| webhook token verification | reject on mismatch |
| `PAYMENT_RECEIVED` → charge paid | idempotent by `event.id` |

Lesson: a mock-server stub that always returns an empty list on `GET /payments?externalReference=`
never exercises the "payment already exists" branch end to end. Add a scenario where the lookup returns
a populated `data[]` (one live, one `deleted: true`) and assert no second `POST /payments` is issued.

---

## 5. The webhook receiver

Without status reconciliation, any job that guesses "overdue" from a local due-date heuristic is unsafe
against real boletos (it would mark a paying customer overdue). Keep such a job gated to the mock mode
until the receiver (or a polling backfill) exists.

### Registration

`POST /v3/webhooks` with `url`, `email`, `enabled: true`, `apiVersion`, `sendType: "SEQUENTIALLY"`,
`events: ["PAYMENT_RECEIVED","PAYMENT_CONFIRMED","PAYMENT_OVERDUE","PAYMENT_DELETED","PAYMENT_RESTORED"]`
and an `authToken` of 32–255 chars. Complexity is validated (no numeric sequences, no 4 repeated
letters, must differ from the API key). Omit `authToken` and Asaas generates one, **returned once** —
capture it into the secret store in the same step or lose it.

### Handler

```
POST /webhooks/asaas           (inbound adapter, same posture as any signed callback)
  1. tok := r.Header.Get("asaas-access-token")
     subtle.ConstantTimeCompare([]byte(tok), []byte(secret)) != 1  → 401, nothing processed
  2. persist the raw event keyed by event.id (unique) → 2xx IMMEDIATELY
  3. async: ProcessAsaasEvent(event) — idempotent, correlated by
     charges.boleto_payment_id = event.payment.id
```

### Event → domain mapping

| Event | Action |
|-------|--------|
| `PAYMENT_RECEIVED`, `PAYMENT_CONFIRMED` | one compare-and-set "confirm payment" command (from the allowed prior states) — the same command any manual admin path drives |
| `PAYMENT_OVERDUE` | the **authoritative** overdue signal; replaces the mock-only heuristic |
| `PAYMENT_DELETED` / `PAYMENT_RESTORED` | boleto cancelled / restored |
| unknown | store, log at INFO, `2xx` — never 5xx an unknown event |

Reuse a single CAS command: it handles the on-time and late paths and reports `won bool`, so a
redelivered event is a no-op instead of a double write. Do not add a parallel write path.

### Operational requirements (not optional)

- **Alert on `interrupted: true`.** 15 consecutive failures pause the queue and it needs **manual**
  reactivation. Undelivered events are **discarded after 14 days** — a paused queue over a holiday is
  permanent, silent loss of payment confirmations.
- **Keep a polling backfill.** `GET /v3/payments?dateCreated[ge]=…` (or per stored payment id) is the
  only recovery path after a pause. Build it with the receiver, not after the first incident.
- **Never process inline.** Slow handling itself triggers redelivery and walks you toward the 15.

---

## 6. Sub-account (BaaS) model — reference only

If you operate your own single Asaas account, `POST /v3/accounts` is never called. If you build a
white-label model:

```
ROOT account ── root api key (secret store)
   │  POST /v3/accounts (root key) → { id, apiKey (ONCE), accessToken (ONCE), walletId }
   ├── sub-account A ── apiKey A (encrypted, keyed by sub-account id)
   │      customers / payments / transfers / finance/balance for A
   │      walletId A → split destination, account-to-account transfer target
   └── sub-account B ── …
```

- **Root key = account management only.** Customer-scoped operations use *that sub-account's* key.
  Crossing them is a tenant-isolation bug, and the adapter must take the scope explicitly rather than
  defaulting to root.
- **`apiKey` and `accessToken` are returned exactly once** and cannot be re-fetched. Persist both
  encrypted in the same transaction that records the sub-account; if persistence fails, fail the whole
  onboarding.
- Only a **PJ (CNPJ)** root may create sub-accounts; sandbox caps **20/day**; `incomeValue` is a
  regulatory requirement.
- **Not documented:** the sub-account KYC status enum and the account-status webhook event names.
  Confirm against the live docs before gating anything on them, and keep a `default` branch.

---

## 7. Gotchas (the short list)

- **`access_token` header, not `Authorization: Bearer`** — the #1 Asaas mistake.
- **`User-Agent` is mandatory** for accounts created after 2024-06-13 — set it explicitly.
- **GET must have an empty body** — else `403`.
- **`value` is reais decimal** — off-by-100 if you assume centavos.
- **No `Idempotency-Key` header exists** — lookup-before-POST is the only guard.
- **`404` on a listing endpoint is a misconfiguration**, not "empty".
- **There is no `CANCELLED` payment status** — soft `deleted` is the cancellation.
- **Never retry a `POST /payments`** — go back through the lookup.
- **No network inside a DB transaction** — a nil issuer in the request path enforces it; don't undo that.
- **Webhook queue pauses after 15 failures and drops events after 14 days** — alert on it.
