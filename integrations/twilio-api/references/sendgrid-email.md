# SendGrid v3 Email — Reference

Deep reference for **Twilio SendGrid** transactional email (the primary channel). The spine
(`SKILL.md`) has the invariants and the essential shapes; this file is the exhaustive catalog.

> Verified against vendor docs in mid-2026. Current SDKs: `@sendgrid/mail` **8.1.6** (Node), `sendgrid` **6.12.5** (Python),
> `github.com/sendgrid/sendgrid-go` **v3.16.1** (Go). Host `https://api.sendgrid.com`; EU data
> residency `https://api.eu.sendgrid.com`. Always re-check the changelog before pinning behavior.

## Table of contents

1. Auth & API keys
2. Mail Send request — full field catalog
3. Dynamic templates & Handlebars
4. Correlation, categories, custom args
5. Scheduling, batching, cancel
6. Suppressions, unsubscribe groups, sandbox
7. Deliverability (domain auth / DKIM / SPF / link branding)
8. Event Webhook — events + ECDSA verification
9. Errors
10. SDK snippets (Node / Python / Go)

---

## 1. Auth & API keys

- **Header:** `Authorization: Bearer <SENDGRID_API_KEY>`. There is no Basic-auth path for v3.
- **Scopes:** create the key with **Restricted Access → Mail Send only** for a sending service. A
  Full-Access key in a pod is an unnecessary blast radius. Separate keys per environment; rotate.
- **Key hygiene:** secret store → environment variable (e.g. `SENDGRID_API_KEY`). Never in the
  repo or config files (SKILL non-negotiable #4). Twilio/SendGrid have **no** workload-identity/IAM path (unlike AWS SES).
- **EU residency:** for EU processing, both create the key in the EU region **and** send to
  `api.eu.sendgrid.com`. Mixing a global key with the EU host (or vice-versa) 401s.

## 2. Mail Send request — full field catalog

`POST /v3/mail/send` · `Content-Type: application/json` · success **`202 Accepted`**, empty body,
message id in the **`X-Message-Id`** response header.

```jsonc
{
  // REQUIRED: at least one personalization, each with at least one recipient
  "personalizations": [
    {
      "to":  [{ "email": "a@example.com", "name": "A" }],
      "cc":  [{ "email": "b@example.com" }],           // optional
      "bcc": [{ "email": "audit@example.com" }],        // optional
      "subject": "Overrides the top-level subject",     // omit when using a dynamic template
      "dynamic_template_data": { "firstName": "Maria" },// dynamic templates only
      "substitutions": { "%name%": "Maria" },           // LEGACY (non-dynamic) templates only
      "headers": { "X-Custom": "v" },
      "send_at": 1735689600,                            // per-personalization schedule (unix, UTC)
      "custom_args": { "notification_id": "uuid" }      // merged with top-level; echoed on webhooks
    }
    // up to 1000 personalizations per request; each is an independent send
  ],
  "from":     { "email": "noreply@example.com", "name": "Example" },   // REQUIRED, verified sender/domain
  "reply_to": { "email": "support@example.com" },                    // OR reply_to_list[]
  "subject":  "Top-level subject (fallback)",
  "content": [                                          // REQUIRED unless template_id is set
    { "type": "text/plain", "value": "Plain body" },    // send text/plain FIRST, then text/html
    { "type": "text/html",  "value": "<p>HTML body</p>" }
  ],
  "template_id": "d-abc...def",                         // dynamic (d-) or legacy template
  "attachments": [
    { "content": "<base64>", "type": "application/pdf", "filename": "contract.pdf", "disposition": "attachment" }
  ],
  "categories": ["onboarding_submitted"],               // ≤10, ≤255 chars each — analytics buckets
  "custom_args": { "env": "staging" },                  // ≤10kB total across the message
  "send_at": 1735689600,                                // whole-message schedule
  "batch_id": "<batch>",                                // groups sends for a single cancel/pause
  "asm": { "group_id": 123, "groups_to_display": [123, 456] },   // unsubscribe group
  "ip_pool_name": "transactional",
  "mail_settings": {
    "sandbox_mode": { "enable": true },                 // validate WITHOUT delivering (tests)
    "bypass_list_management": { "enable": false }       // careful: skips suppression — critical mail only
  },
  "tracking_settings": {
    "click_tracking": { "enable": true, "enable_text": false },
    "open_tracking":  { "enable": true }
  }
}
```

**Rules that bite:**
- Provide **`content` OR `template_id`** — not neither. With a dynamic template, don't send
  `subject`/`content` (the template owns them; a stray `subject` overrides the template subject).
- `content` order matters: **`text/plain` before `text/html`** or you get a 400.
- A recipient email that appears in more than one personalization → 400 (SendGrid dedupes strictly).
- `from` must be a **verified single sender** or an **authenticated domain**. Unverified → 403.

## 3. Dynamic templates & Handlebars

- Template id: **`d-`** + 62 hex. Data source: `personalizations[].dynamic_template_data`.
- Handlebars in the template: `{{firstName}}`, `{{#if amount}}…{{/if}}`, `{{#each items}}…{{/each}}`,
  `{{formatDate expiresAt}}`. Use triple-stache `{{{html}}}` only for trusted HTML (XSS risk).
- Legacy (non-dynamic) templates use `substitutions` with `%tokens%` — different mechanism; don't mix.
- **Guidance:** a sound default is rendering templates in-repo (versioned in git, e.g. `go:embed`) and
  sending *inline* `content` — it keeps the "broken template fails at startup" guarantee and keeps the
  adapter provider-neutral. Choose dynamic templates only if the team wants SendGrid's template UI, and
  record that decision.

## 4. Correlation, categories, custom args

- **`custom_args`** are echoed on **every** Event Webhook event for the message. Put
  `{ "notification_id": "<outbox-uuid>" }` here → reconcile delivery events back to the row with **no
  PII** in the webhook. This is the recommended correlation hook.
- **`categories`** are analytics buckets (Stats API, filters). Map to `template_key`
  (`onboarding_submitted`, `contract_signed`, …) for per-template delivery/open/bounce dashboards.
- `X-Message-Id` (send response header) is the message id; webhook events carry `sg_message_id`
  (a superset string) — normalize by splitting on `.` if you key on it, or just key on `custom_args`.

## 5. Scheduling, batching, cancel

- `send_at` (unix UTC) schedules up to ~72h out; per-personalization or whole-message.
- `batch_id` (create via `POST /v3/mail/batch`) groups scheduled sends so you can **cancel/pause** them
  via `POST /v3/user/scheduled_sends` before `send_at`. Useful for "cancel the reminder if X happens".

## 6. Suppressions, unsubscribe groups, sandbox

- SendGrid keeps **global unsubscribes, group unsubscribes, bounces, blocks, spam reports** — a
  suppressed recipient is silently dropped (visible as a `dropped` webhook event, reason `suppressed`).
- **`asm.group_id`** attaches an unsubscribe group so recipients opt out of a *category*, not all mail.
  Mirror your own opt-out categories, but remember **critical/legal notices may ignore opt-out** —
  for those, suppress at enqueue in your own module, not via SendGrid ASM.
- **`mail_settings.sandbox_mode.enable = true`** validates the request **without delivering** — ideal
  for contract tests and the `noop`-adjacent path. Three facts verified against a live account
  that contradict the obvious reading:
  - **It returns `200`, NOT `202`.** Code that treats only `202` as success will classify every
    sandbox send as a failure. This is exactly how a mailer dead-letters every
    notification when switched from a mock to the real API — a mock stub that returns `202` keeps the mock path green.
  - **It does NOT validate the sender.** A `from` on a domain with no authentication returns `200`
    just like an authenticated one. Sandbox proves the credential and the payload shape; it does not
    prove sender legitimacy or deliverability.
  - **It does prove auth:** an invalid API key still returns `401` in sandbox mode. And it leaves no
    trace — sandbox requests appear in neither `GET /v3/messages` nor `GET /v3/stats`.

## 7. Deliverability (domain auth / DKIM / SPF / link branding)

Non-optional for a fintech sender:
- **Domain authentication** (DKIM + SPF) for your sending domain — if another provider (e.g. SES)
  already authenticates the same domain, track both sets of DNS records. SendGrid gives CNAMEs; add them.
- **Link branding** so tracked links use your own domain, not `sendgrid.net`.
- **DMARC** aligned once SPF+DKIM pass.
- Send `text/plain` + `text/html` (multipart) — text-only-HTML hurts placement.
- Warm dedicated IPs gradually if you use `ip_pool_name`; on shared IPs this is handled for you.

## 8. Event Webhook — events + ECDSA verification

One HTTPS endpoint receives a **JSON array** of event objects (batched). Configure at Settings → Mail
Settings → Event Webhook (or the Webhooks API). Enable **Signed Event Webhook** to get authenticity.

**Event types:** `processed`, `deferred`, `delivered`, `open`, `click`, `bounce`, `dropped`,
`spamreport`, `unsubscribe`, `group_unsubscribe`, `group_resubscribe`. Each event carries `email`,
`timestamp`, `event`, `sg_event_id` (unique — dedupe on this), `sg_message_id`, and your `custom_args`.

```jsonc
[
  { "email": "a@example.com", "event": "delivered", "sg_event_id": "…", "sg_message_id": "…",
    "timestamp": 1735689600, "notification_id": "uuid" },
  { "email": "a@example.com", "event": "bounce", "type": "blocked", "reason": "550 …",
    "sg_event_id": "…", "notification_id": "uuid", "timestamp": 1735689601 }
]
```

**Signature (ECDSA, elliptic curve):** SendGrid posts
`X-Twilio-Email-Event-Webhook-Signature` (base64 ECDSA) and `X-Twilio-Email-Event-Webhook-Timestamp`.
The signed message is `timestamp + rawRequestBody` (concatenated). Verify with the account
**verification (public) key** using the SDK helper — never hand-roll the ASN.1/DER parsing.

> ⚠️ **Fail closed on an empty verification key.** With Signed Event Webhook turned off,
> `GET /v3/user/webhooks/event/settings/signed` returns **`200`** with `{"id":"","public_key":""}` —
> not `404`, not an error (verified against a live account). Code that fetches the key, gets an empty string and
> treats "no key" as "skip verification" turns the endpoint into an unauthenticated `POST` from the
> internet that mutates notification state. An empty public key is a configuration error, never a
> bypass.

```javascript
// Node — @sendgrid/eventwebhook
const { EventWebhook, EventWebhookHeader } = require('@sendgrid/eventwebhook');
function verify(req) {                       // req.rawBody = exact bytes received
  const ew = new EventWebhook();
  const key = ew.convertPublicKeyToECDSA(process.env.SENDGRID_WEBHOOK_VERIFICATION_KEY);
  const sig = req.get(EventWebhookHeader.SIGNATURE());     // X-Twilio-Email-Event-Webhook-Signature
  const ts  = req.get(EventWebhookHeader.TIMESTAMP());     // X-Twilio-Email-Event-Webhook-Timestamp
  return ew.verifySignature(key, req.rawBody, sig, ts);    // true|false
}
```

```python
# Python — from sendgrid
from sendgrid.helpers.eventwebhook import EventWebhook, EventWebhookHeader
def verify(raw_body: bytes, headers) -> bool:
    ew = EventWebhook()
    key = ew.convert_public_key_to_ecdsa(os.environ["SENDGRID_WEBHOOK_VERIFICATION_KEY"])
    sig = headers[EventWebhookHeader.SIGNATURE]      # X-Twilio-Email-Event-Webhook-Signature
    ts  = headers[EventWebhookHeader.TIMESTAMP]      # X-Twilio-Email-Event-Webhook-Timestamp
    return ew.verify_signature(raw_body.decode(), sig, ts, key)
```

```go
// Go — github.com/sendgrid/sendgrid-go/helpers/eventwebhook
import (
    "net/http"
    "github.com/sendgrid/sendgrid-go/helpers/eventwebhook"
)
func VerifySendGrid(pubKey string, raw []byte, h http.Header) (bool, error) {
    ecdsaKey, err := eventwebhook.ConvertPublicKeyBase64ToECDSA(pubKey)
    if err != nil { return false, err }
    sig := h.Get("X-Twilio-Email-Event-Webhook-Signature")
    ts  := h.Get("X-Twilio-Email-Event-Webhook-Timestamp")
    v   := eventwebhook.NewVerifier() // or eventwebhook.VerifySignature(ecdsaKey, raw, sig, ts)
    return v.VerifySignature(ecdsaKey, raw, sig, ts), nil
}
```

**Receiver rules:** verify over the **raw bytes** before JSON decode; `403` on mismatch; `2xx` fast;
dedupe on `sg_event_id`; keep a `default` branch for unknown `event` values. Map
`delivered→sent(confirmed)`, `bounce/dropped→failed/bounced`, `spamreport/unsubscribe→suppress`.

## 9. Errors

| HTTP | Meaning | Outbox action |
|--|--|--|
| 202 | Accepted (NOT delivered) | mark `sent` (delivery confirmed later by webhook) |
| 400 | Bad request (field/content order/dup recipient) | `failed`, no retry — it's a bug, fix it |
| 401 | Bad/absent API key | `failed`; alert (config) |
| 403 | Unverified sender / wrong region / forbidden | `failed`; fix sender/domain/region |
| 413 | Payload too large (attachments) | `failed`; shrink |
| 429 | Rate limited | **retry** — blind exponential backoff (see below) |
| 5xx | SendGrid transient | **retry** with backoff |

> ⚠️ **`POST /v3/mail/send` returns NO rate-limit headers.** Verified against a live account
> : the only non-generic response header is `X-Message-Id` — there is no
> `X-RateLimit-Limit`/`-Remaining`/`-Reset` and no `Retry-After`. "Honor `X-RateLimit-Reset`" is
> unactionable here; backoff must be blind (exponential + jitter). Not probed on other v3 endpoints.

Error body — **not JSON:API**, a flat list, and one `400` reports every problem at once:
`{ "errors": [{ "message": "...", "field": "personalizations.0.to.0.email", "help": "..." }] }`
— `field` is a JSON *path*, not a value, so logging `message`+`field` is PII-safe; logging the value
it points at is not. Discarding the body (`"rejected (status %d)"`) throws away the only actionable
part — a `400` then reaches the operator without saying which field broke.

## 10. SDK snippets

```javascript
// Node — @sendgrid/mail 8.x
const sgMail = require('@sendgrid/mail');
sgMail.setApiKey(process.env.SENDGRID_API_KEY);
await sgMail.send({
  to: 'destino@example.com',
  from: { email: 'noreply@example.com', name: 'Example' },
  templateId: 'd-abc...def',
  dynamicTemplateData: { firstName: 'Maria', acceptUrl: 'https://…' },
  customArgs: { notification_id: outboxId },
});
```

```python
# Python — sendgrid 6.x
from sendgrid import SendGridAPIClient
from sendgrid.helpers.mail import Mail
msg = Mail(from_email=('noreply@example.com', 'Example'), to_emails='destino@example.com')
msg.template_id = 'd-abc...def'
msg.dynamic_template_data = {'firstName': 'Maria', 'acceptUrl': 'https://…'}
msg.custom_args = {'notification_id': outbox_id}
SendGridAPIClient(os.environ['SENDGRID_API_KEY']).send(msg)   # → 202
```

```go
// Go — github.com/sendgrid/sendgrid-go v3.x (used inside the port.Mailer adapter)
import (
    "github.com/sendgrid/sendgrid-go"
    "github.com/sendgrid/sendgrid-go/helpers/mail"
)
m := mail.NewV3Mail()
m.SetFrom(mail.NewEmail("Example", "noreply@example.com"))
m.SetTemplateID("d-abc...def")
p := mail.NewPersonalization()
p.AddTos(mail.NewEmail("", "destino@example.com"))
p.SetDynamicTemplateData("firstName", "Maria")
p.AddCustomArgs("notification_id", outboxID)
m.AddPersonalizations(p)
client := sendgrid.NewSendClient(os.Getenv("SENDGRID_API_KEY"))
resp, err := client.Send(m)   // resp.StatusCode == 202; resp.Headers["X-Message-Id"]
```
