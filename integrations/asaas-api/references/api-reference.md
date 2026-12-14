# Asaas API — Reference (v3)

Companion to `SKILL.md`. Endpoint catalog, field tables, webhook events, and the error envelope.

Facts here were verified against `docs.asaas.com` (July 2026). Anything the live docs do not state is
marked **not documented** instead of being guessed — in a money path, an absent fact is safer than an
invented one. Facts marked **observed** were measured against a real sandbox account. Re-verify before
pinning a production integration; the API evolves.

Endpoints the boleto flow calls are marked **[boleto flow]**. Everything else is reference-only.

---

## 1. Hosts, auth, headers

| | Value |
|--|--|
| Production | `https://api.asaas.com/v3` — key prefix marks `prod` |
| Sandbox | `https://api-sandbox.asaas.com/v3` — key prefix marks `hmlg` (no real money) |
| Auth header | **`access_token: <ASAAS_API_KEY>`** — NOT `Authorization: Bearer` |
| `User-Agent` | recommended always; **mandatory for accounts created after 2024-06-13**. Format `<app>/<version> (<extra>)` |
| Content type | `application/json` (writes only) |
| GET body | **must be empty** — a body on GET returns `403` |
| Money | `value` is **reais decimal** (`100.00` = R$100,00), never centavos |
| Dates | `YYYY-MM-DD` |
| Wrong-env key | returns **`invalid_environment`** — configuration error, never retry |

Keys must never appear in source, front-end, logs or deployment values files.

### Pagination envelope

```jsonc
{ "object": "list", "hasMore": false, "totalCount": 3, "limit": 10, "offset": 0, "data": [ /* … */ ] }
```

`limit` **clamps silently above 100** — observed: `limit=200` returns `200 OK` with `"limit":100`, no
error. Paginate with `offset`.

### Rate & quota limits

| Limit | Value | Breach |
|-------|-------|--------|
| Rate limit, per endpoint | doc says only that "certain endpoints have limits", **without a number** — `100` is the *example* value shown next to a header sample, not a documented limit | `429` |
| Quota, per account | 25 000 requests / 12 h (any endpoint; window opens on the first request) | `429` |
| Concurrent `GET` | 50 | `429` |

Observed: a live `200` carries **no `RateLimit-*` header at all** — the doc's `RateLimit-Limit` /
`RateLimit-Remaining` / `RateLimit-Reset` are an example, not a guarantee. The backoff on a `429` has
to be blind. **Not documented:** a separate concurrency limit for non-GET methods.

---

## 2. Customers **[boleto flow]**

### `GET /v3/customers` — list / dedupe lookup

Query params: `offset`, `limit` (max 100), `name`, `email`, **`cpfCnpj`**, `groupName`,
`externalReference`.

```bash
GET /v3/customers?cpfCnpj=<cnpj-digits-only>
```

Asaas **allows duplicate customers** — it does not dedupe for you. Always look up before creating.

### `POST /v3/customers` — create

```jsonc
{ "name": "Example Company LTDA", "cpfCnpj": "<cnpj-digits-only>",
  "email": "billing@example.com", "mobilePhone": "<phone>",
  "externalReference": "<your-customer-id>" }
```

Returns the customer object with `id` (`cus_…`). Delete/restore endpoints exist
(`DELETE /v3/customers/{id}`, `POST /v3/customers/{id}/restore`).
**Not documented** on the list page: whether the customer object carries a `deleted` field.

---

## 3. Payments (cobranças) — "everything is a charge"

### `POST /v3/payments` — create **[boleto flow]**

| Field | Req | Notes |
|-------|-----|-------|
| `customer` | yes | customer id (`cus_…`) |
| `billingType` | yes | `UNDEFINED` \| `BOLETO` \| `CREDIT_CARD` \| `PIX` |
| `value` | yes | **reais decimal**; single charge only |
| `dueDate` | yes | `YYYY-MM-DD` |
| `description` | no | free text, max 500 chars |
| `externalReference` | no | your correlation key — send your own charge id; always a *reinforcement*, the real match key is the persisted `payment.id` |
| `daysAfterDueDateToRegistrationCancellation` | no | days after due date to cancel the boleto registration |
| `installmentCount` / `installmentValue` / `totalValue` | no | 2+ installments (omit `value`) |
| `discount` / `interest` / `fine` | no | objects; omit to keep account defaults |
| `postalService` | no | bool — physical delivery of the boleto |
| `split` | no | `[{ "walletId": …, "fixedValue"\|"percentualValue": … }]` — observed: `percentualValue` is computed on **`netValue`** (after the provider fee), not on `value` (33.33% of 100.01 with a 0.99 fee gave 33.00, not 33.33); `fixedValue` is exact and the orphan cent stays with the issuer — **use only `fixedValue`**. Cross-tree works: a sub-account can split to the root wallet and to another sub-account's wallet |
| `callback` | no | post-payment redirect |
| `creditCard` / `creditCardToken` | no | card — prefer the token, never raw PAN |
| `pixAutomaticAuthorizationId` | no | Pix automático |

**There is no `Idempotency-Key` header.** `externalReference` is a correlation field, not an
idempotency guarantee — a retried POST creates a second charge. Do lookup-before-POST.

### `GET /v3/payments` — list / idempotency lookup **[boleto flow]**

Query params: `offset`, `limit` (max 100), `customer`, `customerGroupName`, `billingType`, `status`,
`subscription`, `installment`, **`externalReference`**, `invoiceStatus`, `pixQrCodeId`, `anticipated`,
`anticipable`, `user`, `checkoutSession`, and range filters
`dateCreated[ge|le]`, `dueDate[ge|le]`, `paymentDate[ge|le]`, `estimatedCreditDate[ge|le]`.

```bash
GET /v3/payments?externalReference={your_charge_id}&limit=10
```

> **Not documented — and this is why the lookup uses `limit=10`, not `limit=1`.** Asaas does not state
> whether **deleted** payments appear in this listing, nor the ordering of results. With `limit=1`, a
> lone deleted row could mask a live charge for the same `externalReference`, so the guard would report
> "none found" and POST a **second live boleto** — the exact defect it exists to prevent. `limit=10`
> costs nothing (one boleto per charge in practice) and removes the risk. Filter client-side on
> `deleted == false` and reuse the first live row. **Confirm this with Asaas during real homologation**
> and simplify if they document inclusion and order.

### `GET /v3/payments/{id}` — retrieve one

Payment object fields: `object`, `id` (`pay_…`), `dateCreated`, `customer`, `value`, `netValue`,
`billingType`, `status`, `dueDate`, `originalDueDate`, `paymentDate`, `clientPaymentDate`,
`externalReference`, `invoiceUrl`, `bankSlipUrl`, `transactionReceiptUrl`, `nossoNumero`,
**`deleted`**, `anticipated`, `postalService`, `description`, `installment`, `subscription`, `discount`,
`interest`, `fine`, `split`.

**`netValue` < `value` (observed).** Provider retention exists and is already reflected in the payment
object: never assume `netValue == value`, and never compute settlement from `value`. The composition of
the delta is not attributable from a charge that is not a standalone `BOLETO`; read the current fee from
the API (`GET /v3/myAccount/fees`), never from a document.

### `status` enum

| Value | Meaning |
|-------|---------|
| `PENDING` | awaiting payment |
| `CONFIRMED` | payment confirmed, **balance not yet credited** |
| `RECEIVED` | received, balance credited |
| `RECEIVED_IN_CASH` | received in cash (generates no balance) |
| `OVERDUE` | overdue |
| `REFUNDED` | refunded |
| `REFUND_REQUESTED` | refund requested |
| `CHARGEBACK_REQUESTED` | chargeback received |
| `CHARGEBACK_DISPUTE` | chargeback in dispute |
| `AWAITING_CHARGEBACK_REVERSAL` | awaiting chargeback reversal |

> **There is no `CANCELLED` status.** Cancelling a charge is a **soft delete** (below), so `deleted` is
> the only cancellation signal — testing `status` for a cancel value will silently never match.

### `GET /v3/payments/{id}/identificationField` — linha digitável **[boleto flow]**

**The call that actually produces a payable boleto.** `POST /v3/payments` returns an id and a
`bankSlipUrl`; it does not return the digitable line.

```jsonc
// 200
{
  "identificationField": "<47-digit linha digitavel>",  // linha digitável (47 digits)
  "nossoNumero": "6543",
  "barCode": "<44-digit barcode>"                 // 44 digits
}
```

- Only for charges with boleto enabled (`BOLETO` or `UNDEFINED`).
- **The linha digitável changes whenever the charge is updated** — re-fetch after any mutation rather
  than trusting a stored copy.
- `403` if the GET carries a body. `404` for an unknown id (with an empty body, observed).

### `DELETE /v3/payments/{id}` — remove (soft delete) · `POST /v3/payments/{id}/restore`

```jsonc
// DELETE 200
{ "deleted": true, "id": "pay_<id>" }
```

**Only pending or overdue charges can be deleted** (observed): a paid (`RECEIVED`) charge returns
`400 invalid_action` (*"Só é possível remover cobranças pendentes ou vencidas"*) — a received charge is
permanent on the provider.

After `deleted: true`, update your own record so nothing re-sends links or reprocesses the charge.
`POST /v3/payments/{id}/restore` reverts it and returns `200` — **not idempotent**: restoring an
already-restored charge may error. Re-read the charge after restoring before acting on it.

### `GET /v3/payments/{id}/pixQrCode`

Returns the base64 QR image, the Pix copia-e-cola payload and the expiry date. Works for charges with
`billingType` `PIX`, `BOLETO` or `UNDEFINED`. Empty body on the GET. Observed: `expirationDate` =
**`dueDate` + 1 year** — the dynamic QR stays payable long after the due date; enforcing expiry at the
due date is **your** business rule (reject/re-issue), not the provider's.

---

## 4. Webhooks

### `POST /v3/webhooks` — register

| Field | Type | Notes |
|-------|------|-------|
| `name` | string | identifies the webhook |
| `url` | string | your endpoint |
| `email` | string | contact for webhook alerts |
| `enabled` | bool | active or not |
| `interrupted` | bool | **true = sync queue paused** (see below) |
| `apiVersion` | int32 | API version |
| `authToken` | string | **32–255 chars, mandatory**, complexity-validated |
| `sendType` | enum | `SEQUENTIALLY` \| `NON_SEQUENTIALLY` |
| `events` | array | event names to subscribe |

**`authToken` rules (recent change):** it is now **required** on any webhook configuration. Omit it on
`POST /v3/webhooks` and Asaas **auto-generates** a high-security token returned **only once** in the
response body. Complexity is validated: no numeric sequences (`12345`), no 4 repeated letters, and it
**must not be an Asaas API key**. A sub-account can have its own webhook and `authToken`; each
sub-account sees only its own webhook.

### Delivery contract

Every delivery carries the header **`asaas-access-token: <authToken>`**. Verify it constant-time before
trusting the payload.

```jsonc
{
  "id": "evt_…",
  "event": "PAYMENT_RECEIVED",
  "dateCreated": "2026-07-26 16:45:03",
  "account": { "id": "…", "ownerId": null },
  "payment": { /* full payment object */ }
}
```

| Rule | Detail |
|------|--------|
| Response | any **2xx**, as fast as possible |
| Non-2xx / slow | redelivery attempts; slow processing itself triggers retries |
| **Queue interruption** | after **15 consecutive failures** the queue is interrupted and needs **manual reactivation** |
| **Retention** | undelivered events are **discarded after 14 days** — permanent loss |
| Idempotency | dedupe by `event.id`; Asaas retries |
| Forward-compat | tolerate unknown fields and unknown events, or you risk interrupting the queue |
| Ordering | `SEQUENTIALLY` preserves order; `NON_SEQUENTIALLY` does not |

**Not documented:** the exact HTTP timeout Asaas waits before declaring a delivery failed.

### `POST /v3/sandbox/payment/{id}/confirm` — confirm a payment (sandbox only)

Empty body, `id` in the path. **Sandbox only.** The mechanism to trigger `PAYMENT_RECEIVED` against a
real webhook receiver in a test environment without paying a real boleto. Observed: the route exists and
returns `404` for an unknown id (no side effect).

### Payment events (documented list)

`PAYMENT_CREATED`, `PAYMENT_UPDATED`, `PAYMENT_CONFIRMED`, `PAYMENT_RECEIVED`, `PAYMENT_OVERDUE`,
`PAYMENT_DELETED`, `PAYMENT_RESTORED`, `PAYMENT_REFUNDED`, `PAYMENT_PARTIALLY_REFUNDED`,
`PAYMENT_REFUND_IN_PROGRESS`, `PAYMENT_REFUND_DENIED`, `PAYMENT_RECEIVED_IN_CASH_UNDONE`,
`PAYMENT_ANTICIPATED`, `PAYMENT_AUTHORIZED`, `PAYMENT_CREDIT_CARD_CAPTURE_REFUSED`,
`PAYMENT_AWAITING_RISK_ANALYSIS`, `PAYMENT_APPROVED_BY_RISK_ANALYSIS`,
`PAYMENT_REPROVED_BY_RISK_ANALYSIS`, `PAYMENT_CHARGEBACK_REQUESTED`, `PAYMENT_CHARGEBACK_DISPUTE`,
`PAYMENT_AWAITING_CHARGEBACK_REVERSAL`, `PAYMENT_DUNNING_REQUESTED`, `PAYMENT_DUNNING_RECEIVED`,
`PAYMENT_BANK_SLIP_CANCELLED`, `PAYMENT_BANK_SLIP_VIEWED`, `PAYMENT_CHECKOUT_VIEWED`,
`PAYMENT_SPLIT_CANCELLED`, `PAYMENT_SPLIT_DIVERGENCE_BLOCK`,
`PAYMENT_SPLIT_DIVERGENCE_BLOCK_FINISHED`.

Typical boleto flow: `PAYMENT_CREATED → PAYMENT_CONFIRMED → PAYMENT_RECEIVED`; unpaid:
`PAYMENT_CREATED → PAYMENT_OVERDUE`.

Suggested mapping: `PAYMENT_RECEIVED` / `PAYMENT_CONFIRMED` → charge paid; `PAYMENT_OVERDUE` → charge
overdue (authoritative — replaces any local due-date heuristic); `PAYMENT_DELETED` / `PAYMENT_RESTORED`
→ boleto cancelled / restored. Correlate via your persisted `payment.id` = `event.payment.id`.

---

## 5. Errors

```jsonc
{ "errors": [ { "code": "invalid_customer", "description": "Cliente não encontrado." } ] }
```

**This envelope is not universal (observed).** `GET /payments/{unknown}/identificationField` returns
`404` with an **empty body**; a `403` from a body-on-GET returns **HTML from the CDN**, not JSON. Do not
unmarshal unconditionally in the error path.

| Status | Cause |
|--------|-------|
| 400 | validation — read `errors[]` |
| 401 | wrong/missing key, or `Authorization: Bearer` instead of `access_token` |
| 403 | **body on a GET**, or key without scope |
| 404 | unknown id — **on a listing endpoint, a misconfiguration, not "empty"** |
| 429 | rate limit / quota / concurrency — back off blind, no `RateLimit-*` header observed on a `200` |
| — | `invalid_environment`: sandbox key against prod host or vice versa — observed **401** |

---

## 6. Extended surface

Balance, card and anticipation are rarely needed by a boleto integration; introducing them is a scope
change for your product.

### Sub-accounts (BaaS white-label) — `POST /v3/accounts`

Required: `name`, `email`, `cpfCnpj`, `mobilePhone`, `incomeValue`, `address`, `addressNumber`,
`province`, `postalCode`. Optional: `loginEmail`, `birthDate` (individuals), `companyType`
(`MEI|LIMITED|INDIVIDUAL|ASSOCIATION`), `phone`, `site`, `complement`, `webhooks[]`.

Response includes **TWO secrets** (observed): **`apiKey`** *and* **`accessToken`** — distinct values,
both returned **only once**, store both encrypted immediately, they cannot be re-fetched — plus
**`walletId`** (split destination / account-to-account transfers; not a credential). Only a **PJ
(CNPJ)** root may create sub-accounts; **sandbox caps 20/day**; declaring `incomeValue` is a regulatory
requirement.

**`webhooks[]` in the body requires an explicit `interrupted`** (observed): omitting it fails the whole
account creation with `400 invalid_object` and a broken message (*"O parâmetro {0} deve ser
informado"*).

Key hierarchy: the **root** key does account management only; each sub-account's own `apiKey` does
everything customer-scoped. Crossing them is an isolation bug.
**KYC status is observable** (observed): `GET /v3/myAccount/status` with the sub-account key returns 4
axes — `commercialInfo`, `bankAccountInfo`, `documentation`, `general` — all instantly `APPROVED` in
sandbox. Intermediate enum values and account-status webhook event names remain **unobserved** —
confirm in production before building onboarding on them, and keep a default branch.

### Transfers — `POST /v3/transfers`

Required `value`, plus a destination: `pixAddressKey` + `pixAddressKeyType`
(`CPF|CNPJ|EMAIL|PHONE|EVP`) **or** `bankAccount` (object) **or** a destination `walletId`.
Optional: `operationType` (`PIX|TED`; auto-selected if omitted), `description` (Pix only),
`scheduleDate`, `externalReference`, `recurring` (Pix only). States: `PENDING`, `DONE`, `CANCELLED`.

Observed in sandbox:
- **PIX via `bankAccount` without `pixAddressKey` is accepted** (`operationType=PIX`,
  `pixAddressKey=null` in the response) — the payout routes by branch/account.
- **`GET /v3/transfers` exists although undocumented**: by id, list **and** `?externalReference=`
  filter (all 200, filter effective) — a remote idempotency lookup is real.
- **Cancel is `POST /v3/transfers/{id}/cancel`** (200 → `CANCELLED`); `DELETE /v3/transfers/{id}`
  **does not exist** (404, empty body).

### Balance — `GET /v3/finance/balance`

Returns the account balance. **Empty body on the GET** or `403`.

### Anticipation — `POST /v3/anticipations`

Body: `installment` or `payment`, plus `documents`. Anticipates **your own Asaas receivables** — this
is *not* any receivables-advance product you may sell yourself. Do not conflate the two in naming.

---

## 7. Source pages (verified July 2026)

- Comece por aqui — https://docs.asaas.com/reference/comece-por-aqui
- Autenticação — https://docs.asaas.com/docs/autenticação
- Limites da API — https://docs.asaas.com/reference/rate-e-quota-limit
- Criar nova cobrança — https://docs.asaas.com/reference/criar-nova-cobranca
- Listar cobranças — https://docs.asaas.com/reference/listar-cobrancas
- Recuperar uma única cobrança — https://docs.asaas.com/reference/recuperar-uma-unica-cobranca
- Obter linha digitável do boleto — https://docs.asaas.com/reference/obter-linha-digitavel-do-boleto
- Excluir cobrança — https://docs.asaas.com/reference/excluir-cobranca
- Restaurar cobrança removida — https://docs.asaas.com/reference/restaurar-cobranca-removida
- Obter QR Code Pix — https://docs.asaas.com/reference/obter-qr-code-para-pagamentos-via-pix
- Listar clientes — https://docs.asaas.com/reference/listar-clientes
- Criar novo Webhook — https://docs.asaas.com/reference/criar-novo-webhook
- Receber eventos no endpoint — https://docs.asaas.com/docs/receba-eventos-do-asaas-no-seu-endpoint-de-webhook
- Eventos para cobranças — https://docs.asaas.com/docs/webhook-para-cobrancas
- Criar subconta — https://docs.asaas.com/reference/criar-subconta
- Transferir para outra instituição / chave Pix — https://docs.asaas.com/reference/transferir-para-conta-de-outra-instituicao-ou-chave-pix
- Recuperar saldo — https://docs.asaas.com/reference/recuperar-saldo-da-conta
- Solicitar antecipação — https://docs.asaas.com/reference/solicitar-antecipacao
