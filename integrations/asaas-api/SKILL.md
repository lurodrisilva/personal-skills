---
name: asaas-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to the **Asaas
  API (v3)** — Brazilian payments / banking-as-a-service. Centers on the **boleto issuing flow**
  and its five calls in the order a safe adapter runs them: `GET /v3/payments?externalReference=`
  **first, always** (lookup-before-POST, the anti-orphan-boleto guard), then `GET /v3/customers?cpfCnpj=`
  + `POST /v3/customers` (dedupe by CPF/CNPJ, only when the payment lookup is empty), `POST /v3/payments`
  with `billingType=BOLETO`, and **`GET /v3/payments/{id}/identificationField`** (linha digitável +
  nossoNumero + barCode — the call that actually produces a payable boleto). Covers the wire
  contract: base `https://api.asaas.com/v3` (production) / `https://api-sandbox.asaas.com/v3`
  (sandbox), the **custom `access_token` request header** (NOT `Authorization: Bearer` — the single
  most common wrong guess), the **mandatory `User-Agent`** for accounts created after 2024-06-13, the
  environment-specific key prefixes (`hmlg` sandbox / `prod` production) and the `invalid_environment` error, the
  **empty-body-on-GET → 403** quirk, `value` as **reais decimal** (never centavos), the payment
  `status` enum and the `deleted` / restore soft-delete semantics, the paginated envelope
  (`hasMore` / `totalCount`, `limit` silently clamped to 100), and the rate/quota limits (25 000 req
  per 12 h per account, 50 concurrent GETs → 429; the per-endpoint limit is **not documented as a
  number** and no `RateLimit-*` header was observed on a 200 — backoff on 429 must be blind). Covers
  **webhooks**: `POST /v3/webhooks`, the mandatory complexity-validated `authToken` echoed back in the
  **`asaas-access-token`** header, 30+ `PAYMENT_*` events, 2xx-fast + async + idempotent-by-`event.id`,
  and the operational trap that **15 consecutive failures interrupt the queue** (manual reactivation)
  with **undelivered events discarded after 14 days**. Also documents the BaaS / sub-account, Pix,
  transfers, split, balance and anticipation surfaces. Triggers on phrases — "asaas", "asaas api",
  "boleto", "boleto do pagador", "linha digitável", "nosso número", "identificationField",
  "cobrança asaas", "emitir boleto", "boleto órfão", "webhook asaas", "asaas-access-token",
  "PAYMENT_RECEIVED", "PAYMENT_OVERDUE", "reconciliação asaas", "banking as a service", "baas",
  "subconta", "walletId", "split de cobrança", "pix asaas", "antecipação asaas". Emphasizes **never
  logging API keys or CPF/CNPJ; verifying `asaas-access-token` before trusting any webhook payload;
  never confusing sandbox with production; lookup-before-POST idempotency since Asaas has no
  Idempotency-Key header; and never doing network I/O inside a database transaction** — business and
  credit policy (who may be charged, fees, grace periods) is out of scope for this skill.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: asaas
  protocol: rest + webhooks
  pattern: outbound-adapter + async-worker
  region: brazil
---

# Asaas API — Integration Playbook

Asaas is a Brazilian payments and banking-as-a-service provider: boletos, Pix, cards, transfers,
split, sub-accounts. This skill is the *technical* contract for calling it safely from a backend
service — mainly the boleto issuing flow, plus the webhook reconciliation path and the wider surface.

The exhaustive endpoint/field catalog and the webhook event list live in `references/api-reference.md`.
A Go adapter blueprint (port, worker, lookup-before-POST, test matrix, webhook receiver, sub-account
model) lives in `references/go-integration.md`.

> **Scope note:** business rules (who may be charged, fee/split policy, grace periods, retention) are
> your product's decisions, not this skill's. This is the integration contract only.

> **Doc drift:** facts below were verified against `docs.asaas.com` (July 2026). Anything the live docs
> do not state is marked **not documented** rather than guessed — an unverified claim in a money path
> is worse than an absent one. Facts marked **observed** were measured against a real sandbox account
> rather than read from the docs. The API evolves: re-check before pinning.

---

## NON-NEGOTIABLES (flag any violation before anything else)

1. **The auth header is `access_token`, not `Authorization: Bearer`.** Asaas authenticates with a
   bespoke header: `access_token: <ASAAS_API_KEY>`. `Authorization: Bearer …` yields `401`. This is the
   single most common Asaas mistake — get it right everywhere.
2. **Send a `User-Agent`.** Asaas recommends it generally and makes it **mandatory for accounts
   created after 2024-06-13**. Format: `<app>/<version> (<extra>)`, e.g. `my-service/1.0.0 (Go; sandbox)`.
   Observed: Go's `net/http` writes `User-Agent: Go-http-client/1.1` when the header is unset and the
   sandbox accepted it, so a Go client without an explicit UA still got `200`. Setting it explicitly is
   still correct — it matches the doc and removes a dependency on an implicit stdlib default. The
   header only disappears from the wire under deliberate suppression.
3. **API keys never reach the repo, a log line, a trace, or a Helm values file.** They come from the
   environment / a secret store. Sandbox keys carry an `hmlg` environment marker in their prefix, production keys a `prod` marker;
   crossing a key with the wrong base URL returns **`invalid_environment`** — treat that as "you are
   pointed at the wrong world", never as a transient fault to retry.
4. **No network inside a database transaction.** Issue the boleto from a worker *after* the
   transaction that records the intent commits (outbox / pending-row pattern). Any patch that calls
   Asaas from inside a request-handler transaction is a defect regardless of how fast it looks.
5. **`value` is reais as a decimal, not centavos.** `value: 100.00` is R$100,00 — not one real. If your
   domain stores centavos, convert explicitly. Errors here are off-by-100 on real money. Never
   round-trip money through a float.
6. **Idempotency is yours — Asaas has no `Idempotency-Key` header.** `POST /v3/customers` and
   `POST /v3/payments` both happily create duplicates. The mandated pattern is **lookup-before-POST**:
   `GET /v3/customers?cpfCnpj=` before creating a customer, `GET /v3/payments?externalReference=`
   before creating a charge. `externalReference` is a correlation key, not an idempotency guarantee.
7. **On the lookup, any non-200 — including 404 — is an error and must propagate.** These are
   *listing* endpoints; a 404 there is a misconfiguration (a missing mock stub, a wrong base path),
   never a legitimate "not found". Observed: a legitimately empty lookup is **`200`** with
   `data: []`. Falling through to `POST /v3/payments` on a broken lookup defeats the whole
   anti-duplicate guard and issues a second live boleto.
8. **GET requests must have an empty body.** Asaas returns `403 Forbidden` when a `GET` carries a
   request body. Documented explicitly on `identificationField`, `finance/balance` and `pixQrCode`.
9. **The webhook `asaas-access-token` is verified before the payload is trusted — always.** You set
   `authToken` when registering the webhook (now **mandatory**, complexity-validated, auto-generated
   and shown once if you omit it); Asaas echoes it in the `asaas-access-token` header on every
   delivery. Constant-time compare, reject mismatches. An unverified webhook is an unauthenticated
   `POST` from the internet that mutates financial state.
10. **Webhook receivers answer 2xx fast and process async, idempotent by `event.id`.** Slow handlers
    trigger redelivery. **15 consecutive failures interrupt the queue** and it must be reactivated
    **manually**; undelivered events are **discarded after 14 days**. A webhook outage is therefore a
    silent, permanent data-loss event — alert on it.
11. **CPF/CNPJ, legal name, e-mail and phone never reach a log, trace or error.** LGPD. Log the Asaas
    resource **id** (`cus_…`, `pay_…`) and the event name — never the personal data behind it.
12. **Sandbox and production must be impossible to confuse.** `api-sandbox.asaas.com` moves no real
    money. Drive the host from config, never let a sandbox response advance a real financial state,
    and if you have an in-process `mock` mode, remember it is a third world that touches no host.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing or reviewing an Asaas HTTP client / outbound adapter | **Yes** |
| Debugging a boleto that is missing, orphaned or duplicated | **Yes** |
| Getting linha digitável / nosso número / código de barras | **Yes** — boleto flow step 4 |
| Building an Asaas webhook receiver / payment status reconciliation | **Yes** — Webhooks |
| Flipping an environment between mock, sandbox and production | **Yes** |
| Debugging `401` (wrong header), `403` (GET body), `429`, `invalid_environment` | **Yes** |
| Sub-accounts, Pix, transfers, split | **Yes** — see Extended surface and `references/api-reference.md` |
| Deciding fees, grace periods or who gets charged | **No** — product policy |
| Generic Go hexagonal structure unrelated to Asaas | **No** — use a Go architecture skill |
| E-signature, NF-e validation, credit bureaus | **No** — use the sibling vendor skills |
| A different payments provider (Stripe, Pagar.me, Iugu) | **No** — the pattern transfers, the wire contract does not |

---

## API FUNDAMENTALS

### Hosts, auth, headers

```
Production:  https://api.asaas.com/v3            key prefix marks `prod`
Sandbox:     https://api-sandbox.asaas.com/v3    key prefix marks `hmlg`   (no real money)

access_token: <ASAAS_API_KEY>      # auth header — NOT "Authorization: Bearer"
User-Agent:   <app>/<version> (…)  # mandatory for accounts created after 2024-06-13
Content-Type: application/json     # on writes only
Accept:       application/json
```

Mismatching a key prefix with the base URL returns **`invalid_environment`** — observed as HTTP
**401**, distinguishable from a generic bad-key 401 by that error code. Never retry; fix config.

```bash
# Boleto emission, end to end, against sandbox
curl -s "https://api-sandbox.asaas.com/v3/payments?externalReference=$CHARGE_ID&limit=10" \
  -H "access_token: $ASAAS_API_KEY" -H "User-Agent: my-service/1.0 (Go; sandbox)"
# → {"object":"list","hasMore":false,"totalCount":0,"limit":10,"offset":0,"data":[]}

curl -s -X POST https://api-sandbox.asaas.com/v3/payments \
  -H "access_token: $ASAAS_API_KEY" -H "Content-Type: application/json" \
  -d '{"customer":"cus_<id>","billingType":"BOLETO","value":1250.00,
       "dueDate":"2026-08-15","externalReference":"'"$CHARGE_ID"'"}'
# → {"object":"payment","id":"pay_…","status":"PENDING","deleted":false, …}

curl -s "https://api-sandbox.asaas.com/v3/payments/pay_…/identificationField" \
  -H "access_token: $ASAAS_API_KEY"
# → {"identificationField":"<linha digitavel>","nossoNumero":"6543","barCode":"<barcode>"}
```

### Rate & quota limits

| Limit | Value | On breach |
|-------|-------|-----------|
| Rate limit (per endpoint) | the doc states only that "certain endpoints have limits", **without a number** — `100` is the *example* value shown next to a header sample, not a documented limit. Do not code against it. | `429` |
| Quota (per account) | **25 000 requests / 12 h**, any endpoint; window starts at the first request | `429` |
| Concurrent `GET` | **50** | `429` |

Observed: the doc merely exemplifies `RateLimit-Limit` / `RateLimit-Remaining` / `RateLimit-Reset` and
is ambiguous about when they appear. A live `200` carried **no `RateLimit-*` header at all** — only
`x-asaas-cell-id` and CDN/proxy plumbing. **The backoff on a 429 has to be blind.** Code written to
"prefer `RateLimit-Reset`" computes a zero wait and retries immediately into a limit that just fired.
Retry only idempotent calls (GETs); a `POST /v3/payments` that timed out must go back through the
`GET …?externalReference=` lookup, never be blindly retried.

### Money, dates, pagination

- `value`: **reais decimal**. `dueDate`: `YYYY-MM-DD`.
- List envelope: `{ "object":"list", "hasMore":bool, "totalCount":int, "limit":int, "offset":int, "data":[…] }`.
- `limit` **clamps silently above 100** — observed: `limit=200` returns `200 OK` with `"limit":100`
  in the body, no error. A caller that requests 200 and trusts `hasMore` believes it saw everything.
  Paginate with `offset`.

---

## THE BOLETO FLOW (canonical)

| # | Call | Why |
|---|------|-----|
| 1 | `GET /v3/payments?externalReference={your_charge_id}&limit=10` | runs **first**, every time — lookup-before-POST guard against orphan boletos |
| 2 | `GET /v3/customers?cpfCnpj={cnpj}` | only when (1) comes back empty — Asaas does **not** dedupe customers |
| 3 | `POST /v3/customers` | only when (2) comes back empty |
| 4 | `POST /v3/payments` `billingType=BOLETO` `externalReference={your_charge_id}` | emits the charge |
| 5 | **`GET /v3/payments/{id}/identificationField`** | **linha digitável (47 digits) + nossoNumero + barCode (44 digits)** |

Step 5 is the one that produces the deliverable. `POST /v3/payments` alone gives you a payment id and
a `bankSlipUrl`; it does **not** give you the `identificationField` / `nossoNumero` a payer needs to
pay from an internet-banking field.

Because step 1 is the payment lookup, a `400`/`404` from a broken lookup surfaces as a *payment-get*
error, never a customer-get error. A runbook that says "check the customers call" on the first real
incident points at the wrong place.

1. **Look up the payment first — before anything else, every time.**
   - Use `limit=10`, not `limit=1`: **Asaas does not document whether deleted payments appear in this
     listing, nor their ordering.** With `limit=1` a single deleted row could mask a live one for the
     same `externalReference`, producing a second live boleto — exactly the defect the guard exists to
     prevent. `limit=10` is strictly safer at zero extra cost (one boleto per charge in practice).
   - **Skip rows with `deleted: true`** and reuse the first live one. `deleted` is a documented field on
     the payment object; it is set by `DELETE /v3/payments/{id}` and reverted by
     `POST /v3/payments/{id}/restore`. There is **no `CANCELLED` value in the payment `status` enum** —
     soft-delete *is* the cancellation, so `deleted` is the only cancel signal to test.
   - A live payment found here short-circuits the flow — steps 2 and 3 never run.
2. **Resolve the customer** only when (1) came back empty: `GET /v3/customers?cpfCnpj=`. Empty →
   `POST /v3/customers` (`name` = legal name, `cpfCnpj`).
3. **Create the payment**: `POST /v3/payments` with `customer`, `billingType: "BOLETO"`, `value`
   (reais decimal), `dueDate`, `externalReference` = your charge id.
4. **Fetch the identification field.** `GET /v3/payments/{id}/identificationField` →
   `{ identificationField, nossoNumero, barCode }`. The docs warn the linha digitável **changes
   whenever the charge is updated** — re-fetch after any mutation instead of trusting a cached value.
5. **Persist** `payment.id`, `nossoNumero` and `identificationField` against your charge record. Persist
   the payment id even when the rest of the emission fails — it is the correlation key for webhooks and
   reconciliation.

**Failure posture:** the worker retries on its next tick. Because step 1 runs first every time, a crash
between 3 and 4 is safe — the next tick finds the live payment and resumes at 4.

---

## PAYMENT LIFECYCLE

`status` enum: `PENDING`, `CONFIRMED` (paid, balance not yet credited), `RECEIVED` (balance credited),
`RECEIVED_IN_CASH`, `OVERDUE`, `REFUNDED`, `REFUND_REQUESTED`, `CHARGEBACK_REQUESTED`,
`CHARGEBACK_DISPUTE`, `AWAITING_CHARGEBACK_REVERSAL`. Typical boleto: `PENDING → CONFIRMED → RECEIVED`;
unpaid: `PENDING → OVERDUE`.

- **There is no `CANCELLED` status.** Cancelling is a soft delete (`DELETE /v3/payments/{id}`, sets
  `deleted: true`); only pending or overdue charges can be deleted — a received charge answers
  `400 invalid_action`. `POST /v3/payments/{id}/restore` reverts it and is **not idempotent**.
- **`netValue` < `value`.** Provider fees are already reflected in the payment object: never assume
  `netValue == value`, and never compute settlement from `value`. Read the current fee from the API
  (`GET /v3/myAccount/fees`), never from a document.

---

## WEBHOOKS & RECONCILIATION

Polling alone cannot give you timely payment status; the receiver is the primary trail.

**Register** — `POST /v3/webhooks` with `name`, `url`, `email`, `enabled`, `interrupted`, `apiVersion`,
`authToken`, `sendType`, `events[]`.

- `authToken` is **mandatory** (32–255 chars), complexity-validated: no numeric sequences, no 4
  repeated letters, and it **must not be an Asaas API key**. Omit it and Asaas auto-generates a strong
  token **shown once** in the response body — capture it into the secret store or lose it.
- `sendType`: `SEQUENTIALLY` (ordered, the safe default for financial state machines) or
  `NON_SEQUENTIALLY` (throughput, no ordering guarantee).
- `interrupted: true` reflects a paused queue — see below.

**Receive** — every delivery carries the header **`asaas-access-token: <authToken>`** and a body shaped
`{ id, event, dateCreated, account, payment }`.

```
1. constant-time compare asaas-access-token against the stored secret → 401 on mismatch
2. respond 2xx immediately (persist the raw event, do not process inline)
3. process async, idempotent by event.id
4. tolerate unknown events and unknown fields — Asaas adds both; keep a default branch
```

**Operational traps:**

- Non-2xx (or slow) responses trigger redelivery, and after **15 consecutive failures the queue is
  interrupted** and requires **manual reactivation** in the Asaas panel. Alert on `interrupted: true` —
  an unnoticed pause silently freezes every downstream status.
- Undelivered events are **discarded after 14 days**. A queue paused over a holiday is permanent data
  loss; the recovery path is polling `GET /v3/payments` to backfill, so keep that path implemented
  even if webhooks are the primary trail.

**Proving it end-to-end in sandbox** — `POST /v3/sandbox/payment/{id}/confirm` (sandbox only, empty
body, `id` in the path) confirms a pending payment without paying a real boleto. It is the only way to
trigger `PAYMENT_RECEIVED` against a live receiver in a test environment (observed: the route exists
and answers `404` to an unknown id, i.e. without side effects).

**Events that usually matter:** `PAYMENT_RECEIVED` (balance credited) and `PAYMENT_CONFIRMED` (paid,
balance not yet credited) → mark the charge paid; `PAYMENT_OVERDUE` → the **authoritative** overdue
signal (do not rely on a local due-date heuristic against a real boleto); `PAYMENT_DELETED` /
`PAYMENT_RESTORED` → boleto cancelled/restored; `PAYMENT_BANK_SLIP_CANCELLED`; `PAYMENT_REFUNDED`.
Full list in `references/api-reference.md`.

---

## ERRORS

| Status | Meaning | Typical cause |
|--------|---------|---------------|
| 400 | Bad request | validation — read the `errors[]` array |
| 401 | Unauthorized | wrong/missing key, or `Authorization: Bearer` instead of `access_token` |
| 403 | Forbidden | **body on a GET**, or the key lacks scope for the resource |
| 404 | Not found | wrong id — **on a *listing* endpoint this is a misconfiguration, not "empty"** |
| 429 | Too many requests | rate/quota/concurrency — back off blind, no `RateLimit-*` header to read |
| — | `invalid_environment` | sandbox key against prod host (or vice versa) — observed **401**; never retry, fix config |

**The error body is not always the `{ "errors": [...] }` envelope** (observed). A `404` on an unknown
resource (e.g. `identificationField` for an unknown payment id) comes back with an **empty body**; a
`403` from a body-on-GET comes back as **HTML from the CDN**, not JSON. A parser that unconditionally
unmarshals the error body into the envelope breaks on both — try the envelope, fall back to logging the
raw (truncated) body.

Envelope (when present): `{ "errors": [ { "code": "...", "description": "..." } ] }`. Log
`code` / `description` (no PII) and map back to the offending field.

---

## EXTENDED SURFACE (reference-only unless your product needs it)

| Surface | Endpoint | Notes |
|---------|----------|-------|
| Sub-accounts / BaaS white-label | `POST /v3/accounts` → `{ id, apiKey (once), accessToken (once), walletId }` | `webhooks[]` in the body requires an explicit `interrupted`; two distinct one-time secrets |
| Pix | `billingType: "PIX"`; `GET /v3/payments/{id}/pixQrCode` → base64 image + copia-e-cola + expiry | the dynamic QR stayed payable for a year past `dueDate` (observed) — enforcing expiry at due date is your rule, not the provider's |
| Transfers | `POST /v3/transfers` — `pixAddressKey` + `pixAddressKeyType` or `bankAccount` | no `Idempotency-Key`; `GET /v3/transfers` exists (observed, undocumented) incl. `?externalReference=`; cancel is `POST /{id}/cancel` |
| Balance | `GET /v3/finance/balance` (empty body!) | — |
| Anticipation | `POST /v3/anticipations` — anticipates **your own Asaas receivables** | not the same as any receivables-advance product you may sell — do not conflate in naming |
| Split | `split[]` on `POST /v3/payments`, by `walletId` | use only `fixedValue`: `percentualValue` is computed on `netValue`, not `value` (observed) |
| Card / PCI | `creditCard` / `creditCardToken` | prefer the token; never store a raw PAN |
| Boleto re-issue | re-fetch `identificationField`, or delete + recreate | — |

Treat each of these as a scope decision, not an implementation detail. Key hierarchy for sub-accounts:
the **root** key does account management only; each sub-account's own `apiKey` does everything
customer-scoped — crossing them is a tenant-isolation bug.

---

## INTEGRATING FROM A GO SERVICE (neutral shape)

Full blueprint in `references/go-integration.md`. The shape:

```
internal/application/<feature>/ports.go        BoletoIssuer / PaymentGateway (consumer-defined port)
internal/application/<feature>/emit_worker.go  EmitWorker (tick, outside any TX, lease-claimed rows)
internal/adapter/outbound/payments/mock.go     in-process, deterministic, zero network
internal/adapter/outbound/payments/asaas/      HTTP client — the only place that knows the headers and paths
internal/infrastructure/config/                mode = mock | sandbox | production, base_url, api_key, webhook_token
```

- **The port is consumer-defined.** Domain and application never import Asaas HTTP types.
- **The worker is the only place that talks HTTP.** Everything synchronous is DB-only: the request
  transaction writes a pending row, the worker claims it with a lease (`FOR UPDATE SKIP LOCKED`),
  calls the adapter, and writes the result with compare-and-set.
- **Retries:** GETs retry with jittered backoff; POSTs **never** retry (re-enter via the lookup).
- **Boot validation:** `sandbox` / `production` without `base_url` and `api_key` must fail to start.
- **Mode gates behaviour, not just plumbing.** A local overdue heuristic that is harmless against a mock
  boleto would mark a paying customer overdue against a real one; keep such jobs off until status
  reconciliation via webhook or polling exists.

---

## TESTING & MOCKS

- Three worlds: `mock` (in-process, zero network, deterministic), `sandbox` (real host, no real money),
  `production`. Wire a test environment to `sandbox` against a mock server (e.g. WireMock) for CI.
- A WireMock stub that **always** returns an empty list on `GET /payments?externalReference=` means the
  "live payment already exists" branch is never exercised end to end. Add a scenario returning a
  populated `data[]` (one live, one `deleted: true`) and assert no second `POST /payments` is issued.
- Test matrix to cover: header is `access_token` (never `Authorization`); no body on GET; customer exists
  → no `POST /customers`; live payment exists → no second POST; only-deleted row → POST is correct;
  lookup `404` → error propagates, no fallthrough POST; `125000` cents serialises as `1250.00`; `429`
  retries GET only; `User-Agent` present; webhook token mismatch → 401; `PAYMENT_RECEIVED` redelivery is
  a no-op.
- Webhook E2E: `POST /v3/sandbox/payment/{id}/confirm` against a reachable receiver.

---

## COMPLIANCE & PII (LGPD)

- CNPJ/CPF, legal name, e-mail and phone are personal or company data. Keep them out of logs and traces;
  store the minimum; define a retention policy in your own governance docs.
- Only **production** moves real money. `sandbox` is wiring; `mock` is not even a network call.
- Auditability: per emission, record the Asaas resource ids (`cus_…`, `pay_…`), the mode, the environment
  and the webhook event timeline — without the personal data.

---

## ANTI-PATTERNS

| Don't | Do instead |
|-------|------------|
| `Authorization: Bearer <key>` | `access_token: <key>` |
| `POST /v3/payments` without a prior lookup | `GET /v3/payments?externalReference=` first, skip `deleted: true` |
| Lookup with `limit=1` | `limit=10` and filter client-side |
| Treat a lookup `404` as "not found" and POST | propagate as error — it is a misconfiguration |
| Stop after `POST /v3/payments` | also `GET …/identificationField` for the linha digitável |
| Cache the linha digitável across charge updates | re-fetch after any mutation |
| Send `value` in centavos or via `float64` | reais decimal built from integer cents |
| Body on a GET | no body — `403` otherwise |
| Retry a timed-out `POST` | go back through the lookup |
| Wait for `RateLimit-Reset` on 429 | blind jittered backoff |
| Test `status == "CANCELLED"` | test `deleted == true` |
| Call Asaas inside a DB transaction | pending row + worker outside the TX |
| Trust a webhook without checking `asaas-access-token` | constant-time compare, 401 on mismatch |
| Process the webhook inline | persist raw event, 2xx, process async, idempotent by `event.id` |
| Ignore `interrupted: true` | alert; keep a polling backfill (14-day discard) |
| Retry `invalid_environment` | fix the key/host pairing |
| Log CPF/CNPJ, e-mail, phone | log `cus_…` / `pay_…` ids and event names |
| Percentage legs in `split[]` | `fixedValue` legs only |
| Use root key for customer-scoped calls | the sub-account's own key |

---

## PRE-DONE CHECKLIST

- [ ] Auth header is `access_token`; `User-Agent` set explicitly; no body on GETs
- [ ] Keys from a secret store; sandbox/production prefix matches host; `invalid_environment` is non-retryable
- [ ] Lookup-before-POST on payments (and customers); `limit=10`; `deleted: true` rows skipped; lookup non-200 propagates
- [ ] `identificationField` fetched and persisted with `payment.id`
- [ ] Money converted from integer cents to a reais decimal without floats
- [ ] No Asaas call inside a DB transaction; worker uses lease claim + compare-and-set
- [ ] GETs retry with jittered blind backoff; POSTs never retry
- [ ] Error parser tolerates empty and HTML bodies
- [ ] Webhook: token verified constant-time, 2xx fast, async, idempotent by `event.id`, unknown events tolerated
- [ ] Alerting on `interrupted: true`; polling backfill exists
- [ ] No PII or keys in logs/traces; resource ids only
- [ ] Mock server scenario with a populated lookup list exists

---

## REFERENCES

- `references/api-reference.md` — verified endpoint catalog (customers, payments, identificationField,
  delete/restore, Pix QR, webhooks, sub-accounts, transfers), the payment object + `status` enum, the
  list envelope, the full webhook event list and the error envelope.
- `references/go-integration.md` — Go adapter blueprint (port, worker with lease, HTTP client, retry
  policy, money conversion, test matrix), the webhook receiver blueprint and the sub-account model.

**Official documentation (re-check before pinning — the API evolves):**

- Comece por aqui: https://docs.asaas.com/reference/comece-por-aqui
- Autenticação (header + User-Agent + key prefixes): https://docs.asaas.com/docs/autenticação
- Limites da API: https://docs.asaas.com/reference/rate-e-quota-limit
- Criar nova cobrança: https://docs.asaas.com/reference/criar-nova-cobranca
- Obter linha digitável do boleto: https://docs.asaas.com/reference/obter-linha-digitavel-do-boleto
- Listar cobranças: https://docs.asaas.com/reference/listar-cobrancas
- Excluir / restaurar cobrança: https://docs.asaas.com/reference/excluir-cobranca ·
  https://docs.asaas.com/reference/restaurar-cobranca-removida
- Webhooks: https://docs.asaas.com/docs/sobre-os-webhooks ·
  https://docs.asaas.com/reference/criar-novo-webhook ·
  https://docs.asaas.com/docs/receba-eventos-do-asaas-no-seu-endpoint-de-webhook ·
  https://docs.asaas.com/docs/webhook-para-cobrancas
- Subcontas: https://docs.asaas.com/reference/criar-subconta
