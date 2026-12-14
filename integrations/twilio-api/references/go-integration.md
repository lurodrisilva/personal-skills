# Go Integration Blueprint — Twilio channels behind a notification module

How to wire SendGrid (email) and Twilio (sms/whatsapp) into a Go service as **outbound adapters
behind the notification module's ports**, following Hexagonal/Clean layering. This is the *how it lives
in the codebase* file; the wire contracts are in the sibling references. Package and type names below
are neutral examples — adapt them to your module layout.

> **Assumed shape:** a `port.Mailer` (impls: the real provider and a `noop`), a Postgres outbox
> (the `notifications_sent` table **is** the queue), and an in-process worker that drains, renders,
> calls the provider, and records `sent/failed` with backoff. You are adding adapters, not a new
> pipeline. Typical stack: an HTTP framework (Fiber/chi/net-http), pgx, viper/env config, structured
> logging, OpenTelemetry, manual DI and an architecture test that guards layering.

---

## 1. Ports (application layer owns them)

`port.Mailer` already exists. Keep its shape; add a SendGrid impl.

```go
// internal/application/port/mailer.go   (impls: sendgrid + noop)
package port

type Mailer interface {
    // Send delivers one already-rendered message. Returns a classified error so the worker
    // knows to retry (transient) or fail (permanent). NEVER returns provider SDK types.
    Send(ctx context.Context, msg OutgoingEmail) (ProviderMessageID, error)
}

type OutgoingEmail struct {
    To            string            // recipient (PII — never logged)
    From          string
    Subject       string
    HTMLBody      string            // rendered in-repo (go:embed)
    TextBody      string
    CorrelationID string            // outbox notification_id → SendGrid custom_args
}
type ProviderMessageID string
```

For SMS/WhatsApp, define a sibling port (same package):

```go
// internal/application/port/messenger.go   (SMS/WhatsApp channels)
type Messenger interface {
    SendSMS(ctx context.Context, m OutgoingSMS) (ProviderMessageID, error)
    SendWhatsApp(ctx context.Context, m OutgoingWhatsApp) (ProviderMessageID, error)
}
type OutgoingSMS struct { To, Body, CorrelationID string }
type OutgoingWhatsApp struct {
    To            string
    ContentSID    string            // HX… approved template
    Variables     map[string]string // {"1":"Maria"} → JSON ContentVariables
    CorrelationID string
}
```

The domain/application speak these types only. The Twilio/SendGrid SDKs never appear above the adapter.

---

## 2. Classified errors (the retry contract)

The outbox worker owns the backoff loop; the adapter's job is to translate a provider outcome into
**transient** (retry) vs **permanent** (fail, no retry). One sentinel pair:

```go
// internal/application/port/errors.go
var (
    ErrTransient = errors.New("notification: transient provider error")   // timeout/429/5xx → retry
    ErrPermanent = errors.New("notification: permanent provider error")   // 4xx/opt-out/invalid → failed
)
// adapters wrap: fmt.Errorf("sendgrid 429: %w", port.ErrTransient)
```

Worker: `errors.Is(err, port.ErrTransient)` → `attempts++`, `next_attempt_at = backoff`; else
`status=failed`. Map provider codes per `sendgrid-email.md` §9 and
`programmable-messaging-sms-whatsapp.md` §8.

---

## 3. SendGrid Mailer adapter

```go
// internal/adapter/outbound/mail/sendgrid.go
package mail

import (
    "github.com/sendgrid/sendgrid-go"
    "github.com/sendgrid/sendgrid-go/helpers/mail"
    "…/internal/application/port"
)

type SendGridMailer struct {
    client *sendgrid.Client
    from   *mail.Email
}

var _ port.Mailer = (*SendGridMailer)(nil)   // compile-time interface check

func NewSendGridMailer(apiKey, fromName, fromEmail, host string) *SendGridMailer {
    req := sendgrid.GetRequest(apiKey, "/v3/mail/send", host) // host: api.sendgrid.com | api.eu.sendgrid.com
    _ = req
    return &SendGridMailer{
        client: sendgrid.NewSendClient(apiKey),  // for EU: sendgrid.NewSendClientWithHost / set host on the request
        from:   mail.NewEmail(fromName, fromEmail),
    }
}

func (m *SendGridMailer) Send(ctx context.Context, msg port.OutgoingEmail) (port.ProviderMessageID, error) {
    v3 := mail.NewV3Mail()
    v3.SetFrom(m.from)
    p := mail.NewPersonalization()
    p.AddTos(mail.NewEmail("", msg.To))
    p.Subject = msg.Subject
    p.AddCustomArgs("notification_id", msg.CorrelationID)  // rides on every webhook event — no PII
    v3.AddPersonalizations(p)
    v3.AddContent(
        mail.NewContent("text/plain", msg.TextBody),      // text FIRST
        mail.NewContent("text/html", msg.HTMLBody),
    )
    resp, err := m.client.SendWithContext(ctx, v3)
    if err != nil {
        return "", fmt.Errorf("sendgrid send: %w", port.ErrTransient) // network/timeout → transient
    }
    switch {
    case resp.StatusCode == 202:
        return port.ProviderMessageID(resp.Headers["X-Message-Id"][0]), nil
    case resp.StatusCode == 429 || resp.StatusCode >= 500:
        return "", fmt.Errorf("sendgrid %d: %w", resp.StatusCode, port.ErrTransient)
    default: // 400/401/403/413
        return "", fmt.Errorf("sendgrid %d: %w", resp.StatusCode, port.ErrPermanent)
    }
}
```

> Never log `resp.Body` verbatim — it echoes the recipient in `errors[].field`. Log `status` + `field`.

---

## 4. Twilio Messenger adapter (SMS/WhatsApp)

```go
// internal/adapter/outbound/messaging/twilio.go
package messaging

import (
    "github.com/twilio/twilio-go"
    api "github.com/twilio/twilio-go/rest/api/v2010"
    "…/internal/application/port"
)

type TwilioMessenger struct {
    client        *twilio.RestClient
    serviceSID    string // MG… (preferred over a bare From)
    statusCbURL   string
    whatsAppFrom  string // whatsapp:+…  (or leave empty and rely on the Messaging Service)
}

var _ port.Messenger = (*TwilioMessenger)(nil)

func (t *TwilioMessenger) SendSMS(ctx context.Context, m port.OutgoingSMS) (port.ProviderMessageID, error) {
    p := &api.CreateMessageParams{}
    p.SetTo(m.To)
    p.SetMessagingServiceSid(t.serviceSID)
    p.SetBody(m.Body)
    p.SetStatusCallback(t.statusCbURL)
    return t.create(p)
}

func (t *TwilioMessenger) SendWhatsApp(ctx context.Context, m port.OutgoingWhatsApp) (port.ProviderMessageID, error) {
    vars, _ := json.Marshal(m.Variables) // {"1":"Maria"}
    p := &api.CreateMessageParams{}
    p.SetTo("whatsapp:" + m.To)
    if t.whatsAppFrom != "" { p.SetFrom(t.whatsAppFrom) } else { p.SetMessagingServiceSid(t.serviceSID) }
    p.SetContentSid(m.ContentSID)
    p.SetContentVariables(string(vars))
    p.SetStatusCallback(t.statusCbURL)
    return t.create(p)
}

func (t *TwilioMessenger) create(p *api.CreateMessageParams) (port.ProviderMessageID, error) {
    msg, err := t.client.Api.CreateMessage(p)
    if err != nil {
        return "", classifyTwilio(err) // inspect *client.TwilioRestError Code/Status → ErrTransient|ErrPermanent
    }
    return port.ProviderMessageID(*msg.Sid), nil
}
```

`classifyTwilio` maps `TwilioRestError.Code`: `20429/20500/5xx`→transient; `21211/21610/63016/30034/…`
→permanent (table in `programmable-messaging-sms-whatsapp.md` §8). On `21610` also flag the recipient
for suppression.

---

## 5. Inbound webhook handlers (signature-gated)

Two routes under the inbound layer, **publicly reachable** (see `webhooks-and-signatures.md` — the provider posts from the internet; the signature is the authentication). Verify signature on the
**raw body** → `200` fast → hand to a `ReconcileDelivery` use case that updates
`notifications_sent.status`/`provider_message_id` idempotently. Full verification code in
`webhooks-and-signatures.md`.

```go
// internal/adapter/inbound/http/handler/notification_webhooks.go
func (h *Webhooks) SendGridEvents(c fiber.Ctx) error {
    raw := c.Body()
    if ok, _ := VerifySendGrid(h.sgKey, raw, c.GetReqHeaders()); !ok {
        return c.SendStatus(fiber.StatusForbidden)
    }
    if err := h.reconcile.SendGridBatch(c.Context(), raw); err != nil { // idempotent, dedupe on sg_event_id
        return c.SendStatus(fiber.StatusInternalServerError)         // let the provider retry
    }
    return c.SendStatus(fiber.StatusOK)
}

func (h *Webhooks) TwilioStatus(c fiber.Ctx) error {
    if !h.twilioValidator.Validate(h.publicURL(c), formMap(c), c.Get("X-Twilio-Signature")) {
        return c.SendStatus(fiber.StatusForbidden)
    }
    if err := h.reconcile.TwilioStatus(c.Context(), formMap(c)); err != nil { // key on (MessageSid, status)
        return c.SendStatus(fiber.StatusInternalServerError)
    }
    return c.SendStatus(fiber.StatusOK)
}
```

---

## 6. Config (viper `APP_*`) + secrets

Secrets via a **secret store → environment** — a **static API key** (Twilio/SendGrid have no
workload-identity/IAM path, unlike AWS SES; SKILL non-negotiable #4).

```yaml
mail:
  provider: sendgrid         # sendgrid | noop (staging/tests)
  from: "Example <noreply@example.com>"
sendgrid:
  api_key: ""                # SENDGRID_API_KEY — Mail-Send-scoped, from the secret store
  host: "api.sendgrid.com"   # api.eu.sendgrid.com for EU residency
  webhook_verification_key: ""  # SENDGRID_WEBHOOK_VERIFICATION_KEY — ECDSA public key
messaging:                   # SMS/WhatsApp
  provider: twilio
  account_sid: ""            # AC…
  api_key_sid: ""            # SK… (prefer over Auth Token for sending)
  api_key_secret: ""         # from the secret store
  auth_token: ""             # needed to VALIDATE X-Twilio-Signature — from the secret store
  messaging_service_sid: ""  # MG…
  whatsapp_from: ""          # whatsapp:+…  (optional if using the service)
  status_callback_url: "https://api.example.com/webhooks/twilio-status"
```

DI selects the impl by `mail.provider`:

```go
// internal/infrastructure/di/container.go
var mailer port.Mailer
switch cfg.Mail.Provider {
case "sendgrid": mailer = mail.NewSendGridMailer(cfg.SendGrid.APIKey, name, email, cfg.SendGrid.Host)
default:         mailer = mail.NewNoop()           // staging/tests
}
```

---

## 7. Tests + archtest

- **Unit:** table-test `Send` against an `httptest.Server` (or an injected round-tripper) returning
  202/429/400 → assert `ProviderMessageID` / `ErrTransient` / `ErrPermanent`. Same for `classifyTwilio`
  over a matrix of `TwilioRestError.Code`.
- **Webhook:** golden signed request → `200`; tampered body/sig → `403`; duplicate event → single
  reconcile (idempotency).
- **No PII in logs:** assert the logger never receives `To`/`Body`/`dynamic_template_data`.
- **Archtest** (an architecture test): the adapter packages
  (`adapter/outbound/mail`, `adapter/outbound/messaging`) may import the SDKs; **domain/application must
  not**. Keep your coverage gate green on the new packages.
- **Contract:** every `port.Mailer` implementation (SendGrid, noop, any other provider) must satisfy the same behavior —
  run one shared Mailer suite against all impls.

---

## 8. Checklist (Definition of Done for a Twilio adapter task)

- [ ] Adapter behind `port.Mailer` / `port.Messenger`; compile-time interface check present.
- [ ] SDK imports confined to `adapter/outbound/…`; archtest green.
- [ ] Errors classified transient/permanent; worker retry/backoff honored; no error reaches the caller.
- [ ] Idempotency via the outbox `idempotency_key`; provider message id persisted on success.
- [ ] Webhook handlers verify signature on raw body, reject on mismatch, reconcile idempotently, `2xx` only after the write.
- [ ] Secrets from a secret store; key scoped (SendGrid Mail-Send / Twilio API Key); nothing in repo/values.
- [ ] No recipient/phone/body/template-data in logs or traces.
- [ ] Provider selection is config-driven; `noop` stays available for staging/tests; changing provider is a recorded decision.
- [ ] WhatsApp sends use an approved `ContentSid` outside the 24h window.
- [ ] Provider-call metrics emitted (e.g. `notification_provider_calls_total{provider="sendgrid|twilio"}`).
