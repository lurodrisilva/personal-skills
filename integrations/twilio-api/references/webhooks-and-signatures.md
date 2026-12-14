# Webhooks & Signatures — Reference

Both Twilio surfaces reconcile **delivery truth** back to you via webhooks, and both are
signature-authenticated with **different** schemes. This file has the verification code and the
payloads. **Verify the signature before trusting any payload** (SKILL non-negotiable #2).

The two receivers live in the service's inbound (HTTP) layer:

- `POST /webhooks/sendgrid` — SendGrid Event Webhook (email delivery truth)
- `POST /webhooks/twilio-status` — Twilio Status Callback (sms/whatsapp delivery)

> ⚠️ **Webhook receivers must be reachable from the public internet.** The provider POSTs from outside
> your network. A receiver placed behind an internal-only path, a private ingress or an authenticated
> gateway receives nothing, and the symptom — no events, ever — looks exactly like "the webhook was
> never configured at the provider".
>
> Three things follow:
>
> 1. **Use a public path prefix, not an internal/M2M one.** Internal routes are usually protected by a
>    bearer token the provider cannot send. A dedicated `/webhooks/<provider>` prefix is a good
>    convention; the signature is the authentication.
> 2. **The edge needs its own carve-out.** If an API gateway or ingress attaches an authentication
>    policy to the whole route, the provider takes a `401` at the edge before your pod sees anything.
>    Give the webhook its own route (method `POST`, no auth policy attached). A dedicated hostname does
>    NOT solve this if the policy covers every host of the service.
> 3. **Router-group middleware can be registration-order scoped** (e.g. Fiber v3 `app.Group(prefix, mw)`
>    applies `mw` only to routes registered *after* the call). Never rely on a path prefix to imply
>    authentication; verify the signature inside the handler.

---

## 1. SendGrid Event Webhook — ECDSA

- **What arrives:** a JSON **array** of event objects (batched), `Content-Type: application/json`.
- **Headers:** `X-Twilio-Email-Event-Webhook-Signature` (base64 ECDSA signature) and
  `X-Twilio-Email-Event-Webhook-Timestamp` (unix seconds).
- **Signed message:** `timestamp + rawRequestBody` (string concatenation, exact bytes).
- **Key:** the account **verification (public) key**, shown once when you enable *Signed Event Webhook*
  (Settings → Mail Settings → Event Webhook, or the Webhooks API). Store as
  `SENDGRID_WEBHOOK_VERIFICATION_KEY` in your secret store.
- **Algorithm:** ECDSA over the elliptic curve — **not** Ed25519, **not** HMAC. Use the SDK helper;
  do not hand-roll ASN.1/DER.

Verification code is in `sendgrid-email.md` §8 (Node/Python/Go). The Go handler shape:

```go
func (h *SendGridWebhook) Handle(w http.ResponseWriter, r *http.Request) {
    raw, _ := io.ReadAll(r.Body)                          // raw bytes, before decode
    ok, err := VerifySendGrid(h.verificationKey, raw, r.Header)
    if err != nil || !ok {
        w.WriteHeader(http.StatusUnauthorized); return    // 401 (or 403 — pick one per codebase)
    }
    var events []sendGridEvent
    if err := json.Unmarshal(raw, &events); err != nil {
        w.WriteHeader(http.StatusBadRequest); return      // signed but undecodable ≠ bad signature
    }
    if err := h.reconcile(r.Context(), events); err != nil {
        w.WriteHeader(http.StatusInternalServerError); return  // let the provider retry
    }
    w.WriteHeader(http.StatusOK)
}
```

> **Two deliberate deviations from the "2xx fast, work async" advice below.**
>
> **Status code: pick `401` or `403` for a bad signature and use it everywhere in the codebase.** The
> number matters less than not having two.
>
> **Synchronous, not `go h.reconcile(...)`.** A detached goroutine answers `200` and then loses the
> batch on pod shutdown — the provider marks the events delivered and never resends. That is
> "reported success, did nothing". Answering `500` on a failed write is the durability mechanism, and
> it is safe precisely because the reconcile is idempotent: the retry dedupes on `sg_event_id`. Detach
> only when the work is genuinely long; one statement per event is not.

**Event payload fields:** `email`, `event` (`processed|delivered|open|click|bounce|dropped|
spamreport|unsubscribe|deferred|group_unsubscribe`), `timestamp`, `sg_event_id` (unique — **dedupe
key**), `sg_message_id`, plus your `custom_args` (e.g. `notification_id`). Reconcile:
`delivered→sent(confirmed)`, `bounce/dropped→failed/bounced`, `spamreport/unsubscribe→suppress`.

---

## 2. Twilio Status Callback / inbound — X-Twilio-Signature (HMAC-SHA1)

- **What arrives:** form-encoded POST with `MessageSid`, `MessageStatus`
  (`queued|sent|delivered|undelivered|failed|read`), `To`, `From`, `ErrorCode` (on failure).
- **Header:** `X-Twilio-Signature` (base64 HMAC-SHA1).
- **Signed message (form-encoded):** the **exact request URL** (scheme+host+path+query as Twilio called
  it) with all POST params **appended sorted by key** (`k1v1k2v2…`), HMAC-SHA1 keyed by the **Auth
  Token**, base64. Twilio uses the URL it was configured with — behind a proxy/SSL-termination you must
  reconstruct the **public** URL, or validation fails.
- **JSON bodies:** if you configure a JSON webhook, Twilio instead appends a **`bodySHA256`** query
  param to the URL and signs the URL; validate with the SDK's body variant.
- **Never hand-roll** — use the SDK `RequestValidator` (Twilio's guidance).

```go
// Go — github.com/twilio/twilio-go/client
import twclient "github.com/twilio/twilio-go/client"

func (h *TwilioStatus) Handle(w http.ResponseWriter, r *http.Request) {
    _ = r.ParseForm()
    validator := twclient.NewRequestValidator(h.authToken)          // Auth Token, not API Key
    params := map[string]string{}
    for k := range r.PostForm { params[k] = r.PostForm.Get(k) }
    publicURL := h.publicBase + r.URL.RequestURI()                 // reconstruct the URL Twilio called
    sig := r.Header.Get("X-Twilio-Signature")
    if !validator.Validate(publicURL, params, sig) {               // ValidateBody(url, raw, sig) for JSON
        w.WriteHeader(http.StatusForbidden); return
    }
    // reconcile synchronously (idempotent on (MessageSid, status)); a detached goroutine can lose the event
    if err := h.reconcile(r.Context(), params); err != nil { w.WriteHeader(http.StatusInternalServerError); return }
    w.WriteHeader(http.StatusOK)
}
```

```javascript
// Node — twilio.validateRequest / webhook() middleware
const twilio = require('twilio');
app.post('/webhooks/twilio-status',
  twilio.webhook(process.env.TWILIO_AUTH_TOKEN),   // 403s automatically on bad signature
  (req, res) => { res.sendStatus(200); enqueueReconcile(req.body); });
```

```python
# Python — twilio.request_validator
from twilio.request_validator import RequestValidator
validator = RequestValidator(os.environ['TWILIO_AUTH_TOKEN'])
valid = validator.validate(public_url, request.form, request.headers.get('X-Twilio-Signature', ''))
if not valid:
    return ('', 403)
```

**Reconcile:** key on `(MessageSid, MessageStatus)` for idempotency; map `delivered→confirmed`,
`undelivered/failed→failed` + classify `ErrorCode` (see `programmable-messaging-sms-whatsapp.md` §8),
`read→` optional read receipt.

---

## 3. Receiver best practices (both schemes)

1. **Verify over the raw bytes, before decode.** Buffer the raw body; verify; only then unmarshal.
2. **Reject on mismatch** — an unverified webhook is an anonymous internet POST mutating delivery
   state. `401` or `403` is defensible (the SDK examples above emit `403`); two different answers in one repo is not.
   **And an absent key must reject too.** SendGrid returns `200` with `public_key:""` when Signed
   Event Webhook is off — not `404` — so "no key" is a state you WILL encounter. Treating it as
   "nothing to verify" is how the endpoint becomes writable by anyone.
3. **Respond `2xx` fast, work async.** Providers have short timeouts and retry non-2xx; do the DB
   reconcile off the request path.
4. **Idempotent + dedupe.** Providers redeliver. SendGrid: dedupe on `sg_event_id`. Twilio: key on
   `(MessageSid, status)`. A duplicate must be a no-op.
5. **`default` branch for unknown event/status.** New event types appear; log-and-ignore, never `5xx`.
6. **No PII in logs.** Log `notification_id`/provider message id + event — never `email`/`To`/`Body`
   (SKILL non-negotiable #3).
7. **Timestamp/replay window (SendGrid).** Optionally reject events whose
   `X-Twilio-Email-Event-Webhook-Timestamp` is far outside tolerance to blunt replay.
8. **Reconstruct the real URL (Twilio).** Behind an ALB/ingress doing SSL termination, sign against the
   externally-visible `https://…` URL, not the internal one — the #1 cause of false signature failures.
