---
name: twilio-api
description: >-
  MUST USE when integrating, reviewing, debugging, or designing any code that talks to **Twilio** —
  **Twilio SendGrid Email** (transactional email), **Programmable Messaging / SMS**, and **WhatsApp via
  the Content API** — typically as outbound channel adapters behind a notification module with a
  fire-and-forget outbox. Covers **SendGrid v3 Mail Send** (`POST https://api.sendgrid.com/v3/mail/send`,
  EU residency host `https://api.eu.sendgrid.com`, `Authorization: Bearer <API_KEY>`, the
  `personalizations[] / from / content[] | template_id` body, **dynamic templates** `d-…` +
  `dynamic_template_data` Handlebars, attachments, categories/custom_args, `send_at` scheduling,
  sandbox mode, suppression groups, `202 Accepted` + `X-Message-Id`, domain authentication /
  DKIM/SPF for deliverability). Covers **Programmable Messaging** (`POST
  https://api.twilio.com/2010-04-01/Accounts/{AccountSid}/Messages.json`, Basic auth with
  **Account SID + Auth Token** or an **API Key `SK…`**, `To`/`From` in **E.164** or a
  **`MessagingServiceSid` `MG…`** sender pool, `Body`, `MediaUrl` MMS, `StatusCallback`, the
  status lifecycle `accepted→queued→sending→sent→delivered|undelivered|failed` + `read` for WhatsApp,
  **A2P 10DLC** which is **US-only** — for BR audiences WhatsApp is the rich channel). Covers
  **WhatsApp** (the **Content API**: `POST https://content.twilio.com/v1/Content` → a **`ContentSid`
  `HX…`**, submit for approval `POST …/v1/Content/{sid}/ApprovalRequests/WhatsApp` with
  `name`/`category` UTILITY|MARKETING|AUTHENTICATION, send with `ContentSid` + `ContentVariables`
  JSON, the **24-hour session window** rule where anything outside a customer-initiated session MUST
  be an approved template, content types twilio/text|media|quick-reply|call-to-action and
  whatsapp/card|authentication, the WhatsApp sandbox). Covers **webhook authenticity** — the
  **SendGrid Event Webhook** signed with **ECDSA** (headers `X-Twilio-Email-Event-Webhook-Signature`
  + `X-Twilio-Email-Event-Webhook-Timestamp`, verified with the account verification key, events
  processed/delivered/open/click/bounce/dropped/spamreport/unsubscribe/deferred) and the **Twilio
  status callback / inbound webhook** signed with **`X-Twilio-Signature`** (HMAC-SHA1 over URL + sorted
  params, `bodySHA256` for JSON bodies, validated with the SDK `RequestValidator`), plus a note on
  **Twilio Verify** (OTP) and the rule that login/MFA OTP belongs to the identity provider. Wires Twilio
  into a **Go Hexagonal/Clean service** as outbound adapters (`port.Mailer` + `port.Messenger`, adapters
  under `internal/adapter/outbound/`, signature-verified inbound webhook handlers) with retry/backoff,
  idempotency, and secrets from a secret store (a static API key — Twilio/SendGrid cannot use
  workload identity/IAM like AWS SES). Triggers on phrases — "twilio", "sendgrid", "send email",
  "enviar e-mail", "email transacional", "dynamic template", "mail/send", "programmable messaging",
  "enviar sms", "send whatsapp", "mensagem whatsapp", "content template", "content api", "ContentSid",
  "ContentVariables", "MessagingServiceSid", "status callback", "X-Twilio-Signature", "event webhook",
  "webhook sendgrid", "A2P 10DLC", "twilio verify", "otp sms", "notification channel", "canal de
  notificação", "multichannel notification". Triggers on config keys `SENDGRID_API_KEY` /
  `TWILIO_ACCOUNT_SID` / `TWILIO_AUTH_TOKEN` / `TWILIO_API_KEY_SID` / `TWILIO_MESSAGING_SERVICE_SID` /
  `TWILIO_CONTENT_SID` and on Go/Node/Python files under `internal/adapter/outbound/` that import
  `github.com/twilio/twilio-go`, `github.com/sendgrid/sendgrid-go`, `twilio`, `@sendgrid/mail`, or
  `sendgrid`. Emphasizes never logging recipient email/phone/message body/dynamic data, verifying every
  webhook signature with a constant-time compare via the SDK helper before trusting a payload, never
  letting a provider failure break the business flow (fire-and-forget outbox), and respecting the
  WhatsApp 24h template rule.
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: integrations
  platform: twilio
  products: sendgrid-email, programmable-messaging, whatsapp-content-api
  protocol: rest
  pattern: outbound-adapter
  region: brazil
---

# Twilio — Notification Channels Playbook (Email · SMS · WhatsApp)

You are building or maintaining a **Twilio channel adapter**. Twilio is a communications provider with
three products this skill covers — **SendGrid** (transactional email), **Programmable Messaging**
(SMS), and **WhatsApp** (via the Content API). They are best modelled as **outbound adapters behind a
notification module** — a fire-and-forget gateway with a Postgres-backed outbox worker — not as calls
sprinkled through business code.

**Read this framing before writing code — it decides where Twilio plugs in:**

- The notification module defines a **`port.Mailer`** interface in the application layer. A SendGrid
  adapter implements it; the adapter is selected by config (e.g. `MAIL_PROVIDER=sendgrid`; a `noop`
  impl stays for staging/tests). If a task says "send email", you are building/maintaining that adapter
  behind the outbox — **not** bypassing it.
- **SMS and WhatsApp** are additional **channel ports** (e.g. `port.Messenger`) behind the same
  enqueue → outbox → worker → provider pipeline. Don't design a parallel path — extend the port set.
- **OTP / MFA for authentication belongs to your identity provider**, not the notification module.
  Twilio **Verify** is relevant only for *non-auth* OTP use cases.

This file is the **spine**: the invariants and the essential request shapes for all three surfaces.
The exhaustive field catalogs, the full webhook signature verification code, and the Go adapter
blueprint live in `references/` — load them when you need depth.

> **Scope note:** *which* events notify *whom*, retention and opt-out policy are product/compliance
> decisions that live outside this skill. This skill is the *technical* integration contract for Twilio.

---

## NON-NEGOTIABLES (flag any violation before anything else)

1. **A provider failure never breaks the business flow.** The notification module is *fire-and-forget*
   with a Postgres outbox. A SendGrid/Twilio timeout, 429, or 5xx must turn into a retry
   (`attempts++`, backoff `next_attempt_at`) — **never** an error that propagates back to the caller,
   which already got its `202`. Classify errors: transient (timeout/429/5xx) → retry; permanent (4xx
   validation, unsubscribed recipient, invalid number) → `failed` immediately, no retry.
2. **Every webhook signature is verified before the payload is trusted — always, constant-time, via
   the SDK helper.** Two schemes, two headers:
   - **SendGrid Event Webhook** signs with **ECDSA**: `X-Twilio-Email-Event-Webhook-Signature`
     (base64) + `X-Twilio-Email-Event-Webhook-Timestamp`, verified against the account **verification
     key** over `timestamp + rawBody`. Use the SDK `EventWebhook` verifier.
   - **Twilio status callbacks / inbound messages** sign with **`X-Twilio-Signature`** (HMAC-SHA1 over
     the exact URL + sorted params, keyed by the **Auth Token**; for JSON bodies Twilio appends a
     `bodySHA256` query param). Use the SDK `RequestValidator` (`Validate`/`ValidateBody`).
   An unverified webhook is an unauthenticated `POST` from the internet mutating delivery state — treat
   it as hostile until the signature proves otherwise. Reject on mismatch.
3. **Recipient email, phone number (E.164), message `Body`, and `dynamic_template_data`/
   `ContentVariables` never reach a log line, a trace attribute, or an error message.** This is
   personal data under LGPD. Log the `notification_id` (opaque UUID), `template_key`, and provider
   message id (`X-Message-Id` / `MessageSid` `SM…`/`MM…`) — never the personal data behind them.
4. **Credentials come from a secret store, never from the repo or a config file.** `SENDGRID_API_KEY`,
   `TWILIO_AUTH_TOKEN`, `TWILIO_API_KEY_SECRET` are injected at runtime. **Unlike AWS SES, Twilio/
   SendGrid are external SaaS — there is no workload-identity/IAM path; a static API key is
   unavoidable.** That raises the bar on secret hygiene: scope the SendGrid key to *Mail Send only*,
   prefer a Twilio **API Key (`SK…`)** over the root Auth Token for sending, and rotate. Never inline,
   never in CI logs, never in a stack trace.

   > ⚠️ **Verify the scope by probing an endpoint, never by reading a scope list.** SendGrid's two
   > scope views can disagree with each other *and* with the authorization it actually enforces. In one
   > observed case, `GET /v3/api_keys/{id}` listed `suppression.read`, `GET /v3/scopes` authenticated as
   > that key did **not**, and the endpoint answered `403`; the `PUT` that granted the scope had
   > returned `200`. The reverse also happened — a key self-reported `suppression.bounces.read` while
   > the endpoint refused it. **A scope diff is not evidence of least privilege on this API.** Assert
   > the boundary with HTTP status: the routes that must work return `2xx`, and `GET /v3/api_keys`,
   > `/v3/teammates`, `/v3/user/account` return `403`. Those three are the ones that matter — a key
   > holding `api_keys.create`/`teammates.create`/`credentials.create` turns a leak from "unwanted
   > e-mail" into account takeover.
5. **WhatsApp outside the 24-hour session window MUST be an approved template.** WhatsApp only allows
   free-form messages inside a 24h window opened by a **user-initiated** message. Any
   business-initiated WhatsApp (notification, alert) outside that window **must** be sent with an
   approved **`ContentSid`** + `ContentVariables`. Sending free-form there fails (error 63016). Template
   approval (`ApprovalRequests/WhatsApp`) takes provider review time — you cannot mint one at send time.
6. **The channel is behind a port; the core never imports the Twilio/SendGrid SDK.** The application
   layer owns `port.Mailer` (email) and `port.Messenger` (sms/whatsapp). The provider SDK/HTTP types
   live **only** in `internal/adapter/outbound/…`. Domain and application speak *notification/channel*
   concepts, never `sgMail.send` or `whatsapp:+…`. Compile-time check
   `var _ port.Mailer = (*SendGridMailer)(nil)`. See `references/go-integration.md`.
7. **Idempotency: a retry must not double-send.** The outbox dedupes on an `idempotency_key` (unique
   index). Do not add a second send path that bypasses it. For Twilio, one enqueued notification → one
   `Messages` create; a worker retry re-sends the *same* row only after a *failed* attempt, never a
   *sent* one. Persist the provider message id against the row on success and short-circuit.
8. **Going live with SendGrid has prerequisites — honor them.** **Domain authentication (DKIM/SPF
   CNAMEs) on the sending domain**, a **Mail-Send-scoped API key** from the secret store, and an
   **LGPD sub-processor** posture (US transfer). Keep the `noop` provider for staging/tests intact.
   Swapping email providers is an architectural decision to record, not a config flip.
9. **PII crosses a US sub-processor — treat it as a compliance fact, not a detail.** Sending to
   SendGrid/Twilio ships recipient email/phone + template data to a third party (SendGrid processes
   globally; an EU residency host exists at `api.eu.sendgrid.com`). That is an LGPD **sub-processor /
   international-transfer** consideration — the *decision* is a DPO/legal matter; your job is to send
   only what the template requires and nothing extra (no full customer record in `dynamic_template_data`).
10. **A2P 10DLC is US-only — don't cargo-cult it for BR, and don't skip it for US.** US-bound SMS over
    a 10-digit long code requires **brand + campaign registration** or carriers filter it. For a
    **Brazilian** audience the rich channel is **WhatsApp**, and SMS uses BR long/short codes under
    Anatel rules (no 10DLC). Match the compliance regime to the destination country; never send
    unregistered US A2P traffic.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Adding/maintaining a **SendGrid `Mailer` adapter** behind a notification module | **Yes** |
| Building transactional email with a **dynamic template** (`d-…`) | **Yes** |
| Designing **SMS / WhatsApp** channel ports + adapters | **Yes** |
| Creating/approving a **WhatsApp Content template** and sending with `ContentSid` | **Yes** |
| Implementing/reviewing a **SendGrid Event Webhook** or **Twilio status callback** receiver (signature verify) | **Yes** |
| Debugging a `401/403`, `202` with no delivery, `429`, WhatsApp `63016`, or an SMS `21211/30xxx` | **Yes** |
| Wiring retry/backoff/idempotency around a Twilio call inside an outbox worker | **Yes** |
| Choosing the **email provider** (SendGrid vs AWS SES/other) | **Partly** — the *technical* tradeoffs here; the decision is yours |
| Sending **login/MFA OTP** codes | **No** — use your identity provider |
| Deciding **which** notification fires to **whom**, retention, opt-out policy | **No** — product/compliance |
| The **AWS SES** adapter itself (SESv2 SDK, IAM, bounce/complaint SNS) | **No** — AWS skills |
| Generic Go Hexagonal/Clean structure questions | **No** — a Go hex/clean skill |

---

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
 Internal callers         notification module (Go hex/clean service)                     Twilio
 ┌───────────────┐ enqueue ┌──────────────────────────────────────────────────────┐   ┌──────────────────┐
 │ onboarding /  │ (in-proc│ application                                           │   │ SendGrid          │
 │ billing /     │  same tx│  notificationapp.Enqueue ─▶ notifications_sent (queue) │   │  api.sendgrid.com │
 │ identity ...  │────────▶│                                   │                    │   │  /v3/mail/send    │
 └───────────────┘  202    │  outbox.Worker (ticker, SKIP LOCKED, backoff)          │   │                   │
                           │        │ render template (go:embed)                    │   │ Programmable Msg  │
                           │        ▼                                               │   │  api.twilio.com   │
                           │  port.Mailer ─┬─ sendgrid ───────────────────────────┼──▶│  …/Messages.json  │
                           │               └─ noop    (staging/tests)               │   │ Content API       │
                           │  port.Messenger ── twilio ── sms | whatsapp ───────────┼──▶│  content.twilio   │
                           │        Authorization: Bearer <SENDGRID_API_KEY>        │   │  .com/v1/Content  │
                           │        Basic <ACCOUNT_SID:AUTH_TOKEN> | ApiKey SK…     │   └────────┬──────────┘
                           │                                                        │            │ webhooks
                           │  inbound/http/webhook  ◀───────────────────────────────┼────────────┘
                           │   SendGrid: verify ECDSA (X-Twilio-Email-Event-Webhook-*)│ Twilio: verify
                           │   Twilio:   verify HMAC-SHA1 (X-Twilio-Signature)      │ X-Twilio-Signature
                           │   → reconcile delivery status idempotently             │
                           └──────────────────────────────────────────────────────┘
```

**Invariants:**

- **Providers live behind ports.** `port.Mailer` (email) and `port.Messenger` (sms/whatsapp) are the
  boundary. The SendGrid/Twilio SDKs never leak inward. See `references/go-integration.md`.
- **The outbox owns delivery.** Enqueue is synchronous + cheap (validate template, opt-out, parse
  recipient) → `202`/`queued`. The worker drains, renders, calls the provider, and records
  `sent`/`failed` with backoff. The hot path makes **no** provider call.
- **Inbound is signature-gated.** The webhook endpoints are the only place the internet POSTs into
  delivery state — verify the signature on the raw body, before decode, before anything else.
- **Delivery reconciliation is webhook-driven and idempotent.** `delivered/bounce/open/click` (SendGrid)
  and `delivered/undelivered/read` (Twilio) arrive as events; process each idempotently keyed by
  provider message id + event. Polling is the recovery path, not the design.

---

## THE THREE SURFACES AT A GLANCE

| | **Email (SendGrid)** | **SMS (Programmable Messaging)** | **WhatsApp (Content API)** |
|--|--|--|--|
| Send endpoint | `POST https://api.sendgrid.com/v3/mail/send` | `POST https://api.twilio.com/2010-04-01/Accounts/{Sid}/Messages.json` | same `Messages.json` with `whatsapp:` addresses |
| Auth | `Authorization: Bearer <SENDGRID_API_KEY>` | Basic `AccountSid:AuthToken` or API Key `SK…` | same as SMS |
| Template mechanism | Dynamic template `d-…` + `dynamic_template_data` | free-form `Body` | approved **`ContentSid` `HX…`** + `ContentVariables` |
| Sender | verified sender / authenticated domain (`from`) | `From` E.164 or `MessagingServiceSid` `MG…` | `whatsapp:+…` sender (approved) or `MessagingServiceSid` |
| Success | `202 Accepted` + `X-Message-Id` | `201` + `Sid` `SM…`, status `queued` | `201` + `Sid`, status `queued`/`accepted` |
| Delivery truth | Event Webhook (ECDSA) | Status Callback (`X-Twilio-Signature`) | Status Callback + `read` event |

---

## EMAIL — SendGrid v3 Mail Send

`POST https://api.sendgrid.com/v3/mail/send` · EU data residency: `https://api.eu.sendgrid.com/v3/mail/send`
· `Authorization: Bearer <SENDGRID_API_KEY>` · `Content-Type: application/json` · success is **`202
Accepted`** (async — no body; the message id is in the `X-Message-Id` response header, and delivery
truth comes later via the Event Webhook).

### Raw email (content inline)

```jsonc
{
  "personalizations": [
    {
      "to": [{ "email": "recipient@example.com", "name": "Maria Santos" }],
      "subject": "Registration received · data under review"
    }
  ],
  "from": { "email": "noreply@example.com", "name": "Example" },   // MUST be a verified sender / authenticated domain
  "reply_to": { "email": "support@example.com" },
  "content": [
    { "type": "text/plain", "value": "We received your registration..." },   // send text AND html — deliverability
    { "type": "text/html",  "value": "<p>We received your registration...</p>" }
  ]
}
```

### Dynamic template

A template id begins with **`d-`** followed by 62 hex chars. The per-recipient data goes in
`dynamic_template_data` (Handlebars: `{{firstName}}`, `{{#if}}`). Do **not** send `subject`/`content`
when using a dynamic template — the template owns them.

```jsonc
{
  "from": { "email": "noreply@example.com", "name": "Example" },
  "template_id": "d-abc0123...def",
  "personalizations": [
    {
      "to": [{ "email": "recipient@example.com" }],
      "dynamic_template_data": {          // ONLY what the template needs — never a full customer record (LGPD)
        "firstName": "Maria",
        "acceptUrl": "https://app.example.com/invite/7f3a...",
        "expiresAt": "30/07/2026"
      }
    }
  ]
}
```

> **Design choice:** a notification module can either **(a)** render templates in-repo (e.g. `go:embed`)
> and send *inline* `content`, or **(b)** move rendering to SendGrid dynamic templates. **(a) is a good
> default** — templates stay versioned in git, a broken template fails at startup, and the adapter stays
> provider-neutral. Choose (b) only if the team wants SendGrid's template UI, and record that decision.

Useful optional fields (full catalog in `references/sendgrid-email.md`): `categories` (analytics,
map to `template_key`), `custom_args` (echoed on every webhook event — carry your `notification_id`
here for reconciliation), `send_at` (unix, scheduled up to ~72h), `attachments` (base64), `asm`
(unsubscribe group), `mail_settings.sandbox_mode` (validate without delivering — great for tests, but
it answers **`200`, not `202`**, and does **not** validate the sender; see `references/sendgrid-email.md` §6),
`batch_id`. **`custom_args: { "notification_id": "<uuid>" }` is the recommended correlation hook** so
Event Webhook events map straight back to the outbox row without PII.

**Deliverability is table stakes:** authenticate your sending domain (DKIM + SPF) and set up link
branding. An unauthenticated domain lands in spam. See `references/sendgrid-email.md` → Deliverability.

---

## SMS — Programmable Messaging

`POST https://api.twilio.com/2010-04-01/Accounts/{AccountSid}/Messages.json` · Basic auth
`AccountSid:AuthToken` (or an **API Key** `SK…`:`secret` — prefer this for sending) · form-encoded ·
success `201` with a `Sid` (`SM…`/`MM…`) and status `queued`/`accepted`.

```text
# application/x-www-form-urlencoded
To=%2B<to-number>          # E.164, url-encoded
From=%2B<from-number>        # a Twilio number in E.164  (OR use MessagingServiceSid instead)
Body=Your offer was covered. Open the app.
StatusCallback=https://api.example.com/webhooks/twilio-status
```

- **`From` vs `MessagingServiceSid` (`MG…`):** a Messaging Service is a **sender pool** with routing,
  fallback, and scaling. With it, Twilio sets status to `accepted` immediately and picks the `From`.
  Prefer it in production; a bare `From` is fine for a single number. Pass **one** of the two.
- **Status lifecycle:** `accepted → queued → sending → sent → delivered | undelivered | failed`
  (WhatsApp adds `read`). `sent` ≠ `delivered` — only the **Status Callback** confirms delivery;
  `undelivered`/`failed` carry an `ErrorCode`. Map these onto the outbox `status`.
- **MMS:** add `MediaUrl` (publicly reachable `jpeg/jpg/gif/png`, ≤10). US/CA only for MMS.
- **A2P 10DLC (US only):** unregistered US A2P traffic is filtered by carriers — register brand +
  campaign. **Not applicable to BR numbers.** Non-negotiable #10.
- **Opt-out:** carriers auto-handle `STOP`/`SAIR`; a message to an opted-out number returns
  `21610` — that's **permanent** (`failed`, no retry, and suppress).

---

## WhatsApp — Content API

WhatsApp business-initiated messages are **templated**. The flow is: **build a Content template →
submit for WhatsApp approval → send by `ContentSid`**. The hosts differ — templates live on
`content.twilio.com`, sends go through `Messages.json`.

### 1. Create the Content template — `POST https://content.twilio.com/v1/Content`

```jsonc
{
  "friendly_name": "contract_signed_v1",
  "language": "pt_BR",
  "variables": { "1": "Maria", "2": "#4821" },     // sample values for the numbered placeholders
  "types": {
    "twilio/text": { "body": "Hello {{1}}, your contract {{2}} was signed by all parties." }
    // richer types: twilio/media, twilio/quick-reply, twilio/call-to-action, whatsapp/card, whatsapp/authentication
  }
}
// → 201 { "sid": "HXxxxxxxxx...", ... }   ContentSid pattern ^HX[0-9a-fA-F]{32}$
```

### 2. Submit for WhatsApp approval — `POST …/v1/Content/{ContentSid}/ApprovalRequests/WhatsApp`

```jsonc
{ "name": "contract_signed", "category": "UTILITY" }   // name: lowercase/underscores; category: UTILITY|MARKETING|AUTHENTICATION
// Poll GET …/v1/Content/{ContentSid}/ApprovalRequests → status: received|pending|approved|rejected (+ rejection_reason)
```

Approval is **asynchronous provider review** — you cannot approve at send time (non-negotiable #5).
An account is capped at **6,000 approved templates**.

### 3. Send by ContentSid — `POST …/Messages.json`

```text
To=whatsapp:%2B<to-number>
From=whatsapp:%2B<from-number>      # approved WhatsApp sender  (OR MessagingServiceSid=MG…)
ContentSid=HXxxxxxxxx...
ContentVariables=%7B%221%22%3A%22Maria%22%2C%222%22%3A%22%234821%22%7D   # JSON {"1":"Maria","2":"#4821"}, url-encoded
StatusCallback=https://api.example.com/webhooks/twilio-status
```

**Variable rules for approved WhatsApp templates** (Twilio-enforced): no newlines inside a variable,
variables must be sequential (`{{1}}`,`{{2}}`,…), two variables can't be adjacent (need a literal char
between them), and you must supply every placeholder. See `references/programmable-messaging-sms-whatsapp.md`.

- **24-hour session window:** inside a window opened by a user's inbound message you may send *free-form*
  (`Body`); **outside** it you **must** use an approved `ContentSid` — else error **63016**
  (non-negotiable #5).
- **WhatsApp sandbox:** for dev, `From=whatsapp:+14155238886` after joining the sandbox — **never**
  legally/operationally equivalent to an approved production sender; keep them impossible to confuse.

---

## WEBHOOKS & SIGNATURES (summary — full code in `references/webhooks-and-signatures.md`)

Delivery truth arrives via webhooks. **Verify the signature first (non-negotiable #2), then reconcile.**

- **SendGrid Event Webhook (email):** one HTTPS endpoint receives a JSON **array** of events
  (`processed`, `delivered`, `open`, `click`, `bounce`, `dropped`, `spamreport`, `unsubscribe`,
  `deferred`). Enable **Signed Event Webhook** → SendGrid generates an **ECDSA** key pair and posts
  `X-Twilio-Email-Event-Webhook-Signature` + `X-Twilio-Email-Event-Webhook-Timestamp`. Verify the
  ECDSA signature over `timestamp + rawBody` with the **verification key** using the SDK
  `EventWebhook` helper. Your `custom_args.notification_id` rides on every event → map back to the row.
  **An empty verification key is a configuration error, never a bypass** (with the feature off, the
  settings endpoint answers `200` with an empty `public_key`).
- **Twilio Status Callback (sms/whatsapp):** Twilio POSTs `MessageStatus`, `MessageSid`, `ErrorCode`
  (form-encoded) to your `StatusCallback` URL, signed with **`X-Twilio-Signature`** (HMAC-SHA1 over the
  full URL + alphabetically-sorted params, keyed by the **Auth Token**; for a JSON body Twilio signs
  the URL with an appended `bodySHA256`). Verify with the SDK `RequestValidator` — **do not roll your
  own HMAC**. Behind a proxy/SSL termination, reconstruct the **public** URL or validation fails.
- **Receiver rules (both):** the endpoint must be **reachable from the public internet** (an
  internal-only or token-gated route receives nothing); reject on signature mismatch; be
  **idempotent** (providers redeliver); keep a `default` branch for unknown event types; acknowledge
  `2xx` only after the state write succeeds (answering `500` on a failed write lets the provider retry).

---

## TWILIO VERIFY (OTP) — read the caveat first

Twilio **Verify** sends+checks one-time passcodes over SMS/WhatsApp/email/call
(`POST /v2/Services/{ServiceSid}/Verifications`, then `…/VerificationCheck`). **Login/MFA OTP normally
belongs to your identity provider** — do not route login/2FA through the notification module. Verify is
in scope for *non-auth* OTP (e.g. confirming a payout phone number). Details in
`references/programmable-messaging-sms-whatsapp.md` → Verify.

---

## ERRORS & RATE LIMITS

- **SendGrid:** `202` = accepted (not delivered). `400/401/403` = your request (bad field, key,
  scope) — permanent. `413` payload too large. `429` rate-limited — **`mail/send` returns no
  rate-limit headers at all**, so back off blind (exponential + jitter), there is no
  `X-RateLimit-Reset` to honor there. `5xx` = transient. Bounces/blocks arrive **later** via the
  Event Webhook, not the send response.
- **Twilio:** HTTP `201` on accept; the **`ErrorCode`** in the resource/callback is where failures
  surface. Common: `21211` invalid `To`, `21610` recipient opted out (permanent — suppress), `21612`
  unreachable carrier, `63016` WhatsApp free-form outside session (use a template), `30007`/`30008`
  carrier filtered/unknown (US A2P registration), `20429` too many requests (back off), `20003` auth.
- **Classify for the outbox:** transient (timeout, `429`/`20429`, `5xx`) → retry with backoff;
  permanent (validation `4xx`, `21610` opt-out, invalid number) → `failed`, no retry, and suppress the
  recipient where the code says so. The exact code→classification table is in the references.
- **Error bodies are PII-sensitive:** SendGrid's flat `errors[]` list carries `message` + `field` (a JSON
  path, safe to log); never log the value it points at.

---

## TESTING & MOCKS

- Contract-test adapters against a mock HTTP server (WireMock, `httptest.Server`) returning `202`
  (SendGrid), `201` (Twilio), `429`, `400` and `5xx`; assert the transient/permanent classification.
- Mocks drift from reality: a stub that returns `202` hides that SendGrid `sandbox_mode` answers `200`.
  Prove the real-API assumptions once against a live account (sandbox mode for payload/credential
  checks; it does not prove sender legitimacy or deliverability).
- Webhooks: a golden signed request → success; tampered body or signature → rejected; duplicate event →
  a single reconcile; an empty verification key → rejected.
- Never present a sandbox send (SendGrid `sandbox_mode`, Twilio WhatsApp sandbox) as a delivered notification.

---

## INTEGRATING INTO A NOTIFICATION MODULE (Go hex/clean)

Full blueprint (port interfaces, the SendGrid `Mailer` adapter, the Twilio `Messenger` adapter, DTO
mapping, error classification, retry/backoff, idempotency, signature-verifying webhook handlers,
config, tests, and DI wiring) is in `references/go-integration.md`. Essentials:

- **Port (application owns it):** `port.Mailer` with `Send(ctx, msg) (ProviderMessageID, error)`; add a
  **`sendgrid`** impl in `internal/adapter/outbound/mail/sendgrid.go` selected by config. For SMS/
  WhatsApp, define `port.Messenger` (`SendSMS`, `SendWhatsApp`) and a `twilio` adapter under
  `internal/adapter/outbound/messaging/`.
- **Adapter is the only SDK holder:** `github.com/sendgrid/sendgrid-go` /
  `github.com/twilio/twilio-go` live here, nowhere else. Map provider DTOs ↔ domain; classify errors
  transient/permanent here so the worker just retries or fails. Compile-time interface checks.
- **Inbound webhooks (`internal/adapter/inbound/http`):** two handlers (e.g. `/webhooks/sendgrid`,
  `/webhooks/twilio-status`). Verify signature on the **raw body** → reconcile idempotently
  (`notifications_sent.status`/`provider_message_id`) → `2xx`. They must be reachable by the provider.
- **Resilience:** per-request timeout, jittered backoff on `429`/`5xx` (the outbox worker provides the
  loop — the adapter just returns a *transient* vs *permanent* error), idempotency via the unique
  `idempotency_key`.
- **Config:**
  ```yaml
  mail:
    provider: sendgrid       # sendgrid | noop (staging/tests)
    from: "Example <noreply@example.com>"
  sendgrid:
    api_key: ""              # from the secret store (Mail-Send-scoped)
    eu_residency: false      # true → api.eu.sendgrid.com
  messaging:
    provider: twilio
    account_sid: ""
    api_key_sid: ""          # prefer API Key over Auth Token for sending
    api_key_secret: ""       # secret store
    auth_token: ""           # needed to VALIDATE inbound X-Twilio-Signature (secret store)
    messaging_service_sid: ""
    status_callback_url: ""
  ```

---

## COMPLIANCE & PII (LGPD)

- **LGPD:** recipient email/phone, message body, and template data are personal data — keep them out of
  logs/traces (non-negotiable #3), send only what the template needs, and remember Twilio/SendGrid are
  **US sub-processors** (international transfer — non-negotiable #9). Define retention for your
  notification table and an erasure hook that anonymizes recipient/payload columns.
- **Sender identity:** email `from` must be a verified sender / authenticated domain; WhatsApp sender
  must be approved. Sandbox senders are for wiring and tests only.
- **Auditability:** record per notification the channel, provider message id, and the delivery event
  timeline (from verified webhooks) — **without** the personal data — so a send can be reconciled
  without re-fetching PII.
- **Auth codes are the identity provider's:** never route password recovery / MFA / login OTP through
  the notification module.

---

## ANTI-PATTERNS

| Anti-pattern | Why it hurts | Do instead |
|--------------|--------------|------------|
| Calling SendGrid/Twilio inline in a request handler | Provider outage breaks the business flow | Enqueue to the outbox; the worker calls the provider |
| Trusting a webhook without verifying the signature | Anyone can forge delivery state | SDK verifier on the raw body; reject on mismatch |
| Treating an empty SendGrid verification key as "skip verification" | Endpoint becomes writable by anyone | Empty key = configuration error, fail closed |
| Hand-rolling the HMAC/ECDSA check | Subtle URL/param/DER bugs | Use the SDK helper |
| Validating `X-Twilio-Signature` against the internal URL | False failures behind a proxy/TLS termination | Reconstruct the public URL Twilio called |
| Treating only `202` as success | `sandbox_mode` answers `200`; every sandbox send looks failed | Accept `2xx` appropriately, assert per environment |
| Free-form WhatsApp outside the 24h window | Error 63016 | Approved `ContentSid` + `ContentVariables` |
| Logging recipient, phone, body or template data | LGPD exposure | Log `notification_id`, template key, provider message id |
| Full-access SendGrid key / root Auth Token in pods | Leak = account takeover | Mail-Send-only key; Twilio API Key `SK…`; rotate |
| Trusting a scope list as proof of least privilege | The views disagree with enforcement | Probe endpoints and assert `2xx`/`403` |
| Retrying permanent errors (`21610`, `21211`, `400`) | Burns rate budget, double-annoys users | Classify; `failed` + suppress where implied |
| Detached goroutine after answering `200` to a webhook | Batch lost on shutdown; provider never resends | Reconcile synchronously, idempotently; `500` on failure |
| Webhook route behind an authenticated gateway | Provider gets `401`, no events ever | Public route with its own carve-out; signature is the auth |
| Routing login/MFA OTP through the notification module | Wrong ownership, wrong audit trail | Identity provider |
| Copying US A2P 10DLC steps for BR numbers (or skipping them for US) | Wasted effort / carrier filtering | Match the regime to the destination country |

---

## PRE-DONE CHECKLIST

- [ ] Adapter behind `port.Mailer` / `port.Messenger`; compile-time interface check present.
- [ ] SDK imports confined to the adapter packages; architecture test green.
- [ ] Errors classified transient/permanent; worker retry/backoff honored; no error reaches the caller.
- [ ] Idempotency via the outbox `idempotency_key`; provider message id persisted on success.
- [ ] Webhook handlers verify signature on the raw body, reject on mismatch/empty key, reconcile idempotently.
- [ ] Webhook routes reachable by the provider (public route, own edge carve-out, no bearer requirement).
- [ ] Secrets from a secret store; SendGrid key Mail-Send-only; Twilio API Key for sending; nothing in repo/config.
- [ ] No recipient/phone/body/template-data in logs or traces.
- [ ] WhatsApp business-initiated sends use an approved `ContentSid` outside the 24h window.
- [ ] Domain authentication (DKIM/SPF) in place before go-live; `noop` provider kept for staging/tests.
- [ ] Mock contract matches real-API behavior (`sandbox_mode` → `200`, no rate-limit headers on `mail/send`).

---

## REFERENCES

- `references/sendgrid-email.md` — full Mail Send field catalog (personalizations, attachments,
  categories, custom_args, send_at, asm/suppression, mail_settings/sandbox, EU residency), dynamic
  templates + Handlebars, API key scopes, deliverability (domain auth/DKIM/SPF/link branding), the
  Event Webhook event catalog + **ECDSA verification code** (Node/Python/Go), errors, and SDK snippets.
- `references/programmable-messaging-sms-whatsapp.md` — Messages resource full params, Messaging
  Services, the status lifecycle + Status Callback, **A2P 10DLC** registration, the **Content API**
  (create/approve/send), content types, `ContentVariables` rules, the WhatsApp 24h window + sandbox,
  opt-out, the **error-code → transient/permanent** table, **Verify** (OTP), and SDK snippets.
- `references/webhooks-and-signatures.md` — both signature schemes with copy-pasteable verification
  code (Go/Node/Python), SendGrid event payloads, Twilio status-callback + inbound-message payloads,
  and receiver best practices (idempotent, dedupe, public reachability).
- `references/go-integration.md` — the Go Hexagonal/Clean blueprint: `port.Mailer` + `port.Messenger`,
  the SendGrid and Twilio adapters, error classification, the outbox-worker fit, signature-verifying
  inbound handlers, config, tests, and DI wiring.

**Official documentation (verify against these — the API evolves):**

- Twilio docs root: https://www.twilio.com/docs
- SendGrid Mail Send v3: https://www.twilio.com/docs/sendgrid/api-reference/mail-send/mail-send
- SendGrid dynamic templates: https://www.twilio.com/docs/sendgrid/ui/sending-email/how-to-send-an-email-with-dynamic-templates
- SendGrid Event Webhook security (ECDSA): https://www.twilio.com/docs/sendgrid/for-developers/tracking-events/getting-started-event-webhook-security-features
- Programmable Messaging — Message resource: https://www.twilio.com/docs/messaging/api/message-resource
- Messaging Services: https://www.twilio.com/docs/messaging/services
- A2P 10DLC: https://www.twilio.com/docs/messaging/compliance/a2p-10dlc
- Content API resources: https://www.twilio.com/docs/content/content-api-resources
- Send templates (Content Template Builder): https://www.twilio.com/docs/content/send-templates-created-with-the-content-template-builder
- WhatsApp notification templates: https://www.twilio.com/docs/whatsapp/tutorial/send-whatsapp-notification-messages-templates
- Twilio webhook security (X-Twilio-Signature): https://www.twilio.com/docs/usage/webhooks/webhooks-security
- Twilio Verify: https://www.twilio.com/docs/verify/api
- SDKs — twilio-go: https://github.com/twilio/twilio-go · sendgrid-go: https://github.com/sendgrid/sendgrid-go
