# ClickSign in a Go Service — Hex/Clean Blueprint

> Companion to `SKILL.md`. Load when writing the ClickSign integration inside a Go service that owns
> outbound calls to the provider. Assumes Hexagonal/Clean layering (Go 1.25, Fiber v3, pgx, Viper
> `APP_*` overrides, an architecture test, a high coverage gate). The point: ClickSign's JSON:API details stay in **one** outbound adapter; the domain and
> application layers speak signing concepts only.
>
> Code below is a blueprint to adapt, not a drop-in. Keep the layering law: domain
> imports nothing outward; application imports only domain; the adapter imports both but never leaks
> JSON:API types inward.

## Layer placement

```
internal/
  domain/signing/                     # pure: SigningIntent aggregate, value objects, errors
  application/
    port/signature_gateway.go         # the port the use cases depend on (owned here)
    signingapp/
      create_envelope.go              # use case: intent → gateway calls
      process_event.go                # use case: webhook event → state transition
  adapter/
    inbound/http/
      webhook_clicksign.go            # HMAC verify + 200 + enqueue
    outbound/external/clicksign/
      client.go                       # JSON:API HTTP client (implements port.SignatureGateway)
      dto.go                          # JSON:API request/response structs (private to this pkg)
      errors.go                       # map ClickSign errors[] → domain errors
  infrastructure/
    config/                           # CLICKSIGN_* env binding (Viper)
    di/                               # wire client + use cases
```

The architecture test must still pass: `outbound/external/clicksign` may import
`application/port` and `domain/signing`, never `infrastructure/{di,server}`.

## 1. The port (application owns it)

```go
// internal/application/port/signature_gateway.go
package port

import (
	"context"

	"example.com/svc/internal/domain/signing"
)

// SignatureGateway is the outbound port for an e-signature provider.
// Implemented by the ClickSign adapter. The domain speaks signing concepts, not JSON:API.
type SignatureGateway interface {
	CreateEnvelope(ctx context.Context, e signing.EnvelopeDraft) (signing.EnvelopeID, error)
	AddDocument(ctx context.Context, env signing.EnvelopeID, d signing.Document) (signing.DocumentID, error)
	AddSigner(ctx context.Context, env signing.EnvelopeID, s signing.Signer) (signing.SignerID, error)
	AddRequirement(ctx context.Context, env signing.EnvelopeID, r signing.Requirement) error
	Activate(ctx context.Context, env signing.EnvelopeID) error
}
```

Keep the interface small and consumer-shaped. If a use case needs only `Activate`, consider a
narrower port — but a single cohesive gateway is fine for one provider.

## 2. The adapter (the only place that knows ClickSign)

```go
// internal/adapter/outbound/external/clicksign/client.go
package clicksign

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"time"

	"example.com/svc/internal/application/port"
	"example.com/svc/internal/domain/signing"
)

const contentType = "application/vnd.api+json"

// Compile-time proof the adapter satisfies the port.
var _ port.SignatureGateway = (*Client)(nil)

// Client talks to the ClickSign v3.0 API. baseURL is host + "/api/v3".
type Client struct {
	http    *http.Client
	baseURL string // e.g. https://app.clicksign.com/api/v3
	token   string // access_token — from env, never logged
}

func NewClient(baseURL, token string, httpc *http.Client) *Client {
	if httpc == nil {
		httpc = &http.Client{Timeout: 15 * time.Second}
	}
	return &Client{http: httpc, baseURL: baseURL, token: token}
}

func (c *Client) CreateEnvelope(ctx context.Context, e signing.EnvelopeDraft) (signing.EnvelopeID, error) {
	body := envelopeCreateReq{Data: envelopeData{
		Type: "envelopes",
		Attributes: envelopeAttrs{
			Name: e.Name(), Locale: "pt-BR", AutoClose: true,
			DeadlineAt: e.DeadlineAt().Format(time.RFC3339),
		},
	}}
	var out envelopeResp
	if err := c.do(ctx, http.MethodPost, "/envelopes", body, &out); err != nil {
		return "", fmt.Errorf("clicksign create envelope: %w", err)
	}
	return signing.EnvelopeID(out.Data.ID), nil
}

// do performs a JSON:API request, decodes into out, and maps non-2xx to a domain error.
func (c *Client) do(ctx context.Context, method, path string, in, out any) error {
	var buf bytes.Buffer
	if in != nil {
		if err := json.NewEncoder(&buf).Encode(in); err != nil {
			return fmt.Errorf("encode request: %w", err)
		}
	}
	req, err := http.NewRequestWithContext(ctx, method, c.baseURL+path, &buf)
	if err != nil {
		return fmt.Errorf("new request: %w", err)
	}
	req.Header.Set("Authorization", c.token) // header form — keeps token out of URLs/logs
	req.Header.Set("Accept", contentType)
	if in != nil {
		req.Header.Set("Content-Type", contentType)
	}

	resp, err := c.http.Do(req)
	if err != nil {
		return fmt.Errorf("do request: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode >= 400 {
		return mapError(resp) // → ErrRateLimited / ErrValidation / ErrNotFound / …  (errors.go)
	}
	if out != nil {
		if err := json.NewDecoder(resp.Body).Decode(out); err != nil {
			return fmt.Errorf("decode response: %w", err)
		}
	}
	return nil
}
```

`AddDocument`, `AddSigner`, `AddRequirement`, `Activate` follow the same shape against
`/envelopes/{id}/documents`, `/signers`, `/requirements`, and `PATCH /envelopes/{id}`. The JSON:API
request/response structs live in `dto.go`, **unexported**, never returned across the package boundary.

```go
// internal/adapter/outbound/external/clicksign/dto.go (excerpt) — private to this package
type envelopeCreateReq struct{ Data envelopeData `json:"data"` }
type envelopeData struct {
	Type       string        `json:"type"`
	Attributes envelopeAttrs `json:"attributes"`
}
type envelopeAttrs struct {
	Name       string `json:"name"`
	Locale     string `json:"locale"`
	AutoClose  bool   `json:"auto_close"`
	DeadlineAt string `json:"deadline_at,omitempty"`
}
type envelopeResp struct {
	Data struct {
		ID         string `json:"id"`
		Attributes struct {
			Status string `json:"status"`
		} `json:"attributes"`
	} `json:"data"`
}
```

## 3. Error mapping (errors.go)

```go
// Map the JSON:API errors[] envelope to typed domain errors so callers can react
// (back off on 429, surface a validation error, etc.) without seeing JSON:API.
package clicksign

import (
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"time"
)

var (
	ErrRateLimited = errors.New("clicksign: rate limited")
	ErrValidation  = errors.New("clicksign: validation failed")
	ErrNotFound    = errors.New("clicksign: not found")
	ErrUnavailable = errors.New("clicksign: service unavailable")
)

type RateLimitError struct{ ResetAt time.Time }

func (e *RateLimitError) Error() string { return "clicksign: rate limited" }
func (e *RateLimitError) Unwrap() error { return ErrRateLimited }

func mapError(resp *http.Response) error {
	// Do NOT log the body — it may carry PII. Decode for code/pointer only.
	var env struct {
		Errors []struct {
			Code, Title, Detail string
			Status              int
			Source              struct{ Pointer string } `json:"source"`
		} `json:"errors"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&env)

	switch resp.StatusCode {
	case http.StatusTooManyRequests: // 429 — no Retry-After; use X-Rate-Limit-Reset
		reset := time.Now().Add(10 * time.Second)
		if v := resp.Header.Get("X-Rate-Limit-Reset"); v != "" {
			if ts, err := strconv.ParseInt(v, 10, 64); err == nil {
				reset = time.Unix(ts, 0)
			}
		}
		return &RateLimitError{ResetAt: reset}
	case http.StatusUnprocessableEntity:
		return ErrValidation // inspect env.Errors[].Source.Pointer to know which field
	case http.StatusNotFound:
		return ErrNotFound
	case http.StatusServiceUnavailable:
		return ErrUnavailable // often: envelope feature inactive (legacy account)
	default:
		return errors.New("clicksign: request failed status " + strconv.Itoa(resp.StatusCode))
	}
}
```

## 4. Resilience: backoff, retries, idempotency

- **Per-request timeout** on the `http.Client` (e.g. 15s). Always pass `ctx` from the caller.
- **Retry only idempotent failures** — `429` and `5xx`. On `&RateLimitError{}`, sleep until
  `ResetAt` + jitter, then retry (bounded attempts). Never retry a `422`.
- **Idempotent envelope creation:** before `CreateEnvelope`, look up the signing-intent id in a small
  store (`intent_id → clicksign_envelope_id`). If present, reuse it; if absent, create and persist the
  mapping in the same transaction as the intent state. A retry after a network blip must not create a
  second envelope (non-negotiable #5 in `SKILL.md`).
- **Wrap retries around `do`** with a decorator, or use a retry-capable transport — keep it in the
  adapter, not the use case.
- **Allowlist outbound hosts (SSRF).** Backfill calls (`GET /envelopes/{id}/events`) and document
  downloads may surface URLs in response/webhook bodies. Only ever fetch the configured ClickSign
  host (`CLICKSIGN_BASE_URL`) and its known document/S3 hosts — never a URL echoed verbatim from a
  payload. Validate the host before following any provider-supplied link.
- **Pin the TLS floor in-code.** ClickSign requires TLS 1.2; set it on the transport so the floor is
  enforced, not merely assumed: `&http.Client{Timeout: 15*time.Second, Transport: &http.Transport{
  TLSClientConfig: &tls.Config{MinVersion: tls.VersionTLS12}}}`. Never set `InsecureSkipVerify`.

## 5. Inbound webhook handler

```go
// internal/adapter/inbound/http/webhook_clicksign.go
package http

import (
	"github.com/gofiber/fiber/v3"

	"example.com/svc/internal/adapter/inbound/http/webhook" // VerifyContentHmac
)

type ClickSignWebhook struct {
	secret  string                  // CLICKSIGN_HMAC_SECRET
	enqueue func(event string, raw []byte) // async hand-off; survives restarts
}

func (h *ClickSignWebhook) Handle(c fiber.Ctx) error {
	raw := c.Body() // RAW bytes — verify before any decode
	if !webhook.VerifyContentHmac(h.secret, c.Get("Content-Hmac"), raw) {
		return c.SendStatus(fiber.StatusUnauthorized) // 401, log only the fact + Event header
	}
	event := c.Get("Event")
	h.enqueue(event, raw) // do real work off the request path
	return c.SendStatus(fiber.StatusOK) // 2xx fast — anything else is read as non-delivery
}
```

The enqueued work runs a `ProcessSignatureEvent` use case that dedupes on (envelope id, event,
occurred_at), maps the event to a domain state transition, persists it, and emits an internal domain
event for the rest of the platform. See `references/webhooks-and-events.md` for the event catalog and
the HMAC details.

## 6. Config (Viper, `APP_*` override)

```yaml
# config/config.yaml
clicksign:
  base_url: "https://sandbox.clicksign.com/api/v3"   # prod: https://app.clicksign.com/api/v3
  # access_token and hmac_secret come ONLY from env — never commit them
```

```
APP_CLICKSIGN_BASE_URL      → clicksign.base_url
CLICKSIGN_ACCESS_TOKEN      → access_token   (env-only; bind explicitly, keep out of the YAML)
CLICKSIGN_HMAC_SECRET       → webhook secret (env-only)
```

Bind the two secrets from the environment in the config loader and **fail fast** at startup if either
is empty in a non-sandbox environment.

## 7. Tests (table-driven, high coverage gate)

- **Adapter:** spin an `httptest.Server` returning canned JSON:API responses (201 with an id, 422 with
  an `errors[]` body, 429 with `X-Rate-Limit-Reset`). Assert the request carries both
  `application/vnd.api+json` headers and `Authorization`, and that error mapping yields the right typed
  error. Assert the token never appears in any log buffer.
- **HMAC:** table-driven `VerifyContentHmac` — valid signature passes, tampered body fails, wrong
  secret fails, missing/blank header fails. Use a known (secret, body, digest) triple.
- **Use case:** fake `SignatureGateway` (in-memory) to test `CreateEnvelope`/`ProcessSignatureEvent`
  orchestration and idempotency without network.
- **Archtest:** confirm the domain/application never import the `clicksign` package.

Keep PII out of test fixtures too — use obviously-fake CPFs/names.
