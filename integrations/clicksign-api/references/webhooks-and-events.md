# ClickSign v3.0 — Webhooks, HMAC & Events

> Companion to `SKILL.md`. Load when implementing or reviewing the inbound webhook handler. The
> single most security-sensitive part of the integration: an unverified webhook is an anonymous
> internet `POST` that mutates signature state.

## 1. Webhook CRUD (account-level)

| Operation | Method | Path |
|--|--|--|
| Create | `POST` | `/api/v3/webhooks` |
| List | `GET` | `/api/v3/webhooks` |
| Details | `GET` | `/api/v3/webhooks/{id}` |
| Edit | `PATCH` | `/api/v3/webhooks/{id}` |
| Delete | `DELETE` | `/api/v3/webhooks/{id}` |

Create body:

```jsonc
{
  "data": {
    "type": "webhooks",
    "attributes": {
      "endpoint": "https://integrations.example.com/webhooks/clicksign",  // your HTTPS URL
      "status": "active",                                                // active | inactive
      "events": ["sign", "refusal", "auto_close", "cancel", "deadline"]  // subscribed events
    }
  }
}
```

On creation, ClickSign generates an **HMAC secret** for this webhook. Capture it and store it as
`CLICKSIGN_HMAC_SECRET` (env / secret store, never the repo). It is the only thing that proves a
webhook actually came from ClickSign.

## 2. The `Content-Hmac` signature scheme

Every delivered webhook carries:

| Header | Value | Use |
|--|--|--|
| `Content-Hmac` | `sha256=<hexdigest>` | authenticity proof — `HMAC-SHA256(secret, rawBody)` |
| `Event` | e.g. `sign` | branch without decoding the body |

`<hexdigest>` = lowercase hex of `HMAC-SHA256` over the **raw request body bytes** keyed by the
webhook's secret. Verification = recompute and constant-time compare.

### Verification — the rules

0. **Reject an empty secret outright, in every environment** (sandbox included). An empty
   `CLICKSIGN_HMAC_SECRET` turns HMAC into a keyless MAC that anyone who knows the body can forge.
   Also fail fast at startup if the secret is empty on **any** service that exposes a webhook
   endpoint — not just production.
1. Read the **raw body** first (before any JSON decoding / framework body-parsing that might
   re-serialize and change bytes).
2. Compute `HMAC-SHA256(secret, rawBody)`, hex-encode (lowercase — ClickSign sends lowercase).
3. **Require** the `sha256=` label and strip it. A `Content-Hmac` without that exact prefix is
   unsigned / wrong-algorithm → reject (do not parse the remainder as raw hex).
4. **Constant-time** compare (`hmac.Equal` in Go, `crypto.timingSafeEqual` in Node). Never `==`.
   `hmac.Equal` is safe even when a forged header differs in length — it returns `false` without a
   timing leak, so no length pre-check is needed.
5. On mismatch (or missing/blank header/secret): `401`, log nothing but the fact + the `Event`
   header, drop.
6. Only after a pass: decode and process.

### Go

```go
package webhook

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"strings"
)

// VerifyContentHmac reports whether the Content-Hmac header authenticates rawBody.
// header is the full value, e.g. "sha256=20dbdb06...". secret is CLICKSIGN_HMAC_SECRET.
func VerifyContentHmac(secret, header string, rawBody []byte) bool {
	// An empty secret is a keyless MAC anyone can forge — reject in EVERY environment.
	// (Pair this with a startup fail-fast on empty CLICKSIGN_HMAC_SECRET.)
	if secret == "" {
		return false
	}
	// Require the explicit "sha256=" label; a header without it is unsigned/wrong-algo → reject.
	got, ok := strings.CutPrefix(strings.TrimSpace(header), "sha256=")
	if !ok {
		return false
	}
	got = strings.TrimSpace(got)

	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write(rawBody)
	want := hex.EncodeToString(mac.Sum(nil)) // lowercase hex; ClickSign sends lowercase

	// hmac.Equal is constant-time and safe even if a forged header differs in length
	// (returns false without a timing leak — no length pre-check needed).
	return hmac.Equal([]byte(got), []byte(want))
}
```

In a Fiber v3 handler: read `c.Body()` (raw bytes), `c.Get("Content-Hmac")`, verify, then
`c.SendStatus(200)` immediately and process asynchronously. Reference implementations in PHP, C#,
Node.js, Ruby, and Java are linked from the official webhook-security page.

> The official docs describe the digest loosely as "SHA256 of the body + the secret". In practice this
> is keyed **HMAC-SHA256** (secret as key, body as message), which the code above implements and which
> the official client libraries use. If a verification fails against a real delivery, confirm the exact
> construction against https://developers.clicksign.com/docs/seguranca-de-webhooks and the sample
> libraries before changing the scheme.

## 3. Receiver best practices

- **Respond 2xx fast.** Anything outside 2xx is read as non-delivery; the receiver has a short
  timeout. Do the work off the request path (enqueue → process). A slow handler causes retries and
  duplicate processing.
- **Be idempotent.** ClickSign may redeliver. Dedupe on a stable key — e.g. (envelope id, `Event`,
  event `occurred_at`). Reconciliation must converge whether an event arrives once or thrice.
- **Branch on the `Event` header**, but keep a `default` branch for unknown events — the catalog
  grows. Unknown event ⇒ `200` + log + ignore, never `5xx`.
- **Test with** webhook.site / ngrok before pointing production at your endpoint.
- **Prefer webhooks over polling** to reconcile state — polling burns the rate-limit budget (§ rate
  limits in `SKILL.md`).
- **Never log the payload verbatim** — it carries signer PII. Log the event name + opaque ids.

## 4. Event catalog (commonly used)

Subscribe via the `events` array on the webhook. These are the well-established v3.0 events:

| Event | Meaning |
|--|--|
| `upload` | a document was added to the envelope |
| `add_signer` | a signer was added |
| `add_image` | a rubric/visual mark (e.g. initials) was added |
| `sign` | a signer completed their signature |
| `refusal` | a signer refused to sign |
| `deadline` | the envelope reached its deadline |
| `auto_close` | the envelope auto-finished after all signatures |
| `close` | the envelope was finished (manually closed) |
| `cancel` | the envelope was canceled |
| `document_closed` | a document within the envelope was finalized |
| `update_deadline` | the deadline was changed |

> **This list is the commonly-used set, not a guaranteed-exhaustive enum.** Confirm the exact
> subscribable strings for your account against the live "Eventos" reference
> (https://developers.clicksign.com/docs/envelope-eventos and the webhook reference) before pinning an
> integration to them — and always keep the `default` branch. Document-level vs envelope-level events
> may be queried via the Events API (`/envelopes/{id}/events`, `/documents/{id}/events`) as a backfill
> when a webhook is missed.

## 5. Reconciliation flow (recommended)

```
ClickSign ──POST──▶ /webhooks/clicksign
                      │ 1. raw body + Content-Hmac + Event headers
                      │ 2. VerifyContentHmac(secret, header, raw) → 401 if false
                      │ 3. 200 OK immediately
                      ▼
                    enqueue {event, raw}           (async; survives a restart)
                      ▼
                    ProcessSignatureEvent use case
                      │ dedupe (envelope_id, event, occurred_at)
                      │ map event → domain state transition
                      │ persist; emit internal domain event for the rest of the platform
                      ▼
                    (on missed/late event) backfill via GET /envelopes/{id}/events
```

Keep the audit trail (environment, ids, event timeline) **without** PII — see the compliance section
in `SKILL.md`.

## References
- Webhook security (HMAC): https://developers.clicksign.com/docs/seguranca-de-webhooks
- Webhooks intro: https://developers.clicksign.com/docs/introducao-a-webhooks
- Webhook best practices: https://developers.clicksign.com/docs/melhores-praticas-webhooks
- Events (envelope): https://developers.clicksign.com/docs/envelope-eventos
- Webhook API reference: https://developers.clicksign.com/reference/webhooks
