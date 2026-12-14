---
name: clicksign-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to the
  **ClickSign electronic-signature API** — typically a backend service acting as the single outbound
  adapter to ClickSign. Covers the current **API v3.0 "Envelope" model** (and how to tell it apart
  from the legacy v1.9 "Lote/batch" model), the **JSON:API** wire format (`Accept`/`Content-Type:
  application/vnd.api+json`), `access_token` authentication via the `Authorization` header, sandbox
  (`sandbox.clicksign.com`) vs production (`app.clicksign.com`) hosts, and the full envelope
  lifecycle: `POST /api/v3/envelopes` → `POST /api/v3/envelopes/{id}/documents` (filename +
  `content_base64`) → `POST /api/v3/envelopes/{id}/signers` (name, email, `phone_number`,
  `documentation`/CPF, `has_documentation`, `communicate_events`, `group`) →
  `POST /api/v3/envelopes/{id}/requirements` (qualification requirements `action: agree` with
  `role: sign|party|contractor`, and authentication requirements `action: provide_evidence` with
  `auth: email|sms|whatsapp|pix|icp_brasil|selfie|official_document|address_proof|handwritten|
  facial_biometrics|liveness|...`) → `PATCH /api/v3/envelopes/{id}` with `status: running` to
  activate (draft→running→closed/canceled), then signer/envelope notifications. Also covers
  **webhooks** (`POST /api/v3/webhooks`, the `Content-Hmac: sha256=<hex>` HMAC-SHA256 signature over
  the raw body keyed by the per-webhook secret, the `Event` header, fast-2xx + async + idempotent
  receivers), **rate limits** (50 req/10s per account in prod, 20 req/10s in sandbox,
  `X-Rate-Limit`/`X-Rate-Limit-Remaining`/`X-Rate-Limit-Reset` headers, HTTP 429 with no
  `Retry-After`), the **JSON:API error envelope** (`errors[].code|status|title|detail|source.pointer`,
  400/401/403/404/422/429/503), models (modelos/templates), folders (pastas), observers, bulk
  requirements, embedded/widget signing, and WhatsApp acceptance. Wires ClickSign into a **Go
  Hexagonal/Clean service** as an outbound adapter (port owned by the application layer, adapter in
  `internal/adapter/outbound/external/clicksign`, inbound webhook handler that verifies HMAC).
  Triggers on phrases — "clicksign", "click sign", "assinatura eletrônica", "assinatura digital",
  "envelope clicksign", "signatário", "requisito de assinatura", "ICP-Brasil signature",
  "e-signature integration", "webhook clicksign", "content-hmac", "clicksign sandbox",
  "clicksign v3", "api/v3/envelopes", "criar envelope", "upload documento assinatura",
  "notificar signatário". Triggers on file patterns — Go files under
  `internal/adapter/outbound/external/clicksign/`, request bodies with `"type": "envelopes"` /
  `"type": "documents"` / `"type": "signers"` / `"type": "requirements"`, any code computing or
  verifying an HMAC over a `Content-Hmac` header, config keys like `CLICKSIGN_ACCESS_TOKEN` /
  `CLICKSIGN_BASE_URL` / `CLICKSIGN_HMAC_SECRET`. Emphasizes **never logging CPF/PII or the
  access_token, verifying the webhook HMAC with a constant-time compare before trusting any payload,
  treating sandbox signatures as legally void, idempotent envelope creation, and exponential backoff
  on 429**.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: clicksign
  protocol: json-api + webhooks-hmac
  pattern: outbound-adapter
  region: brazil
---

# ClickSign API v3.0 — Integration Playbook

You are building or maintaining the backend service that owns every outbound call to ClickSign and
every inbound ClickSign webhook. ClickSign is the e-signature provider; your service turns internal
signing intents (contracts, assignments, adhesion terms) into **envelopes** and reconciles signature
events back into the platform. The rest of the platform never calls ClickSign directly — this service
is the single hop, the single place that holds the `access_token`, and the single place that verifies
webhook authenticity.

This skill encodes the v3.0 API contract and the rules that keep that hop correct, safe, and
auditable. The exhaustive endpoint/field catalog, the webhook+event reference, and the Go adapter
blueprint live in `references/` — load them when you need depth. This file is the spine.

> **Scope note:** business rules (which document types require which authentication level, retention,
> who may sign what) belong to your compliance/legal owners, **not here**. This skill is the
> *technical* integration contract.

## NON-NEGOTIABLES (flag any violation before anything else)

1. **The webhook HMAC is verified before the payload is trusted — always, constant-time.** ClickSign
   signs every webhook with `Content-Hmac: sha256=<hexdigest>` where the digest is
   `HMAC-SHA256(secret, rawRequestBody)` and `secret` is the per-webhook secret generated when the
   webhook is registered. Compute the digest over the **raw bytes** (before any JSON decode), compare
   with `hmac.Equal` (constant-time), reject with `401` on mismatch. An unverified webhook is an
   unauthenticated `POST` from the internet that mutates signature state — treat it as hostile until
   the HMAC proves otherwise.
   *(Verified on the wire against a real delivery: the header is `Content-Hmac`, and the
   digest is plain `HMAC-SHA256(secret, body)` hex. Some reference pages mention
   `x-clicksign-signature` and describe the digest loosely as "SHA256 of the body combined with the
   secret" — neither matches what arrives. Rejecting a valid delivery with 401 triggers an
   aggressive redelivery storm, so a wrong secret is loud, not silent.)*
2. **CPF, full name, email, `phone_number`, birthday, and the `access_token` never reach a log line,
   a trace attribute, or an error message.** This is LGPD-regulated personal data. Log the
   envelope/document/signer **id** (opaque UUID) and the event name — never the personal data behind
   it. Redact request/response bodies in any HTTP debug logging.
3. **`access_token` and `CLICKSIGN_HMAC_SECRET` come from the environment / secret store, never from
   the repo, never from a Helm values file.** Inject via env (`CLICKSIGN_ACCESS_TOKEN`) backed by a secret manager. Inline credentials end up in git, CI logs, and stack traces.
4. **Sandbox signatures have no legal validity — production and sandbox must be impossible to
   confuse.** `sandbox.clicksign.com` documents are not legally binding. Drive the host from config
   (`CLICKSIGN_BASE_URL`), make the environment explicit in every audit record, and never let a
   staging run mint a "signed" artifact the platform treats as real.
5. **Envelope creation is idempotent.** A retry (network blip, 429, redeploy) must not create a second
   envelope for the same signing intent. Carry an internal idempotency key (the signing-intent id),
   persist the returned ClickSign envelope id against it, and short-circuit if it already exists.
   ClickSign does not dedupe for you.
6. **429 is backed off, not hammered.** The limit is **50 requests / 10 s per account** in production
   (20 / 10 s in sandbox), shared across the whole account — every service and human using the same
   token competes for it. On 429, read `X-Rate-Limit-Reset` (unix UTC) and wait until then with
   jittered backoff. There is **no `Retry-After`**. Prefer webhooks over polling to stay under budget.
7. **A signer cannot be activated without at least one authentication requirement.** The
   `PATCH .../{id}` to `status: running` fails if any signer lacks an `auth` requirement. Build the
   full requirement set (qualification *and* authentication) for every (document, signer) pair before
   activating. A draft envelope with missing requirements is a silent dead end.
8. **The envelope is the transaction boundary, and `draft` is the only editable state.** Documents,
   signers, and requirements are added while `draft`. Once `running`, the envelope is live and
   notifications fire. `closed` (finished) and `canceled` are terminal. Don't design flows that need
   to mutate a `running` envelope's structure — design the full envelope up front.
9. **Every outbound call sets both JSON:API headers.** `Accept: application/vnd.api+json` **and**
   `Content-Type: application/vnd.api+json`. Omitting them yields opaque 4xx/415s. Dates are
   ISO-8601 with offset (`2024-03-30T09:17:36.417-03:00`).
10. **Reconciliation is webhook-driven and idempotent, polling is the fallback.** Signature state
    advances through webhook events (`sign`, `refusal`, `auto_close`, …). Process each event
    idempotently keyed by (envelope id, event, occurredAt) — ClickSign may redeliver. Only poll
    `GET` endpoints to backfill a missed event or recover after downtime.


## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing the ClickSign outbound adapter in a backend service | **Yes** |
| Building the create-envelope → upload → signer → requirement → activate flow | **Yes** |
| Implementing or reviewing the inbound webhook handler (HMAC verify + event reconcile) | **Yes** |
| Choosing authentication requirements (email vs SMS vs ICP-Brasil vs selfie) for a doc type | **Yes** — technical side; the *policy* is a compliance decision |
| Debugging a 401/403/422/429 or a "503 envelope inactive" from ClickSign | **Yes** |
| Deciding whether an account is on v1.9 (legacy) or v3.0 (envelope) and how to migrate | **Yes** |
| Wiring rate-limit backoff, retries, idempotency around ClickSign calls | **Yes** |
| Embedded / widget (tokenless) signing inside your own web app | **Yes** — see `references/webhooks-and-events.md` + widget docs |
| WhatsApp acceptance (aceite via WhatsApp) flows | **Yes** |
| Deciding the legal/retention policy for a signed document | **No** — that's a legal/business decision, not an API question |
| Generic Go Hexagonal/Clean structure questions unrelated to ClickSign | **No** — use a Go Hexagonal/Clean skill |
| A different e-signature provider (DocuSign, D4Sign, Autentique) | **No** — wrong provider; the adapter pattern transfers but the wire contract does not |


## ARCHITECTURE — WHERE EACH PIECE LIVES

```
  Internal platform          Integration service (Go hex/clean)               ClickSign (v3.0)
  ┌───────────────┐ signing  ┌─────────────────────────────────────────┐     ┌─────────────────┐
  │ business      │ intent   │ inbound/http        application          │     │ /api/v3         │
  │ service       │────────▶ │  SignHandler ─────▶ CreateEnvelope       │     │  Envelope       │
  └───────────────┘          │                      UseCase             │     │   ├ Documents   │
                             │                        │ port:           │     │   ├ Signers     │
                             │                        ▼ SignatureGateway│────▶│   ├ Requirements│
                             │  outbound/external/clicksign.Client      │JSON │   └ draft→running│
                             │   Authorization: <access_token>          │:API └────────┬────────┘
                             │                                          │              │ webhook
                             │  inbound/http/webhook                    │  Content-Hmac: sha256=…
                             │   1. read raw body                       │◀─────────────┘ Event: sign
                             │   2. HMAC-SHA256(secret, body)           │
                             │   3. hmac.Equal → 401 on mismatch        │
                             │   4. 200 fast, reconcile async           │
                             └─────────────────────────────────────────┘
```

**Invariants:**

- **The `access_token` lives only in the integration service.** Other services express *intent*
  ("get this document signed by these parties"); the integration service owns the ClickSign contract.
- **Outbound is a port.** The application layer defines a `SignatureGateway` interface; the ClickSign
  client implements it in `internal/adapter/outbound/external/clicksign`. Domain and application never
  import ClickSign HTTP/JSON:API types. See `references/go-integration.md`.
- **Inbound is HMAC-gated.** The webhook endpoint is the only place the internet POSTs into signature
  state. HMAC verification happens on the **raw body**, before decode, before anything else.
- **Hot path makes no extra calls.** One outbound call per lifecycle step; reconciliation is
  event-driven. Polling is the recovery path, not the design.

## API FUNDAMENTALS

### Which version am I on? (v3.0 vs v1.9)

ClickSign runs two API generations. **Read the URL path** to tell them apart:

| | v1.9 (legacy "Lote/batch") | v3.0 (current "Envelope") |
|--|--|--|
| Path | `/api/v1/...` (and `/api/v2`) | `/api/v3/...` |
| Model | Lists/batches — *all signers sign all documents* | Envelopes — *each signer signs only assigned documents* |
| Wire format | bespoke JSON | **JSON:API** (`application/vnd.api+json`) |
| Status | **Legacy — no new features or fixes** | Active |
| Availability | accounts created before 2024-07-01 | accounts created **from 2024-07-01** (envelope is on by default) |

A `503` with "envelope inactive" on a v3 call means the account predates the envelope rollout — it's
still on legacy and must be migrated (or the envelope feature enabled). **Build new integrations on
v3.0.** Migration mapping (lote→envelope, lists/documents/signers/batches → envelopes/documents/
signers/requirements) is in `references/api-v3-reference.md`.

### Hosts, auth, headers

```
Production:  https://app.clicksign.com
Sandbox:     https://sandbox.clicksign.com      # NO legal validity — feature-parity test env

Authorization: <access_token>                   # header form ONLY
Accept:        application/vnd.api+json          # required
Content-Type:  application/vnd.api+json          # required on writes
```

> **Sandbox is a SEPARATE ACCOUNT with its own token** — sign up at
> `https://sandbox.clicksign.com/signup`. A production token used against the sandbox host
> returns `401 "Access Token inválido"`, which reads like a bad token and is really a wrong
> environment.
>
> **The API user's e-mail must be saved before anything works.** In *Configurações → API*, the
> same screen that generates the token, there is an e-mail field with its own "Salvar e-mail"
> button. Skip it and **every** call — sandbox or production — returns
> `403 "E-mail do usuário da API não configurado"`. A 403 on a freshly generated token almost
> always means this, not a permissions problem.

- `access_token` is generated in the ClickSign dashboard, scoped to one account, and injected via
  env. **Use the header form only.** ClickSign also accepts `?access_token=<t>` in the query string —
  **do not use it**: a token in the query string leaks into access logs, proxy logs, browser history,
  and `Referer` headers. Header only.
- Only **TLS 1.2** is accepted. HTTP is redirected to HTTPS.
- All timestamps are ISO-8601 with offset on input; responses are UTC.

## THE ENVELOPE LIFECYCLE (the canonical flow)

Six ordered steps. Keep the returned `id` from each step — every following step needs it. Full field
tables are in `references/api-v3-reference.md`; the essential bodies:

### 1. Create the envelope — `POST /api/v3/envelopes`

```jsonc
// Content-Type: application/vnd.api+json
{
  "data": {
    "type": "envelopes",
    "attributes": {
      "name": "Contract #4821",
      "locale": "pt-BR",
      "auto_close": true,              // auto-finish when everyone has signed
      "remind_interval": 3,            // INTEGER, not a string — a string 400s ("deve ser um inteiro")
      "block_after_refusal": true,     // a refusal halts the envelope — INERT unless signers set refusable:true
      "deadline_at": "2026-07-30T23:59:59.000-03:00",
      // {closed, canceled}. Default "closed" means an envelope that expires
      // holding only SOME signatures still reaches status=closed — for a
      // tudo-ou-nada instrument, send "canceled".
      "deadline_partial_signature_action": "canceled",
      "default_subject": "Documento para assinatura",
      "default_message": "Por favor, assine o documento."
    }
  }
}
// → 201 { data: { id: "<envelope_id>", type:"envelopes", attributes:{ status:"draft", ... } } }
```

### 2. Add a document — `POST /api/v3/envelopes/{envelope_id}/documents`

```jsonc
{
  "data": {
    "type": "documents",
    "attributes": {
      "filename": "cessao-4821.pdf",
      // data URI, base64-encoded. Accepted: .pdf .docx .doc .txt .png .jpeg
      "content_base64": "data:application/pdf;base64,JVBERi0xLjQK...",
      "metadata": { "intent_id": "4821" }     // optional, your correlation data
    }
  }
}
// → 201 { data: { id: "<document_id>", type:"documents", ... } }
```

> A document may instead be created from a **modelo/template** (`POST .../documents` from a model id,
> filling template fields). See `references/api-v3-reference.md` → Models.

### 3. Add a signer — `POST /api/v3/envelopes/{envelope_id}/signers`

```jsonc
{
  "data": {
    "type": "signers",
    "attributes": {
      "name": "Maria Santos",            // minimum two words
      "email": "maria@example.com",
      "phone_number": "<ddd+number>",      // 10–11 digits (used for SMS/WhatsApp auth)
      "has_documentation": true,          // when true, documentation (CPF) required (default per live reference)
      "documentation": "<cpf>",  // CPF, formatted
      "birthday": "1990-05-04",
      // Default is FALSE. Leave it out and the envelope's block_after_refusal
      // is dead config: nobody can refuse. Always send it explicitly.
      "refusable": true,
      "group": 1,                         // signing order group (default 1)
      "communicate_events": {
        "signature_request": "email",     // email | whatsapp | sms | none
        "signature_reminder": "email",    // email | none
        "document_signed": "email"        // email | whatsapp
      }
    }
  }
}
// → 201 { data: { id: "<signer_id>", type:"signers", ... } }
```

### 4. Add requirements — `POST /api/v3/envelopes/{envelope_id}/requirements`

Every (document, signer) pair needs a **qualification** requirement (how they participate) and at
least one **authentication** requirement (how they prove identity). See the dedicated section below.

### 5. Activate — `PATCH /api/v3/envelopes/{envelope_id}` with `status: running`

```jsonc
{ "data": { "id": "<envelope_id>", "type": "envelopes", "attributes": { "status": "running" } } }
// draft → running. Notifications fire. Fails if any signer has no authentication requirement.
```

`status` accepts **only** `draft` and `running`. A documented `POST /api/v3/envelopes/{id}/activate`
also exists and is **asynchronous**; the PATCH above is synchronous and returns the running envelope.

> **There is no way to cancel a running envelope.** `status: "canceled"` → `400 "status deve estar
> em: draft, running"`. `DELETE /api/v3/envelopes/{id}` → `403 "envelope não está com status draft"`.
> `POST .../cancellation` → 404. What a running envelope *does* accept is a new `deadline_at`
> (`PATCH`, must be ≥ now), so bringing the deadline forward — paired with
> `deadline_partial_signature_action: "canceled"` — is the only way to close one. Expect batch
> latency of minutes, and a race window in which a signer can still sign.

### 5b. Downloading documents

Document content is **never** returned inline — there is no `content_base64` on any response. The
document resource publishes short-lived presigned S3 URLs:

```jsonc
"links": {
  "files": {
    "original": "https://clicksign-...s3.amazonaws.com/...?X-Amz-Expires=300&...",
    "signed":   "...",   // appears once the document is terminal
    "ziped":    "..."    // provider's bundle: signed PDF + signature log
  }
}
```

Fetch them **without** the `Authorization` header (S3 rejects a doubly-signed request), within their
~300s lifetime. These downloads do **not** count against the API rate limit. For an evidentiary
archive, keep `ziped` — it is the provider's own package, not something you assemble.

### 6. Notify (if not relying on `communicate_events`)

- `POST /api/v3/envelopes/{envelope_id}/notifications` — notify all pending signers.
- Per-signer notification is also available. See `references/api-v3-reference.md` → Notifications.

## REQUIREMENTS — QUALIFICATION vs AUTHENTICATION

Both are `POST /api/v3/envelopes/{id}/requirements` with `type: "requirements"` and a `relationships`
block binding one **document** and one **signer**. They differ by `action`:

### Qualification — *how the signer participates* (`action: "agree"`)

```jsonc
{
  "data": {
    "type": "requirements",
    "attributes": { "action": "agree", "role": "sign" },   // role: sign | party | contractor
    "relationships": {
      "document": { "data": { "type": "documents", "id": "<document_id>" } },
      "signer":   { "data": { "type": "signers",   "id": "<signer_id>" } }
    }
  }
}
```

### Authentication — *how the signer proves identity* (`action: "provide_evidence"`)

```jsonc
{
  "data": {
    "type": "requirements",
    "attributes": { "action": "provide_evidence", "auth": "icp_brasil" },
    "relationships": {
      "document": { "data": { "type": "documents", "id": "<document_id>" } },
      "signer":   { "data": { "type": "signers",   "id": "<signer_id>" } }
    }
  }
}
```

`auth` values include (non-exhaustive — confirm the set for your account against the live reference):
`email`, `sms`, `whatsapp`, `pix`, `icp_brasil`, `handwritten`, `selfie`, `official_document`,
`address_proof`, `liveness`, `facial_biometrics`, `documentscopy`, `biometric`, `presential`,
`embedded_signature`, `auto_signature`. **The choice is a business/compliance decision**
(e.g. ICP-Brasil for legally-stringent instruments) — decide the policy per document
type with your compliance owners; this skill only tells you the API accepts these values. Stack multiple `auth` requirements on
the same (document, signer) for multi-factor. A signer with **zero** authentication requirements
blocks activation.

> **Bulk:** for high-volume envelopes, requirements can be created in batch — see
> `references/api-v3-reference.md` → Bulk requirements (`operações em massa`).

## WEBHOOKS & EVENTS (summary — full detail in `references/webhooks-and-events.md`)

ClickSign reconciles signature state back to you via **account-level webhooks**.

- **Register:** `POST /api/v3/webhooks` with `attributes.endpoint` (your HTTPS URL),
  `attributes.status: "active"`, and an `events` array. A per-webhook **HMAC secret** is generated
  on creation — store it as `CLICKSIGN_HMAC_SECRET`.
- **Receive:** each event is an HTTP `POST` to your endpoint with:
  - header `Content-Hmac: sha256=<hexdigest>` — `HMAC-SHA256(secret, rawBody)`;
  - header `Event: <event_name>` — lets you branch without decoding;
  - a JSON body describing the event + the envelope/document/signer it concerns.
- **Verify, then trust** (non-negotiable #1): HMAC over the **raw bytes**, `hmac.Equal`, `401` on
  mismatch.
- **Respond fast (2xx), process async, be idempotent.** Anything outside 2xx is treated as
  non-delivery and may be retried; the receiver has a short timeout. Do real work off the request
  path; dedupe redeliveries.

**The subscribable set is 32 events**, read verbatim off a registered webhook
(`GET /api/v3/webhooks` → `data[].attributes.events`) on 2026-07-25:

```
add_image, upload, add_signer, remove_signer, sign, close, auto_close, deadline,
document_closed, cancel, update_deadline, update_auto_close, update_locale, custom, refusal,
acceptance_term_enqueued, acceptance_term_sent, acceptance_term_completed,
acceptance_term_refused, acceptance_term_canceled, acceptance_term_expired, acceptance_term_error,
attempts_by_whatsapp_exceeded, attempts_by_liveness_or_facematch_exceeded, liveness_refused,
facematch_refused, documentscopy_refused, biometric_refused, ocr_refused, signature_started,
registro_civil_refused, identity_biometrics_refused
```

Note the eight identity-check refusals (`*_refused`, `attempts_by_*_exceeded`) — with
`block_after_refusal` they are terminal for the envelope just like `refusal`, and integrations that
only handle `refusal` leave those envelopes stuck. Always keep a `default` branch that acknowledges
unrecognized events rather than failing the request.

### The webhook body is NOT JSON:API

The v3 REST responses are JSON:API; **the webhook payload is not**. It keeps the legacy flat shape:

```jsonc
{
  "event": {
    "name": "add_signer",
    "occurred_at": "2026-07-25T18:14:18.298-03:00",
    "data": { "user": {...}, "account": {...}, "signers": [ { "key": "...", "url": "...", ... } ] }
  },
  "document": {
    "key": "42350655-...",        // the DOCUMENT id
    "status": "running",
    "downloads": { "original_file_url": "https://...s3...", /* signed_file_url, ziped_file_url when closed */ },
    "signers": [ { "key": "...", "name": "...", "email": "...", "documentation": "CPF" } ],
    "events": [ ... ]
  }
}
```

**There is no envelope id anywhere in the body.** Correlate on `document.key` — persist the document
id you get back from `POST /envelopes/{id}/documents`, because the envelope id you keep from step 1
will never appear in an event. Parsers written against `data.relationships.envelope` reject every
genuine delivery.

**There is no event id either**, so derive a dedupe key from `(event name, document key, signer key,
occurred_at)`. Include the signer: a multi-party envelope emits the same event name at the same
instant for different signers, and dropping it silently loses a signature.

**`event.data.signers[].url` is the only place a signing URL is ever disclosed** — no `/signers`
response carries one, before or after activation (`signature_host` stays `{}`).

## RATE LIMITS

| Environment | Limit (per account) |
|--|--|
| Production | **50 requests / 10 s** |
| Sandbox | **20 requests / 10 s** |

The budget is **per account**, shared across every service and human using that token. Response
headers on every call:

- `X-Rate-Limit` — the ceiling
- `X-Rate-Limit-Remaining` — calls left in the window
- `X-Rate-Limit-Reset` — unix UTC timestamp when the window resets

On `429 Too Many Requests` there is **no `Retry-After`** — sleep until `X-Rate-Limit-Reset` (plus
jitter) and retry. Document downloads from ClickSign's S3 hosts do **not** count against the limit.
**Prefer webhooks over polling** to stay within budget.

## ERRORS (JSON:API envelope)

```jsonc
{
  "errors": [
    {
      "code": "...",
      "status": 422,
      "title": "...",
      "detail": "human-readable explanation",
      "source": { "pointer": "/data/attributes/email" }   // which field failed
    }
  ]
}
```

| Status | Meaning | Typical cause |
|--|--|--|
| 400 | Bad request | malformed body / wrong filename format |
| 401 | Unauthorized | invalid/absent `access_token` |
| 403 | Forbidden | token lacks permission for the resource |
| 404 | Not found | wrong envelope/document/signer id (or hidden resource) |
| 422 | Unprocessable | validation failed — inspect `source.pointer` |
| 429 | Too many requests | rate limit — back off per `X-Rate-Limit-Reset` |
| 503 | Service unavailable | envelope feature inactive (legacy account) / maintenance |

Map `source.pointer` back to your request field for actionable errors. Never echo the raw ClickSign
error (it may contain PII) straight into your own logs — log `code`, `status`, and the pointer.


## INTEGRATING FROM A GO SERVICE

The full hex/clean blueprint (port interface, client struct, DTO ↔ domain mapping, retry/backoff,
idempotency store, the HMAC-verifying webhook handler, and tests) is in `references/go-integration.md`.
The essentials:

- **Port (application/domain owns it):** `SignatureGateway` with methods like
  `CreateEnvelope(ctx, intent) (EnvelopeID, error)`, `AddDocument`, `AddSigner`, `AddRequirement`,
  `Activate`. The domain speaks signing concepts, **not** ClickSign JSON:API.
- **Adapter (`internal/adapter/outbound/external/clicksign`):** the only place that knows
  `application/vnd.api+json`, the `/api/v3` paths, and the `access_token`. Compile-time check
  `var _ port.SignatureGateway = (*Client)(nil)`. Wrap the JSON:API DTOs here; never leak them inward.
- **Inbound webhook (`internal/adapter/inbound/http`):** read raw body → verify `Content-Hmac` with
  `HMAC-SHA256(secret, body)` and `hmac.Equal` → return `200` immediately → hand the decoded event to
  a `ProcessSignatureEvent` use case that updates state idempotently.
- **Resilience:** a per-request timeout, retry with jittered backoff on `429`/`5xx` honoring
  `X-Rate-Limit-Reset`, and an idempotency key on envelope creation keyed by the signing-intent id.
- **Config:** `CLICKSIGN_BASE_URL`, `CLICKSIGN_ACCESS_TOKEN`, `CLICKSIGN_HMAC_SECRET` — all from env.
  Keep an architecture test so the adapter never bleeds into the domain.

## TESTING

- **Adapter:** an `httptest.Server` returning canned JSON:API responses (201 with an id, 422 with an
  `errors[]` body, 429 with `X-Rate-Limit-Reset`). Assert both `application/vnd.api+json` headers and
  `Authorization` are sent and that the token never appears in any log buffer.
- **HMAC:** table-driven verification with a known (secret, body, digest) triple — valid passes,
  tampered body fails, wrong secret fails, missing/blank header fails, empty secret fails.
- **Use cases:** a fake in-memory `SignatureGateway` to test orchestration and idempotency.
- **Sandbox:** use the sandbox account (separate token, 20 req/10 s) for end-to-end wiring; its
  signatures are not legally valid.
- Use obviously fake CPFs and names in every fixture.

## COMPLIANCE & PII

- **LGPD:** signer CPF, name, email, phone, birthday are personal data. Keep them out of logs/traces;
  store only what the business requires, for only as long as required. The retention answer is a
  legal decision, not an API one.
- **ICP-Brasil:** `auth: "icp_brasil"` yields a legally-qualified signature (digital certificate).
  Which instruments require it is a compliance decision, not a default.
- **Legal validity:** only **production** signatures are binding. Sandbox is for wiring and tests —
  never present a sandbox-signed artifact as real.
- **Auditability:** record, per envelope, the environment, the ClickSign envelope/document ids, and
  the event timeline (from webhooks) — without the personal data — so the audit trail can reconcile a
  signature without re-fetching PII.

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do this instead |
|--|--|--|
| Parsing the webhook JSON before verifying `Content-Hmac` | Forged events mutate signature state | Verify HMAC over raw bytes first |
| Comparing digests with `==` | Timing side channel | `hmac.Equal` |
| Empty `CLICKSIGN_HMAC_SECRET` in sandbox | Keyless MAC anyone can forge | Reject empty secret in every environment, fail fast at startup |
| `?access_token=` in the query string | Token leaks to access logs, proxies, `Referer` | `Authorization` header only |
| Using a production token against the sandbox host (or vice versa) | `401 "Access Token inválido"` that reads like a bad token | Separate account + token per environment |
| Skipping the API user e-mail in *Configurações → API* | Every call returns `403 "E-mail do usuário da API não configurado"` | Save the e-mail where the token is generated |
| Creating an envelope on every retry | Repeated envelopes and notifications | Persist intent id → envelope id; short-circuit |
| Activating with a signer lacking an `auth` requirement | `PATCH status=running` fails | Build qualification + authentication for every (document, signer) |
| Sending `remind_interval` as a string | `400` "deve ser um inteiro" | Send an integer |
| Relying on `block_after_refusal` without `refusable: true` on signers | Dead config: nobody can refuse | Send `refusable` explicitly on every signer |
| Correlating webhooks on an envelope id | The webhook body has no envelope id | Persist and correlate on the document id (`document.key`) |
| Deduping webhooks without the signer in the key | Multi-party events at the same instant are dropped | Key on (event, document key, signer key, `occurred_at`) |
| Handling only `refusal` | Identity-check refusals leave envelopes stuck | Handle every `*_refused` / `attempts_by_*_exceeded` event; keep a `default` branch |
| Planning to cancel a running envelope via API | `canceled` status, `DELETE` and `/cancellation` are all rejected | Design full envelopes up front; pull `deadline_at` forward with `deadline_partial_signature_action: "canceled"` |
| Sending `Authorization` when downloading the presigned S3 URLs | S3 rejects a doubly-signed request | Fetch without the header, inside ~300 s |
| Hammering after a 429 | Longer lockout, starves other users of the account | Sleep until `X-Rate-Limit-Reset` plus jitter |
| Logging request/response bodies | PII and token in logs | Log ids, event name, `code`/`status`/pointer only |

## PRE-DONE CHECKLIST

- [ ] Both JSON:API headers on every call; token only in the `Authorization` header
- [ ] Host, token and HMAC secret come from config/secret store; sandbox and production cannot be confused
- [ ] Envelope creation idempotent (intent id → envelope id persisted)
- [ ] Every signer has qualification **and** authentication requirements before activation
- [ ] `refusable` sent explicitly; `remind_interval` is an integer; `deadline_partial_signature_action` chosen on purpose
- [ ] Webhook handler: raw body, `sha256=` prefix required, constant-time compare, empty secret rejected, 401 on mismatch, 2xx fast, async processing
- [ ] Dedupe key includes event, document key, signer key and `occurred_at`; unknown events acknowledged with 200
- [ ] Document id persisted for webhook correlation; `ziped` bundle archived for evidence
- [ ] 429 handled via `X-Rate-Limit-Reset` with jitter; no polling in the hot path
- [ ] No CPF/name/email/phone/token in logs, traces or error messages
- [ ] Tests: adapter via `httptest`, HMAC table test, idempotency test

## REFERENCES

- `references/api-v3-reference.md` — full endpoint catalog (envelopes, documents, signers,
  requirements, notifications, observers, models, folders, members, users, bulk), field/state tables,
  and the v1.9→v3.0 migration map.
- `references/webhooks-and-events.md` — webhook CRUD, the `Content-Hmac` HMAC scheme with verification
  code, the event catalog, and receiver best practices.
- `references/go-integration.md` — the Go Hexagonal/Clean adapter blueprint (port, client, webhook
  handler, retries, idempotency, tests).

**Official documentation (verify against these — the API evolves):**

- Index (Markdown + OpenAPI for agents): https://developers.clicksign.com/llms.txt
- Getting started: https://developers.clicksign.com/docs/primeiros-passos
- General info / auth / dates: https://developers.clicksign.com/docs/informacoes-gerais
- Rate limits: https://developers.clicksign.com/docs/limite-de-requisicoes
- Errors: https://developers.clicksign.com/docs/mensagens-de-erro
- Security (TLS): https://developers.clicksign.com/docs/seguranca
- Webhook security (HMAC): https://developers.clicksign.com/docs/seguranca-de-webhooks
- Webhooks intro + best practices: https://developers.clicksign.com/docs/introducao-a-webhooks
- API reference root: https://developers.clicksign.com/reference/comece-agora
- Recipes: https://developers.clicksign.com/recipes
- v1.9→v3.0 migration: https://developers.clicksign.com/docs/migracao-da-api-19-para-30
- Which version am I on: https://developers.clicksign.com/docs/descubra-sua-versao-da-api
- Changelog: https://developers.clicksign.com/page/atualizações
