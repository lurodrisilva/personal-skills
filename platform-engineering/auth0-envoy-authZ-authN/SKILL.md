---
name: auth0-envoy-authz-authn
description: 'MUST USE when authoring, reviewing, debugging, or migrating **authentication and authorization at an Envoy Gateway edge with Auth0 as the OIDC / OAuth 2.0 Identity Provider**, and for **service-to-service (machine-to-machine) authentication with Auth0** — covers the Envoy Gateway `SecurityPolicy` CRD (`gateway.envoyproxy.io/v1alpha1`: `jwt.providers[]` with `issuer` / `audiences` / `remoteJWKS` / `claimToHeaders` / `extractFrom` / `recomputeRoute`, `jwt.optional`, `oidc` browser auth-code at the edge, `authorization` with `defaultAction: Deny` and `principal.jwt` `scopes` / `claims` rules, `cors`, `basicAuth`, `extAuth` gRPC/HTTP), policy attachment through `targetRefs` (Gateway / listener `sectionName` / HTTPRoute / route-rule) and its precedence, cross-namespace `ReferenceGrant`, the upstream Gateway API (`GatewayClass`, `Gateway`, `HTTPRoute`, `GRPCRoute`), `EnvoyProxy`, `BackendTrafficPolicy` rate limits keyed on verified identity, `ClientTrafficPolicy` mTLS; the Auth0 side — tenant per environment, APIs (resource servers) and the `audience` that turns an opaque token into an RS256 JWT, the trailing-slash `iss` trap, the four application types (SPA / regular web / native / M2M), Authorization Code + PKCE through Universal Login, M2M `client_credentials` with one client per calling service, `client_grant` scopes per API, the `gty: client-credentials` claim, M2M token caching and renewal before `exp` (Auth0 bills and can quota M2M tokens; 429 on quota), the Credentials Exchange Action, namespaced custom claims set by post-login Actions, RBAC permissions in the access token, refresh token rotation and automatic reuse detection (token family revocation, overlap period, `ferrt` log event), non-rotating refresh tokens for load-test clients, the Resource Owner Password grant (`password` / `password-realm`) restricted to test fixtures and how Bot Detection blocks it, authorization codes leaking through `?code=` in frontend telemetry, tenant-as-code with the Terraform `auth0/auth0` provider (`auth0_resource_server`, `auth0_resource_server_scopes`, `auth0_client`, `auth0_client_grant`, `auth0_action`, `auth0_trigger_actions`, `auth0_role`), the `auth0` CLI and Deploy CLI (`a0deploy`); east-west traffic that bypasses the gateway (re-validate at the upstream, route internal calls through an internal listener, ext_authz, mesh mTLS, NetworkPolicy); and the 401 vs 403 vs CORS-masked-401 debugging table with negative tests (no token → 401, wrong audience → 401, missing scope → 403). Use for: "envoy gateway auth0", "SecurityPolicy jwt", "securitypolicy authorization scopes", "claimToHeaders", "remoteJWKS", "401 from envoy", "CORS error but really 401", "auth0 m2m", "auth0 client credentials", "service to service auth", "machine to machine token", "token caching m2m", "auth0 audience", "opaque access token", "auth0 issuer trailing slash", "auth0 action custom claims", "refresh token rotation", "reuse detection", "ROPG", "password grant test user", "auth0 bot detection", "auth0 terraform", "migrate kong to envoy gateway". File patterns: `*securitypolicy*.yaml`, `SecurityPolicy` / `EnvoyProxy` / `BackendTrafficPolicy` / `ClientTrafficPolicy` manifests, `Gateway` / `HTTPRoute` with an Envoy Gateway class, `auth0*.tf`, `tenant.yaml`, Auth0 `actions/*.js`. Ships read-only `tools/` (`auth0_envoy_guard.py` jwt / oidc-config / probe / lint-policy, the `auth0-envoy-guard` MCP server, a selftest) and four `auth0-envoy-*` subagents. For Kong Gateway in front of Auth0 use the sibling `auth0-kong-authZ-authN` skill.'
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: platform-engineering
  pattern: edge-authn-authz + service-to-service-authn
  platform: envoy-gateway + auth0
  protocol: oidc + oauth2
  stack: envoy-gateway + gateway-api + auth0 + jwks
---

# Auth0 + Envoy Gateway AuthN/AuthZ — Platform Engineer's Playbook

You own the **edge** where every external request enters the API estate, and the
**contracts** services use to call each other. Authentication (who is calling?) and
authorization (may they do this?) are enforced at **Envoy Gateway** against **Auth0** as
the OIDC / OAuth 2.0 Identity Provider. Users arrive with an access token from Universal
Login; services arrive with a machine-to-machine (M2M) token from the
`client_credentials` grant. Both are RS256 JWTs that Envoy verifies locally against the
tenant's JWKS.

This skill is the Envoy Gateway twin of `auth0-kong-authZ-authN`. The Auth0 tenant
design is the same on both; this file repeats only what an Envoy operator needs and adds
the parts the Kong skill does not cover in depth: **service-to-service traffic**,
**refresh-token rotation**, **test-fixture tokens**, and **east-west traffic that never
touches the gateway**.

Facts that could not be verified against current vendor docs are marked **(confirm)**.

**Non-negotiables encoded in this skill:**

1. **The gateway verifies, the upstream decides what is left.** Envoy checks signature,
   `iss`, `aud` and `exp` before the request reaches a service. Services never call Auth0
   on the request path. Coarse authorization (scope per route) belongs at the edge;
   resource-level authorization (does this user own *this* record?) belongs in the
   service. Neither replaces the other.
2. **Verify by JWKS signature, never by introspection.** Auth0 access tokens for a custom
   API are RS256 JWTs. `remoteJWKS` fetches `https://<tenant-domain>/.well-known/jwks.json`,
   caches it and picks up key rotation on its own. Never call `/userinfo` per request — it
   is rate limited and only exists for user profile data.
3. **No key pinning.** Do not put a `kid`, PEM or `localJWKS` copy of the Auth0 keys in a
   manifest. A tenant key rotation must be a non-event at the edge.
4. **Every API has an `audience`, and every token request sends it.** Without `audience`
   on `/authorize` or `/oauth/token`, Auth0 returns an **opaque** token (not a JWT) that
   Envoy rejects with 401. `jwt.providers[].audiences` is mandatory, so a token minted for
   another API is rejected.
5. **`issuer` matches byte for byte, trailing slash included.** Auth0's `iss` is
   `https://<tenant>.<region>.auth0.com/` or `https://<custom-domain>/` — with the slash.
   Drop it and every token gets a 401.
6. **Authorization fails closed.** A `jwt` block alone means *any* valid token for the
   audience passes. Every non-public route gets an `authorization` block with
   `defaultAction: Deny` and an explicit scope/claim rule, or an equivalent check in the
   service that is covered by a test.
7. **A policy only protects what its `targetRefs` resolve to.** A typo in the target
   name, a wrong `kind`, or a cross-namespace reference without `ReferenceGrant` means
   the policy silently does nothing and traffic reaches the upstream unauthenticated.
   Prove attachment with a negative test (no token → 401) after every change.
8. **One M2M client per calling service, one grant per API, minimum scopes.** Never share
   a client secret between services, never give a client `*` scopes, never reuse the
   Management API client for product calls.
9. **Cache M2M tokens until shortly before `exp`.** Auth0 counts (and on some plans
   bills or quotas) every M2M token issued. A service that fetches a token per request
   will hit 429s and the bill. Renew at ~80–90 % of `expires_in`, with jitter.
10. **East-west traffic is not protected by the gateway.** A call from service A to
    service B through a cluster-internal Service skips Envoy Gateway entirely. Pick an
    explicit east-west strategy (see *Service-to-service*) instead of assuming the edge
    covers it.
11. **Public clients use Authorization Code + PKCE, no secret.** SPAs and native apps run
    PKCE through Universal Login and send only a bearer token to the edge. Use
    `SecurityPolicy.oidc` (the gateway drives login) only for server-rendered apps with
    no client SDK.
12. **Refresh tokens rotate for browser and native clients, and one refresh token has
    one owner.** Reusing an already-rotated refresh token revokes the whole token
    family. Load tests and scripts get their own client.
13. **The password grant (ROPG) exists only for test fixtures.** Never in product code.
    Expect Bot Detection and brute-force protection to interfere with it.
14. **Identity headers are written by the gateway only.** Strip client-supplied
    `X-User-*` before `claimToHeaders` writes the verified values.
15. **Secrets by reference, tenant per environment.** OIDC client secrets, M2M secrets
    and htpasswd files live in Kubernetes `Secret`s (or an external secret store) and
    are referenced by name. One Auth0 tenant per environment, so a staging token can
    never be valid in production.

If a manifest, Auth0 configuration or service client violates any of these, flag it
before anything else.

---

## WHEN TO USE THIS SKILL

| Scenario | Use this skill? |
|----------|-----------------|
| Writing or reviewing a `SecurityPolicy` (`jwt`, `authorization`, `cors`, `oidc`, `extAuth`) that trusts Auth0 | **Yes** |
| A service calling another service with an Auth0 M2M token (client credentials) | **Yes** |
| Designing east-west authentication (internal listener, upstream re-validation, mTLS) | **Yes** |
| Auth0 tenant as code with Terraform (APIs, clients, grants, Actions, roles) | **Yes** |
| SPA / mobile login through Universal Login with PKCE, then calling APIs behind Envoy | **Yes** |
| Refresh tokens being revoked unexpectedly, `ferrt` in the Auth0 logs | **Yes** |
| Minting a user token for an e2e or load test without a browser | **Yes** |
| Debugging 401 / 403 / "CORS error" from the gateway | **Yes** |
| Kong Gateway (`openid-connect` plugin, `KongPlugin`, KIC / Kong Gateway Operator) | **No** — use `auth0-kong-authZ-authN` |
| Auth0 in a backend with no gateway (SDK middleware only) | **Partial** — the Auth0 sections and the upstream re-validation section apply |
| Envoy Gateway with another IdP (Okta, Keycloak, Cognito, Entra ID) | **Partial** — the `SecurityPolicy` sections translate; the Auth0 specifics do not |
| Istio `RequestAuthentication` / `AuthorizationPolicy` | **Partial** — same JWT concepts, different CRDs |

---

## ARCHITECTURE — WHERE EACH PIECE LIVES

```
                 ┌──────────────────────────────────────────────────────────┐
                 │ Auth0 tenant (one per environment)                       │
                 │  APIs (resource servers)      Applications               │
                 │   identifier = audience        SPA / native  (PKCE)      │
                 │   RS256, RBAC, permissions     regular web   (secret)    │
                 │   scopes                       M2M per service (CC)      │
                 │  Actions: post-login, credentials-exchange (claims)      │
                 │  /authorize  /oauth/token  /.well-known/jwks.json        │
                 └───────┬──────────────────────────────┬───────────────────┘
          (1) PKCE login │                              │ (2) client_credentials
          + refresh      │                              │     (cached until exp)
                         ▼                              │
 ┌──────────┐  Bearer  ┌────────────────────────────────┴─────┐  X-User-*  ┌──────────┐
 │ Browser /│─────────▶│ Envoy Gateway (north-south)          │───────────▶│ Service A│
 │ mobile   │          │  SecurityPolicy: jwt (JWKS, local)   │            └────┬─────┘
 └──────────┘          │   + authorization (scopes, Deny)     │                 │ (3) east-west
                       │   + cors                             │                 │ M2M bearer
 ┌──────────┐  Bearer  │  BackendTrafficPolicy (rate limit)   │                 ▼
 │ Partner /│─────────▶│  ClientTrafficPolicy (mTLS opt.)     │            ┌──────────┐
 │ job (M2M)│          └──────────────────────────────────────┘            │ Service B│
 └──────────┘                                                              │ (verifies│
                                                                           │  JWT too)│
                                                                           └──────────┘
```

**Data-flow invariants:**
- **JWKS is cached.** After warm-up the hot path makes no call to Auth0 for verification.
- **Tokens are minted off the hot path.** Users refresh in the client; services renew
  their M2M token in the background.
- **Path (3) does not cross the gateway** unless you route it there on purpose. Decide
  how B authenticates A (see *Service-to-service*).

---

## AUTH0 SIDE — CONFIGURE THIS FIRST

The Auth0 half is gateway-agnostic. The Kong skill covers application types, Actions and
custom domains at length; the essentials for an Envoy deployment follow.

### 1. Tenant per environment

| Tenant | Purpose |
|--------|---------|
| `my-tenant-dev.us.auth0.com` | developers |
| `my-tenant-staging.us.auth0.com` | pre-production parity, e2e and load tests |
| `my-tenant-prod.us.auth0.com` | production, MFA for admins, custom domain |

Each environment's `SecurityPolicy` trusts exactly one issuer. If two environments share
an API identifier, the issuer check is the only thing keeping a staging token out of
production — keep the tenants separate.

### 2. APIs (resource servers) — the `audience`

- The identifier is a URI you control (`https://api.example.com`). Auth0 never calls it.
- **One API per security boundary, not per microservice.** Granularity goes in scopes.
  Give an internal-only surface its own API (for example `https://internal.example.com`)
  when you want to guarantee that no user token can ever be valid on it.
- Turn on RBAC and *Add Permissions in the Access Token* if you want role permissions in
  the token. With `token_dialect = "access_token_authz"` they appear in a `permissions`
  array; the `scope` claim still carries the space-separated scopes.
- Keep access-token lifetimes short (5–60 min for users). A JWT cannot be revoked before
  `exp`, so the lifetime *is* your revocation window.

### 3. Application types

| `app_type` | Who | Grant | Secret |
|-----------|-----|-------|--------|
| `spa` | browser apps | Authorization Code + PKCE, refresh token (rotating) | none |
| `native` | mobile / desktop / CLI | Authorization Code + PKCE (or device code) | none |
| `regular_web` | server-rendered apps, or the gateway itself with `SecurityPolicy.oidc` | Authorization Code | yes |
| `non_interactive` | services, jobs, partners | Client Credentials | yes (or private-key JWT) |

### 4. Custom claims through Actions

Namespace every custom claim with a URL you own. Auth0 now accepts some non-namespaced
claims, but **not** on access tokens for Auth0 APIs, it ignores namespaces on Auth0
domains (`auth0.com`, `webtask.io`, `webtask.run`), and a namespace avoids collisions
with future standard claims.

```javascript
// post-login Action: user tokens
exports.onExecutePostLogin = async (event, api) => {
  const ns = 'https://example.com/claims';
  if (event.authorization) {
    api.accessToken.setCustomClaim(`${ns}/roles`, event.authorization.roles);
  }
  if (event.user.app_metadata?.org_id) {
    api.accessToken.setCustomClaim(`${ns}/org_id`, event.user.app_metadata.org_id);
  }
};

// credentials-exchange Action: M2M tokens (no user context exists here)
exports.onExecuteCredentialsExchange = async (event, api) => {
  api.accessToken.setCustomClaim('https://example.com/claims/caller', event.client.name);
};
```

Keep tokens small (Auth0 caps custom claims at 100 KB, and every proxy has a header
limit far below that). Put identifiers in the token, not lists of resources.

**Claims authorize the API; they are not the only source of truth.** If the UI also reads
memberships from a service database, a user can hold a valid claim and still see "no
access" in the UI. Test fixtures must seed both.

### 5. Tenant as code — Terraform `auth0/auth0`

Pin the provider version. Attribute names below match recent provider releases
(confirm against the version you pin — the provider has moved fields between resources,
e.g. client authentication settings into `auth0_client_credentials`).

```hcl
resource "auth0_resource_server" "api" {
  name                                            = "Example API"
  identifier                                      = "https://api.example.com"
  signing_alg                                     = "RS256"
  enforce_policies                                = true
  token_dialect                                   = "access_token_authz"
  token_lifetime                                  = 3600   # M2M and default
  token_lifetime_for_web                          = 900    # browser flows
  skip_consent_for_verifiable_first_party_clients = true
}

resource "auth0_resource_server_scopes" "api" {
  resource_server_identifier = auth0_resource_server.api.identifier
  scopes {
    name        = "orders:read"
    description = "Read orders"
  }
  scopes {
    name        = "orders:write"
    description = "Create and update orders"
  }
  scopes {
    name        = "invoices:callback"
    description = "Internal callback from the billing service"
  }
}

resource "auth0_client" "web" {
  name            = "Web app"
  app_type        = "spa"
  oidc_conformant = true
  grant_types     = ["authorization_code", "refresh_token"]
  callbacks       = ["https://app.example.com/callback"]
  allowed_logout_urls = ["https://app.example.com/"]
  web_origins     = ["https://app.example.com"]

  refresh_token {
    rotation_type   = "rotating"
    expiration_type = "expiring"
    leeway          = 0          # overlap period in seconds
    token_lifetime  = 2592000
    idle_token_lifetime = 1296000
    infinite_token_lifetime      = false
    infinite_idle_token_lifetime = false
  }
}

# One M2M client per CALLING service
resource "auth0_client" "billing_service" {
  name        = "svc-billing"
  app_type    = "non_interactive"
  grant_types = ["client_credentials"]
}

resource "auth0_client_grant" "billing_to_api" {
  client_id = auth0_client.billing_service.id
  audience  = auth0_resource_server.api.identifier
  scopes    = ["invoices:callback"]   # minimum, never everything
}
```

Write the client secret straight into your secret store from the pipeline; never output
it from Terraform to a log. If you also use the `auth0` CLI or the Deploy CLI
(`a0deploy`), give each resource **one** writer — two tools reconciling the same client
fight forever. Dashboard edits get overwritten by the next apply; run a plan/export diff
in CI so drift shows up as a review item.

---

## ENVOY GATEWAY SIDE — THE CRDs

Envoy Gateway implements the upstream Gateway API (`gateway.networking.k8s.io`) and adds
policy CRDs under `gateway.envoyproxy.io/v1alpha1`. Auth lives in `SecurityPolicy`.

| Kind | Role here |
|------|-----------|
| `GatewayClass` / `Gateway` | shared edge: listeners, TLS, which namespaces may attach routes |
| `HTTPRoute` / `GRPCRoute` | per-service routing; the usual `SecurityPolicy` target |
| `ReferenceGrant` | permits cross-namespace references |
| `SecurityPolicy` | `jwt`, `authorization`, `cors`, `oidc`, `basicAuth`, `extAuth` |
| `BackendTrafficPolicy` | rate limits (local or global), retries, circuit breaking |
| `ClientTrafficPolicy` | downstream TLS / mTLS, header handling, connection limits |
| `EnvoyProxy` | data-plane deployment and Service settings |

Pin the Gateway API CRD release and the Envoy Gateway chart version together, and read
the release notes before bumping: the `v1alpha1` policy APIs still change.

### Bearer JWT — the core policy

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: orders-auth
  namespace: orders            # same namespace as the HTTPRoute
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: orders
  jwt:
    providers:
      - name: auth0
        issuer: "https://my-tenant-prod.us.auth0.com/"         # trailing slash
        audiences: ["https://api.example.com"]
        remoteJWKS:
          uri: "https://my-tenant-prod.us.auth0.com/.well-known/jwks.json"
        extractFrom:
          headers:
            - name: Authorization
              valuePrefix: "Bearer "
        claimToHeaders:
          - { claim: sub, header: X-User-Id }
          - { claim: "https://example.com/claims/org_id", header: X-Org-Id }
  authorization:
    defaultAction: Deny
    rules:
      - name: read-orders
        action: Allow
        principal:
          jwt:
            provider: auth0
            scopes: ["orders:read"]
  cors:
    allowOrigins: ["https://app.example.com"]
    allowMethods: ["GET", "POST", "PUT", "DELETE"]
    allowHeaders: ["Authorization", "Content-Type"]
    maxAge: 600s
```

Why each line is there:

- **`issuer` + `audiences`** are optional in the API — if you omit them, Envoy does not
  check them. Always set both.
- **`extractFrom.headers`** — without it, Envoy also accepts the token from an
  `access_token` query parameter. Tokens in URLs end up in access logs, browser history
  and telemetry. Restrict extraction to the header.
- **`claimToHeaders`** only copies string, number and boolean claims; **arrays are not
  supported**, so you cannot forward `permissions` or `roles` this way. Authorize on
  them at the edge (`claims` with `valueType: StringArray`) or have the service read the
  JWT itself.
- **`authorization`** — rules are evaluated in order, first match wins; within a rule,
  `scopes` and `claims` are AND-ed and every listed scope must be present. The provider
  named in the rule must be defined in the same policy (or a merged parent). If
  `defaultAction` is omitted it is `Deny`; write it anyway so reviewers see it.
- **`cors`** — put it in the same policy as `jwt`. Without it a 401 from Envoy goes back
  to the browser without CORS headers, and the browser reports a CORS failure instead of
  the 401 (see *Debugging*). Verify that preflight `OPTIONS` passes without a token and
  that the 401 carries `Access-Control-Allow-Origin` on your version (confirm).
- **Upstream copy of the token** — check whether the original `Authorization` header
  reaches the service on your Envoy Gateway version (Envoy's `jwt_authn` can strip it
  after verification) if the service re-validates or forwards the token (confirm).

### Policy precedence and attachment

A policy can target a `Gateway`, a listener (`sectionName`), an `HTTPRoute`, or a named
route rule (`sectionName`). The **most specific policy wins**: route rule > route >
listener > gateway. Policies are not merged by default (newer releases offer a merge mode
— confirm before relying on it), so a route-level policy that only sets `cors` replaces
the gateway-level `jwt` for that route and the route becomes unauthenticated.

Patterns that hold up:

- **Gateway-level baseline `jwt`** on the listener that serves APIs, so a new route is
  authenticated by default. Routes that must be public (health, webhooks with their own
  signature check, the OIDC callback) get an explicit route-level policy — and a comment
  explaining why.
- **Route-level policy carries the full stack** (`jwt` + `authorization` + `cors`) when it
  exists at all. Never write a route policy with only `authorization` or only `cors`.
- **Cross-namespace targets need a `ReferenceGrant`** in the target namespace. Keep the
  policy in the route's namespace when you can.

Check that the policy attached:

```bash
kubectl get securitypolicy -A
kubectl -n orders get securitypolicy orders-auth -o jsonpath='{.status.ancestors[*].conditions}' | jq .
# Expect Accepted=True for each ancestor. Then prove it from outside:
curl -s -o /dev/null -w '%{http_code}\n' https://api.example.com/orders   # 401
```

`Accepted=True` proves the controller took the policy; only the no-token request proves
that traffic is actually covered.

### Sanitize identity headers

```yaml
# HTTPRoute rule filter: drop client-supplied identity before the JWT filter writes it
filters:
  - type: RequestHeaderModifier
    requestHeaderModifier:
      remove: ["X-User-Id", "X-Org-Id", "X-User-Email"]
```

Test it: send a valid token plus a forged `X-User-Id` and confirm the service sees the
verified value.

### Gateway-driven login — `SecurityPolicy.oidc` (opt-in)

Use only when the app cannot run an SDK (server-rendered, legacy). It needs a
`regular_web` client, a secret, a redirect URL and cookies.

```yaml
spec:
  targetRefs:
    - { group: gateway.networking.k8s.io, kind: HTTPRoute, name: portal }
  oidc:
    provider:
      issuer: "https://my-tenant-prod.us.auth0.com/"
    clientID: "<regular-web-client-id>"
    clientSecret: { name: portal-oidc-client-secret }   # Secret with key client-secret
    redirectURL: "https://portal.example.com/oauth2/callback"
    logoutPath: "/logout"
    scopes: ["openid", "profile", "email"]
```

Auth0 issues an opaque access token unless the authorization request carries an
`audience`; if the upstream needs a JWT, configure the audience on the OIDC request
(confirm the field for your Envoy Gateway version) or let the upstream use the ID token
only for display.

### Rate limit by verified identity

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: BackendTrafficPolicy
metadata: { name: orders-rl, namespace: orders }
spec:
  targetRefs:
    - { group: gateway.networking.k8s.io, kind: HTTPRoute, name: orders }
  rateLimit:
    type: Local
    local:
      rules:
        - clientSelectors:
            - headers:
                - name: X-User-Id
                  type: Distinct
          limit: { requests: 100, unit: Minute }
```

Only key on a header the gateway wrote from a verified claim; a client-sent header can
be rotated to dodge the limit. A local limit is per Envoy replica; use `type: Global`
(rate-limit service + Redis) when the number has to hold across replicas.

---

## USER FLOWS — UNIVERSAL LOGIN, PKCE, REFRESH

### Authorization Code + PKCE (SPA / native)

1. App redirects to `/authorize` with `response_type=code`, `code_challenge`,
   `code_challenge_method=S256`, `audience=https://api.example.com`, scopes
   (`openid profile email offline_access orders:read`).
2. Universal Login authenticates (MFA, social, enterprise connections).
3. Auth0 redirects to the callback with `?code=…&state=…`; the SDK exchanges code +
   verifier for tokens.
4. The app calls the API with `Authorization: Bearer <access_token>`.

Use the vendor SDK (`@auth0/auth0-react`, `@auth0/auth0-spa-js`, Auth0.swift,
Auth0.Android) rather than hand-rolled PKCE. Keep tokens in memory or the SDK cache;
local storage turns any XSS into token theft.

**`?code=` leaks through telemetry.** Frontend RUM / error-tracking SDKs record the full
`location.href`, so the callback URL with `code` and `state` ends up in your
observability backend — also inside stack-frame file names for inline scripts. Normalize
URLs to origin + route in the SDK's `beforeSend` hook (fail closed: drop the event if
normalization fails), and remove the query string from the browser URL right after the
exchange.

### Refresh token rotation and reuse detection

- With rotation on, each exchange returns a new refresh token and invalidates the old
  one. If an invalidated refresh token is presented again, Auth0 revokes **every**
  refresh token issued since and the grant; the user must log in again. Reuse shows up
  in tenant logs as `ferrt`.
- The **Rotation Overlap Period** (`leeway`) allows the previous token to be exchanged
  again within N seconds, for clients that race (two tabs, retries). Keep it small;
  only the immediately previous token is covered.
- Rotation requires an OIDC-conformant client with the `refresh_token` grant.

Failure modes seen in practice:

| Symptom | Cause | Fix |
|---------|-------|-----|
| Users logged out a few minutes into a load test | the test reused the web client's rotating refresh token from many virtual users; the second use triggered reuse detection and revoked the family | give load tests a **dedicated client with non-rotating refresh tokens**, or mint one token per virtual user |
| Random logouts with two tabs open | two tabs refresh at once | use the SDK's cross-tab lock, or a small overlap period |
| Script works once, then `invalid_grant` | script saved the old refresh token instead of the new one | always persist the refresh token returned by the last exchange |

Probe whether a client rotates: refresh twice with the **same** refresh token. Both 200
means non-rotating; a failure on the second means rotating (and you just revoked that
family — use a throwaway user).

---

## SERVICE-TO-SERVICE — M2M WITH AUTH0

### The contract

| Element | Rule |
|---------|------|
| Client | one `non_interactive` client per **calling** service, named after it |
| Grant | `auth0_client_grant` per (client, API) with the minimum scopes |
| Audience | the API being called; an internal-only API is a good boundary |
| Scope | verb-level (`invoices:callback`), checked at the edge **and** in the callee |
| Secret | in the caller's secret store, mounted into the pod; rotate by overlap (two secrets valid, swap, revoke old) |
| Token | cached per (audience, scopes) until shortly before `exp` |

### Getting and caching the token

```bash
curl -s https://my-tenant-prod.us.auth0.com/oauth/token \
  -H 'content-type: application/x-www-form-urlencoded' \
  --data-urlencode grant_type=client_credentials \
  --data-urlencode client_id="$AUTH0_CLIENT_ID" \
  --data-urlencode client_secret="$AUTH0_CLIENT_SECRET" \
  --data-urlencode audience=https://api.example.com
# -> {"access_token":"eyJ...","token_type":"Bearer","expires_in":3600}
```

```go
// Cache with early renewal. golang.org/x/oauth2/clientcredentials already caches and
// renews when the token is about to expire; pass the audience as an endpoint param.
cfg := clientcredentials.Config{
    ClientID:       os.Getenv("AUTH0_CLIENT_ID"),
    ClientSecret:   os.Getenv("AUTH0_CLIENT_SECRET"),
    TokenURL:       "https://my-tenant-prod.us.auth0.com/oauth/token",
    EndpointParams: url.Values{"audience": {"https://api.example.com"}},
}
client := cfg.Client(ctx) // reuse this client for the life of the process
```

Rules for the cache:

- One cache per process, keyed by audience + scopes. Not one token per request, not one
  per goroutine.
- Renew before expiry (80–90 % of `expires_in`, with jitter so replicas do not renew in
  lockstep). Retry `/oauth/token` with backoff; a 429 means you are over the tenant rate
  limit or an M2M quota.
- Auth0 bills by M2M tokens issued on many plans, and Enterprise tenants can set
  per-application hourly/daily M2M quotas that answer 429 when exceeded. A missing cache
  is the usual cause.
- Auth0 Actions cannot cache tokens between executions; an Action that calls the
  Management API mints a new token every time.

### Telling machines from humans

M2M tokens carry `gty: "client-credentials"` and `sub: "<client_id>@clients"`, and have no
user claims. Route-level separation:

```yaml
# /internal/* accepts only M2M tokens with the callback scope
authorization:
  defaultAction: Deny
  rules:
    - name: billing-callback
      action: Allow
      principal:
        jwt:
          provider: auth0
          scopes: ["invoices:callback"]
          claims:
            - name: gty
              values: ["client-credentials"]
```

Keep the same check in the callee (scope present, `gty` is client-credentials, `sub`
ends in `@clients`). If the internal surface has its own API identifier, the audience
check already excludes every user token.

### East-west: traffic that skips the gateway

A call to `http://invoices.billing.svc:8080` never passes Envoy Gateway. Options, from
lightest to heaviest:

| Option | How | Trade-off |
|--------|-----|-----------|
| **Re-validate in the callee** | callee verifies the JWT itself (JWKS cached, same `iss` / `aud` / scope checks) with a standard library | simplest and always correct; every service needs the middleware and its tests |
| **Internal listener on the gateway** | a `Gateway` (or listener) with an internal load balancer; internal callers use its hostname; the same `SecurityPolicy` applies | one enforcement point; extra hop and the gateway becomes a dependency of internal calls |
| **`extAuth` to a central authorizer** | `SecurityPolicy.extAuth` (gRPC or HTTP) on internal routes calls a policy service (e.g. OPA) | rich policies; added latency and another critical service |
| **Mesh mTLS + JWT** | service mesh gives workload identity (mTLS); JWT carries the caller's scopes | strongest; the mesh is a large operational commitment |

Whatever you choose, back it with a default-deny `NetworkPolicy` plus explicit allows per
caller → callee pair. Then test the pairs from inside the cluster: the gateway smoke
tests do not exercise east-west paths, so a NetworkPolicy change can cut every internal
call while every external check stays green.

```bash
# Ephemeral pod that carries the caller's labels; must satisfy restricted PodSecurity
kubectl -n billing run probe --rm -i --restart=Never --image=curlimages/curl \
  --labels=app=billing \
  --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":65534,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"probe","image":"curlimages/curl","args":["-s","-o","/dev/null","-w","%{http_code}\n","-m","10","http://invoices.billing.svc:8080/healthz"],"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}}]}}'
# allowed pair -> 200; a pod without the label -> timeout (curl exit 28)
```

### What a passing external test does *not* prove

Minting a token with the caller's client ID and secret from a laptop proves the
credential pair and its scopes. It does not prove the **pod** has the same secret: a pod
reads its secret at start, so after rotating the secret the pod keeps the old one until
it restarts. Check the running pod (a request it makes, or the secret version it
mounted), not only the credential.

---

## TEST FIXTURES — USER TOKENS WITHOUT A BROWSER

E2E and load tests need user tokens with real claims. Options, best first:

1. **Browser automation through Universal Login** (Playwright) with a dedicated test user —
   exercises the real flow, works with MFA disabled for that user only.
2. **The password grant (ROPG) on a test-only client.** Flow: create a throwaway user in a
   database connection, assign roles, enable the `password` grant on a client used only by
   tests, `POST /oauth/token` with `grant_type=password` (or
   `http://auth0.com/oauth/grant-type/password-realm` with `realm=<connection>`) and the
   `audience`. Afterwards remove the grant and block or delete the user.
3. **`auth0 test token`** from the Auth0 CLI — convenient for M2M; for user tokens it opens
   a browser.

Never enable the password grant on the production SPA client, and never in production
code. Watch for:

- **Bot Detection blocks ROPG.** With Bot Detection set to challenge risky logins, the
  password grant can fail with a 401 asking for verification (a CAPTCHA the grant cannot
  solve). The tenant log shows a different event code from a wrong password (observed:
  `fepft` instead of `fp` — confirm in your tenant logs). Fixes need an owner's decision:
  monitoring mode for the test window, an IP allowlist for the test runner (reverted
  afterwards), or switching to option 1.
- **Brute-force protection** blocks the user after repeated failures from one IP; a CI
  runner hammering one test user will lock it.
- **`auth0` CLI in non-interactive shells** — commands that might prompt need stdin
  closed (`</dev/null`) and deletes need `--force`; the CLI login session expires, so
  re-authenticate in long-running jobs.

---

## TESTING — PROVE IT WORKS

```bash
API=https://api.example.com/orders
curl -s -o /dev/null -w '%{http_code}\n' "$API"                                        # 401 no token
curl -s -o /dev/null -w '%{http_code}\n' -H 'Authorization: Bearer notajwt' "$API"     # 401 malformed
curl -s -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $WRONG_AUD" "$API"  # 401 audience
curl -s -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $NO_SCOPE" "$API"   # 403 scope
curl -s -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $GOOD" "$API"       # 200
# CORS on the failure path
curl -s -D - -o /dev/null -H 'Origin: https://app.example.com' "$API" | grep -i access-control
```

Negative matrix for every new or changed `SecurityPolicy`:

| Test | Expected |
|------|----------|
| no `Authorization` header | 401 |
| malformed token | 401 |
| valid token, other API's `aud` | 401 |
| token from another tenant (other `iss`) | 401 |
| expired token | 401 |
| token in `?access_token=` only | 401 (extraction limited to header) |
| valid token, missing required scope | 403 |
| user token on an M2M-only route | 403 |
| valid token + forged `X-User-Id` | 200, upstream sees the verified value |
| preflight `OPTIONS` from an allowed origin | 2xx with CORS headers |
| 401 response with `Origin` | carries `Access-Control-Allow-Origin` |
| valid token | 200 |

Run the matrix after the policy change and again after any change to the target route
name, namespace or gateway — that is when attachment silently breaks.

---

## DEBUGGING — DECISION TABLE

Start by decoding the token (`jwt.io` is fine for staging tokens; for production use a
local decoder — e.g. `cut -d. -f2 | base64 -d` with padding — never paste production
tokens into a website).

| Symptom | Likely cause | Check / fix |
|---------|--------------|-------------|
| Browser says CORS error, `curl` says 401 | 401 from Envoy without CORS headers | add `cors` to the same `SecurityPolicy`; reproduce with `curl -H Origin:` |
| 401 for every token, issuer looks right | `issuer` missing the trailing slash, or custom domain vs tenant domain mismatch | compare `iss` from the decoded token byte for byte |
| 401, token does not start with `eyJ` / has two dots missing | opaque token: `audience` not sent on `/authorize` or `/oauth/token` | add `audience`; check the SDK config |
| 401, `aud` is the other API | token minted for another audience | request the right audience; one token per audience |
| 401 only for M2M | missing `client_grant` for that API, so Auth0 refused the token request (`access_denied` at mint time) | add the grant with scopes; read the mint response, not only the API call |
| 401 right after a tenant key rotation | `localJWKS` or a pinned key somewhere | use `remoteJWKS` only |
| 403 with a valid token | `authorization` rule not met | compare `scope` / `permissions` with the rule; check RBAC "Add Permissions in the Access Token" |
| 403 for a custom claim rule | claim missing: not namespaced, Action not bound to the trigger, or claim set on the ID token only | inspect the access token; check `auth0_trigger_actions` |
| Requests reach the service **without** auth | policy not attached: wrong `targetRefs`, missing `ReferenceGrant`, or a more specific policy without `jwt` overrides it | `status.ancestors` conditions + no-token test; list all policies targeting the route and its gateway |
| Service sees a forged identity | inbound `X-User-*` not stripped | `RequestHeaderModifier` remove |
| Header for `roles` / `permissions` never arrives | `claimToHeaders` does not support arrays | authorize at the edge or parse the JWT in the service |
| Users logged out unexpectedly, `ferrt` in logs | refresh token reuse detected | find the second user of the refresh token (load test, second tab, stale script) |
| 429 from `/oauth/token` | no M2M token cache, or quota/rate limit reached | cache until near `exp`; check tenant logs and response headers |
| Password grant 401 with correct password | Bot Detection / brute-force protection | see *Test fixtures* |
| Internal calls time out, external smoke tests pass | default-deny `NetworkPolicy` without allow rules for internal pairs | probe each caller → callee pair from inside the cluster |
| Pod still 401s after secret rotation | pod read the old secret at start | restart the deployment after the secret syncs |

Useful commands:

```bash
auth0 logs tail                                   # live tenant log (failures show event codes)
kubectl -n envoy-gateway-system logs deploy/envoy-gateway | grep -i securitypolicy
egctl config envoy-proxy listener -n <gateway-ns> <envoy-pod>   # rendered filters (confirm flags for your egctl)
```

---

## ANTI-PATTERNS

| Anti-pattern | Why it breaks |
|--------------|---------------|
| `jwt` without `issuer` or `audiences` | Envoy skips the check; tokens for any API from the same key set pass |
| `jwt` with no `authorization` and no service-side check | authenticated is not authorized; any user can call any route |
| Route-level policy with only `cors` or only `authorization` | replaces the gateway-level `jwt` for that route; route goes unauthenticated |
| Cross-namespace `targetRefs` without `ReferenceGrant` | silent non-attachment |
| Default `extractFrom` | tokens accepted from the query string end up in logs |
| `localJWKS` / pinned `kid` | the next Auth0 key rotation is an outage |
| No `audience` on token requests | opaque token; edge returns 401 |
| One M2M client shared by many services | one leaked secret is every service; audit logs cannot tell callers apart |
| `client_grant` with every scope | a compromised caller gets the whole API |
| Fetching an M2M token per request | 429s, quota exhaustion, cost |
| Assuming the gateway protects service-to-service calls | east-west traffic never reaches it |
| Password grant in product code or on the production SPA client | exposes passwords to the app and defeats MFA, Bot Detection and SSO |
| Sharing one rotating refresh token across processes | reuse detection revokes the family; everyone gets logged out |
| Trusting client-sent `X-User-*` | identity spoofing |
| Same tenant for staging and production | staging toggles and tokens reach production |
| `oidc` at the edge for an SPA that already does PKCE | extra secret, cookies and session state for no gain |
| Callback URLs with `code`/`state` in telemetry | authorization codes stored in a third-party system |

---

## PRE-DONE VERIFICATION CHECKLIST

### Auth0
- [ ] Separate tenant per environment; the policy trusts exactly that tenant's issuer.
- [ ] API with RS256, RBAC on if roles are used, short access-token lifetime.
- [ ] Scopes defined; each M2M client has a grant with the minimum scopes per API.
- [ ] One M2M client per calling service; secrets in a secret store, rotation path documented.
- [ ] Custom claims namespaced under a domain you own; Actions bound to their triggers.
- [ ] SPA/native clients: PKCE, no secret, rotating refresh tokens, sane overlap period.
- [ ] Password grant disabled everywhere except a test-only client.
- [ ] Tenant configuration in code (Terraform or Deploy CLI) with one writer per resource and drift checks in CI.

### Envoy Gateway
- [ ] `issuer` (with trailing slash) and `audiences` set on every provider.
- [ ] `remoteJWKS` only; no pinned keys.
- [ ] `extractFrom` limited to the `Authorization` header.
- [ ] `authorization.defaultAction: Deny` with scope/claim rules on every non-public route, or a tested service-side check.
- [ ] `cors` in the same policy as `jwt` for browser-facing routes.
- [ ] Client-supplied identity headers removed before `claimToHeaders`.
- [ ] `targetRefs` resolve (`Accepted=True`), `ReferenceGrant` where needed, no more specific policy silently overriding.
- [ ] Gateway API CRDs and Envoy Gateway version pinned.

### Service-to-service
- [ ] East-west strategy chosen and documented (callee re-validation, internal listener, extAuth, or mesh).
- [ ] Callee checks scope and `gty` / `@clients` even when the edge does.
- [ ] M2M tokens cached per audience + scopes, renewed before `exp` with jitter.
- [ ] Default-deny NetworkPolicy plus allow rules per pair, probed from inside the cluster.

### Evidence
- [ ] Negative matrix run after the change (401 / 403 / 200 rows, CORS rows).
- [ ] Forged-header test passes.
- [ ] Frontend telemetry checked for `code=` / `state=` in URLs.
- [ ] After secret rotation, the running pods were restarted and a real call succeeded.

If any box is unchecked, the integration is not done.

---

## TOOLS SHIPPED WITH THIS SKILL

| File | What it does |
|------|--------------|
| `tools/auth0_envoy_guard.py` | Stdlib library + CLI: `jwt` (decode + check a token from stdin or `--token-env`, optional RS256 check against a JWKS), `oidc-config` (exact issuer + key ids from discovery), `probe` (expects 401 without a token; flags a 401 without CORS headers), `lint-policy` (SecurityPolicy manifests) |
| `tools/auth0_envoy_mcp_server.py` | MCP stdio server (`auth0-envoy-guard`) exposing the same four checks |
| `tools/auth0-envoy-selftest.sh` | Offline self-test: throwaway key, fake issuer on 127.0.0.1, synthetic tokens, MCP smoke test, leak check |

```bash
# Token from an env var or stdin — never as an argument (it would land in shell history and ps)
python3 tools/auth0_envoy_guard.py jwt --token-env ACCESS_TOKEN \
  --issuer https://my-tenant.us.auth0.com/ --audience https://api.example.com \
  --scope read:orders --jwks https://my-tenant.us.auth0.com/.well-known/jwks.json
python3 tools/auth0_envoy_guard.py oidc-config https://my-tenant.us.auth0.com/
python3 tools/auth0_envoy_guard.py probe https://api.example.com/v1/orders --origin https://app.example.com
python3 tools/auth0_envoy_guard.py lint-policy k8s/securitypolicy-*.yaml
bash tools/auth0-envoy-selftest.sh
```

All are read-only: no Auth0 Management API call, no cluster write, no file write; network is
GET/HEAD/OPTIONS over https only. Output never contains a token or its signature (the signature
is reported as `<redacted N bytes>`). Exit codes: `0` clean, `1` at least one ERROR finding,
`2` usage or input error. A token is still a credential once decoded — prefer test-tenant tokens
and short-lived ones.

## MCP SERVERS

| Server | Writes? | Use it for |
|--------|---------|------------|
| `auth0-envoy-guard` (this skill, `tools/auth0_envoy_mcp_server.py`) | No | Decode/check tokens, read discovery + key ids, probe endpoints, lint SecurityPolicy |
| Auth0 MCP server (`@auth0/auth0-mcp-server`, official) | **Yes, by default** | Read applications, APIs (resource servers), Actions, logs, forms of a tenant |
| Context7 | No | Current Envoy Gateway and Auth0 docs before writing a field you have not verified |

The **Auth0 MCP server** authenticates with the device flow against a tenant and its default tool
set includes `create_*` / `update_*` for applications, resource servers, Actions and forms,
`auth0_deploy_action`, and `auth0_save_credentials_to_file` (writes a client secret to a local
file). Register it **read-only** and, ideally, against a non-production tenant:

```bash
# Run these yourself — registering an MCP server changes your Claude Code configuration.
npx @auth0/auth0-mcp-server init --client claude-code --read-only
# or an explicit allowlist (--read-only, when present, still wins over --tools):
npx @auth0/auth0-mcp-server init --client claude-code --tools 'auth0_list_*,auth0_get_*'
npx @auth0/auth0-mcp-server session   # which tenant is this session bound to?
npx @auth0/auth0-mcp-server logout    # removes the token from the OS keychain
```

Tenant changes still go through Terraform (AUTH0 SIDE); the MCP server is for looking, not for
changing. Register this skill's guard server with
`claude mcp add --scope user auth0-envoy-guard -- python3 <skill-dir>/tools/auth0_envoy_mcp_server.py`
(see `docs/mcp/README.md`).

## SUBAGENT ORCHESTRATION

| Agent | Owns | Invoke for |
|-------|------|------------|
| `auth0-envoy-edge-jwt` | ENVOY GATEWAY SIDE, USER FLOWS, `lint-policy`/`probe` | SecurityPolicy jwt/authorization/cors, precedence, oidc at the edge, SPA + PKCE |
| `auth0-envoy-service-to-service` | SERVICE-TO-SERVICE | M2M clients per caller, audience/scopes per API, token caching, east-west bypass |
| `auth0-envoy-tenant-as-code` | AUTH0 SIDE, TEST FIXTURES, Auth0 MCP | Terraform provider, APIs and grants, Actions claims, refresh-token rotation, ROPG fixtures |
| `auth0-envoy-troubleshooter` | DEBUGGING, TESTING | 401 vs 403 vs CORS-masked 401, wrong issuer/audience, negative matrix (read-only) |

Typical chain: **tenant-as-code → edge-jwt → service-to-service**, with **troubleshooter**
called whenever a request fails and again to run the negative matrix before "done". Every agent
works in the repo; applying Terraform to a tenant, deploying an Action or applying manifests to
a shared cluster is a separate, human-approved action. Kong in front of Auth0 →
`auth0-kong-authZ-authN`.

---

## KONG → ENVOY GATEWAY MAP

For teams moving from the `auth0-kong-authZ-authN` setup. The Auth0 tenant does not change.

| Kong | Envoy Gateway |
|------|---------------|
| `openid-connect` plugin, bearer mode | `SecurityPolicy.jwt` |
| `openid-connect` plugin, session / auth-code mode | `SecurityPolicy.oidc` |
| `scopes_required` / `roles_required` | `SecurityPolicy.authorization` rules (`scopes`, `claims`) |
| `upstream_headers_claims` | `jwt.providers[].claimToHeaders` (scalars only) |
| `konghq.com/plugins` annotation / `KongPlugin` binding | `targetRefs` |
| `rate-limiting` plugin | `BackendTrafficPolicy.rateLimit` |
| `cors` plugin | `SecurityPolicy.cors` |
| `KongConsumer` + credentials | none — identity comes from the verified token |

Cut over one hostname at a time: run both edges, move DNS for one host, run the negative
matrix against the new edge, then remove the old route.
