# Programmable Messaging (SMS) + WhatsApp (Content API) — Reference

Deep reference for **Twilio Programmable Messaging** (SMS/MMS) and **WhatsApp** via the **Content API**.
In a Go service these are typically new `port.Messenger` channels behind a notification outbox. The spine
(`SKILL.md`) has the invariants; this file is the catalog.

> Verified against vendor docs in mid-2026. Current SDKs: `twilio` **6.0.2** (Node), `twilio` **9.10.9** (Python),
> `github.com/twilio/twilio-go` **v1.30.9** (Go). Send host `https://api.twilio.com/2010-04-01`;
> Content host `https://content.twilio.com/v1`. Re-check the changelog before pinning behavior.

## Table of contents

1. Auth (Account SID + Auth Token vs API Key)
2. Messages resource — full params (SMS/MMS/WhatsApp)
3. Messaging Services (sender pools)
4. Status lifecycle + Status Callback
5. A2P 10DLC (US) — and why BR differs
6. WhatsApp — the Content API (create → approve → send)
7. WhatsApp 24h session window, sandbox, opt-out
8. Error codes → transient/permanent classification
9. Twilio Verify (OTP) — with the identity-provider caveat
10. SDK snippets (Node / Python / Go)

---

## 1. Auth

- **Basic auth.** Username/password on `api.twilio.com`. Two credential shapes:
  - **Account SID (`AC…`) + Auth Token** — the root secret. Also the key used to **validate inbound
    `X-Twilio-Signature`**, so the webhook receiver needs the Auth Token regardless.
  - **API Key (`SK…`) + Secret** — a scoped, revocable credential. **Prefer this for *sending*** so the
    root Auth Token isn't spread across pods. Create via Console/API; store the secret in your secret store.
- All secrets via a secret store → environment (SKILL non-negotiable #4). No workload-identity/IAM path.

## 2. Messages resource — full params

`POST /2010-04-01/Accounts/{AccountSid}/Messages.json` · `application/x-www-form-urlencoded` ·
success `201` with `sid` (`SM…` SMS, `MM…` MMS) and an initial `status`.

| Param | Notes |
|--|--|
| `To` | **Required.** E.164 (`+5511…`) for SMS/MMS, or a channel address `whatsapp:+5511…`. |
| `From` | Twilio number (E.164) / short code / alphanumeric sender ID / `whatsapp:+…`. **Provide `From` OR `MessagingServiceSid`, not both.** |
| `MessagingServiceSid` | `MG…` — a sender pool (routing, fallback, scale). Twilio picks `From`; status starts `accepted`. |
| `Body` | Text, ≤1600 chars (auto-segmented). Free-form SMS, or free-form WhatsApp **inside** the 24h window. |
| `MediaUrl` | MMS/WhatsApp media — public `jpeg/jpg/gif/png` (and more for WhatsApp), ≤10 URLs. |
| `ContentSid` | `HX…` — send an approved Content template (required for WhatsApp outside the window). |
| `ContentVariables` | JSON string `{"1":"Maria","2":"#4821"}` filling the template placeholders. |
| `StatusCallback` | HTTPS URL Twilio POSTs delivery-status updates to (signed `X-Twilio-Signature`). |
| `ValidityPeriod` | Seconds Twilio keeps trying before giving up (default 14400). |
| `ScheduleType`/`SendAt` | `ScheduleType=fixed` + `SendAt` (ISO-8601) to schedule (requires a Messaging Service). |
| `SmartEncoded` | `true` → replaces unicode look-alikes to avoid accidental UCS-2 segmentation. |

## 3. Messaging Services (sender pools)

A **Messaging Service** (`MG…`) groups senders (numbers, short codes, WhatsApp senders) and adds
sticky sender, geo-matching, fallback, scaler, and opt-out handling. In production, send with
`MessagingServiceSid` instead of a bare `From`:
- status starts at `accepted` (Twilio queues + selects the sender),
- the Service holds the A2P campaign association, default `StatusCallback`, and opt-out keywords,
- one place to add/remove numbers without touching the sending code.

## 4. Status lifecycle + Status Callback

```
accepted → queued → sending → sent → delivered | undelivered | failed
                                        (WhatsApp also emits: read)
inbound messages arrive with status: received
```

- **`sent` ≠ `delivered`.** `sent` means it left Twilio to the carrier; only `delivered` (from the
  Status Callback) confirms the handset. `undelivered`/`failed` carry an **`ErrorCode`**.
- **Status Callback** payload (form-encoded POST to your `StatusCallback`):
  `MessageSid`, `MessageStatus`, `To`, `From`, `ErrorCode` (on failure), `ChannelInstallSid` (WA).
  Signed with `X-Twilio-Signature` — verify with the SDK `RequestValidator` (see
  `webhooks-and-signatures.md`).
- Map onto the outbox: `queued/sending/sent`→ keep `sent`; `delivered`→ confirmed; `undelivered/failed`
  → `failed` + classify the `ErrorCode`; `read`→ optional read receipt.

## 5. A2P 10DLC (US) — and why BR differs

- **A2P 10DLC** = the US carrier regime for application-to-person SMS over 10-digit long codes.
  Requires registering a **Brand** and a **Campaign** (via the Console or the `Usa2p`/TrustHub APIs),
  associated to a Messaging Service. **Unregistered US traffic is filtered** (errors `30007`/`30034`).
- **For Brazil-first audiences:** for BR destinations there is **no 10DLC**; the rich channel is **WhatsApp**,
  and SMS to BR uses long/short codes under **Anatel** rules and Twilio's sender requirements. Don't
  copy 10DLC steps for BR, and don't send unregistered A2P to US numbers. Match the regime to the
  destination country (SKILL non-negotiable #10).

## 6. WhatsApp — the Content API (create → approve → send)

WhatsApp business-initiated messages are **templated**. Templates are Content resources; sends go
through `Messages.json`.

### Create — `POST https://content.twilio.com/v1/Content`

```jsonc
{
  "friendly_name": "cessao_assinada_v1",
  "language": "pt_BR",
  "variables": { "1": "Maria", "2": "#4821" },       // sample values
  "types": {
    "twilio/text": { "body": "Hello {{1}}, your contract {{2}} was signed." }
  }
}
// → 201 { "sid": "HX…" }   pattern ^HX[0-9a-fA-F]{32}$
```

**Content types** (choose per template; some are WhatsApp-specific):

| Type | Purpose |
|--|--|
| `twilio/text` | plain text with `{{n}}` variables |
| `twilio/media` | text + media (`media: ["https://…"]`) |
| `twilio/quick-reply` | up to 3 tappable quick-reply buttons |
| `twilio/call-to-action` | URL / phone-call buttons |
| `twilio/list-picker` | list menu (channels that support it) |
| `whatsapp/card` | header + body + buttons card |
| `whatsapp/authentication` | OTP-style template (copy-code) — but if you already have an identity provider, auth OTP is its job |

Provide multiple types in one Content for graceful degradation (WhatsApp uses the rich type; SMS falls
back to `twilio/text`).

### Approve — `POST https://content.twilio.com/v1/Content/{ContentSid}/ApprovalRequests/WhatsApp`

```jsonc
{ "name": "cessao_assinada", "category": "UTILITY" }
//  name: ^[a-z0-9_]+$   |   category: UTILITY | MARKETING | AUTHENTICATION
```

Poll `GET …/v1/Content/{ContentSid}/ApprovalRequests` → `status: received | pending | approved |
rejected` (+ `rejection_reason`). **Asynchronous provider review** — you can't approve at send time
(SKILL non-negotiable #5). Account cap: **6,000 approved templates**. Edits after submission are
blocked (`PUT` fails once submitted) — create a new version instead.

### Send — `POST …/Messages.json`

```jsonc
To=whatsapp:%2B<to-number>
From=whatsapp:%2B<from-number>          // approved sender  (OR MessagingServiceSid=MG…)
ContentSid=HX…
ContentVariables=%7B%221%22%3A%22Maria%22%2C%222%22%3A%22%234821%22%7D
StatusCallback=https://api.example.com/webhooks/twilio-status
```

**`ContentVariables` rules for approved WhatsApp templates** (Twilio-enforced — sends fail otherwise):
- no newlines inside a variable value,
- placeholders must be **sequential** (`{{1}}`, `{{2}}`, …, no gaps),
- two variables **can't be adjacent** — need a literal character (space) between them,
- **every** placeholder must be supplied.

## 7. WhatsApp 24h window, sandbox, opt-out

- **24-hour session window:** opened by a **user-initiated** inbound message. Inside it you may send
  free-form (`Body`, media). **Outside** it, business-initiated messages **must** use an approved
  `ContentSid` — free-form there returns **`63016`**.
- **WhatsApp sandbox (dev):** join the shared sandbox and send from `whatsapp:+14155238886`. It is
  **not** a production sender — never present a sandbox send as a real, approved notification.
- **Opt-out:** a Messaging Service handles `STOP`/`SAIR`; sending to an opted-out recipient returns
  `21610` (permanent — suppress, no retry).

## 8. Error codes → transient/permanent classification

| Code | Meaning | Class |
|--|--|--|
| `20429` / HTTP 429 | Too many requests | **transient** — back off |
| `20500` / 5xx | Twilio internal | **transient** — retry |
| `21211` | Invalid `To` number | permanent — `failed`, fix data |
| `21408` | Permission to send to region not enabled | permanent — enable geo permissions |
| `21610` | Recipient opted out (STOP) | permanent — `failed` + **suppress** |
| `21612` | Unreachable / cannot route | permanent (often) — `failed` |
| `30007` | Carrier filtered (US A2P / content) | permanent — fix registration/content |
| `30008` | Unknown delivery error | treat as permanent; inspect |
| `30034` | US A2P 10DLC not registered | permanent — register brand/campaign |
| `63016` | WhatsApp free-form outside session window | permanent — send an approved template |
| `63003` / `63005` | WhatsApp channel/sender issues | permanent — fix sender registration |
| `20003` | Authentication failed | permanent — fix credentials/alert |

**Rule:** transient → retry with the outbox backoff; permanent → `failed` (no retry) and suppress where
the code implies opt-out. Never loop on a permanent code — it just burns rate budget.

## 9. Twilio Verify (OTP) — with the identity-provider caveat

> **Login/MFA OTP normally belongs to your identity provider, not the notification module.** Verify is
> documented here for completeness and for *non-auth* OTP use cases (e.g. confirming a phone number);
> for login/MFA, prefer your identity provider.

- Start: `POST https://verify.twilio.com/v2/Services/{ServiceSid}/Verifications` with `To` + `Channel`
  (`sms` | `whatsapp` | `email` | `call`). Twilio owns the code — you never generate/store it.
- Check: `POST …/Services/{ServiceSid}/VerificationCheck` with `To` + `Code` → `status: approved|pending`.
- Verify manages rate limiting, expiry, and channel fallback. Its webhooks are separate (Verify Push).

## 10. SDK snippets

```javascript
// Node — twilio 6.x
const client = require('twilio')(process.env.TWILIO_API_KEY_SID, process.env.TWILIO_API_KEY_SECRET,
                                 { accountSid: process.env.TWILIO_ACCOUNT_SID });
// SMS
await client.messages.create({ to: '+<to-number>',
  messagingServiceSid: process.env.TWILIO_MESSAGING_SERVICE_SID,
  body: 'Sua oferta foi coberta.',
  statusCallback: 'https://api.example.com/webhooks/twilio-status' });
// WhatsApp template
await client.messages.create({ to: 'whatsapp:+<to-number>',
  from: 'whatsapp:+<from-number>',
  contentSid: 'HX…',
  contentVariables: JSON.stringify({ 1: 'Maria', 2: '#4821' }) });
```

```python
# Python — twilio 9.x
from twilio.rest import Client
client = Client(os.environ['TWILIO_API_KEY_SID'], os.environ['TWILIO_API_KEY_SECRET'],
                os.environ['TWILIO_ACCOUNT_SID'])
client.messages.create(to='+<to-number>',
    messaging_service_sid=os.environ['TWILIO_MESSAGING_SERVICE_SID'],
    body='Sua oferta foi coberta.')
client.messages.create(to='whatsapp:+<to-number>', from_='whatsapp:+<from-number>',
    content_sid='HX…', content_variables='{"1":"Maria","2":"#4821"}')
```

```go
// Go — github.com/twilio/twilio-go v1.x (inside the port.Messenger adapter)
import (
    "github.com/twilio/twilio-go"
    api "github.com/twilio/twilio-go/rest/api/v2010"
)
client := twilio.NewRestClientWithParams(twilio.ClientParams{
    Username: os.Getenv("APP_MESSAGING_API_KEY_SID"),      // SK…
    Password: os.Getenv("APP_MESSAGING_API_KEY_SECRET"),
    AccountSid: os.Getenv("APP_MESSAGING_ACCOUNT_SID"),    // AC…
})
// SMS via Messaging Service
p := &api.CreateMessageParams{}
p.SetTo("+<to-number>")
p.SetMessagingServiceSid(os.Getenv("APP_MESSAGING_SERVICE_SID"))
p.SetBody("Sua oferta foi coberta.")
p.SetStatusCallback("https://api.example.com/webhooks/twilio-status")
msg, err := client.Api.CreateMessage(p)   // *msg.Sid, *msg.Status

// WhatsApp template
w := &api.CreateMessageParams{}
w.SetTo("whatsapp:+<to-number>")
w.SetFrom("whatsapp:+<from-number>")
w.SetContentSid("HX…")
w.SetContentVariables(`{"1":"Maria","2":"#4821"}`)
_, err = client.Api.CreateMessage(w)
```
