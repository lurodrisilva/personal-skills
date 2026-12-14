#!/usr/bin/env bash
# auth0-envoy-selftest.sh — offline self-test for auth0_envoy_guard.py + auth0_envoy_mcp_server.py.
#
# Needs NO Auth0 tenant, NO cluster and NO network beyond 127.0.0.1. In a `mktemp -d` directory
# (removed on exit) it:
#   - generates a throwaway RSA key at runtime (stdlib only; no key material lives in this repo),
#   - serves a fake issuer on 127.0.0.1 (discovery, JWKS, a protected endpoint with and without
#     CORS headers on the 401, and an unprotected one),
#   - mints synthetic JWTs (good, expired, wrong audience, M2M, HS256, tampered),
#   - asserts the guard's verdicts, that NO token or signature appears in any output, and
#   - completes an MCP initialize / tools/list / tools/call round-trip over stdio.
#
# Usage:  bash auth0-envoy-selftest.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${PYTHON:-python3}"
command -v "${PY}" >/dev/null 2>&1 || { echo "python3 not found on PATH" >&2; exit 2; }

T="$(mktemp -d)"
SERVER_PID=""
cleanup() { [[ -n "${SERVER_PID}" ]] && kill "${SERVER_PID}" 2>/dev/null || true; rm -rf "${T}"; }
trap cleanup EXIT
FAIL=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; FAIL=1; }

cat > "${T}/fixture.py" <<'PYEOF'
"""Fixture issuer: throwaway RSA key, JWKS, discovery, synthetic tokens, tiny HTTP server."""
import base64, hashlib, http.server, json, os, random, sys, time

out = sys.argv[1]
rng = random.SystemRandom()

def is_prime(n):
    if n < 2:
        return False
    for p in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37):
        if n % p == 0:
            return n == p
    d, r = n - 1, 0
    while d % 2 == 0:
        d //= 2; r += 1
    for _ in range(24):
        x = pow(rng.randrange(2, n - 2), d, n)
        if x in (1, n - 1):
            continue
        for _ in range(r - 1):
            x = pow(x, 2, n)
            if x == n - 1:
                break
        else:
            return False
    return True

def prime(bits):
    while True:
        c = rng.getrandbits(bits) | (1 << (bits - 1)) | 1
        if is_prime(c):
            return c

e = 65537
while True:
    p, q = prime(512), prime(512)
    phi = (p - 1) * (q - 1)
    if p != q and phi % e:
        break
n = p * q
d = pow(e, -1, phi)
k = (n.bit_length() + 7) // 8

def b64(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()

def i2b(i):
    return i.to_bytes((i.bit_length() + 7) // 8, "big")

def sign(si):
    t = bytes.fromhex("3031300d060960864801650304020105000420") + hashlib.sha256(si).digest()
    em = b"\x00\x01" + b"\xff" * (k - len(t) - 3) + b"\x00" + t
    return pow(int.from_bytes(em, "big"), d, n).to_bytes(k, "big")

def jwt(claims, alg="RS256", kid="fixture-kid-1"):
    h = {"alg": alg, "typ": "JWT"}
    if kid:
        h["kid"] = kid
    si = (b64(json.dumps(h).encode()) + "." + b64(json.dumps(claims).encode())).encode()
    sig = sign(si) if alg == "RS256" else hashlib.sha256(si).digest()
    return si.decode() + "." + b64(sig)

class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def _send(self, code, body=b"", headers=()):
        self.send_response(code)
        for kk, vv in headers:
            self.send_header(kk, vv)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        if self.path == "/.well-known/openid-configuration":
            self._send(200, json.dumps(DISCOVERY).encode(), [("Content-Type", "application/json")])
        elif self.path == "/.well-known/jwks.json":
            self._send(200, json.dumps(JWKS).encode(), [("Content-Type", "application/json")])
        elif self.path == "/api/protected":
            self._send(401, b'{"message":"Jwt is missing"}', [("WWW-Authenticate", 'Bearer realm="api"')])
        elif self.path == "/api/cors":
            self._send(401, b"", [("WWW-Authenticate", 'Bearer realm="api"'),
                                 ("Access-Control-Allow-Origin", self.headers.get("Origin", "")), ("Vary", "Origin")])
        elif self.path == "/api/open":
            self._send(200, b"{}")
        else:
            self._send(404)
    def do_OPTIONS(self):
        if self.path == "/api/cors":
            self._send(204, b"", [("Access-Control-Allow-Origin", self.headers.get("Origin", "")),
                                  ("Access-Control-Allow-Methods", "GET"),
                                  ("Access-Control-Allow-Headers", "authorization")])
        else:
            self._send(403)

srv = http.server.HTTPServer(("127.0.0.1", 0), H)
port = srv.server_address[1]
iss = f"http://127.0.0.1:{port}/"
JWKS = {"keys": [{"kty": "RSA", "use": "sig", "alg": "RS256", "kid": "fixture-kid-1", "n": b64(i2b(n)), "e": b64(i2b(e))}]}
DISCOVERY = {"issuer": iss, "jwks_uri": iss + ".well-known/jwks.json", "authorization_endpoint": iss + "authorize",
             "token_endpoint": iss + "oauth/token", "id_token_signing_alg_values_supported": ["RS256"]}
now = int(time.time())
base = {"iss": iss, "sub": "auth0|fixture-user", "aud": ["https://api.example.com", iss + "userinfo"],
        "iat": now, "exp": now + 3600, "scope": "openid read:orders", "azp": "fixture-spa-client",
        "https://example.com/roles": ["viewer"]}
tokens = {
    "good": jwt(base),
    "expired": jwt({**base, "iat": now - 7200, "exp": now - 3600}),
    "wrongaud": jwt({**base, "aud": "https://other-api.example.com"}),
    "m2m": jwt({"iss": iss, "sub": "fixture-m2m-client@clients", "aud": "https://api.example.com", "iat": now,
                "exp": now + 86400, "scope": "write:callbacks", "azp": "fixture-m2m-client", "gty": "client-credentials"}),
    "hs256": jwt({**base, "roles": ["admin"]}, alg="HS256"),
}
g = tokens["good"].split(".")
tokens["tampered"] = g[0] + "." + b64(json.dumps({**base, "scope": "openid admin:all"}).encode()) + "." + g[2]
for name, tok in tokens.items():
    with open(os.path.join(out, name + ".jwt"), "w") as f:
        f.write(tok)
with open(os.path.join(out, "jwks.json"), "w") as f:
    json.dump(JWKS, f)
with open(os.path.join(out, "port.tmp"), "w") as f:
    f.write(str(port))
os.rename(os.path.join(out, "port.tmp"), os.path.join(out, "port"))
srv.serve_forever()
PYEOF

"${PY}" "${T}/fixture.py" "${T}" &
SERVER_PID=$!
disown "${SERVER_PID}"
for _ in $(seq 1 100); do [[ -f "${T}/port" ]] && break; sleep 0.1; done
[[ -f "${T}/port" ]] || { echo "fixture issuer did not start" >&2; exit 2; }
PORT="$(<"${T}/port")"
ISS="http://127.0.0.1:${PORT}/"
G=("${PY}" "${HERE}/auth0_envoy_guard.py")

leak_check() {  # $1 = output, $2 = label; no token and no signature segment may appear
  local outp="$1" f sig
  for f in "${T}"/*.jwt; do
    sig="$(cut -d. -f3 < "${f}")"
    if grep -qF -e "$(<"${f}")" -e "${sig}" <<<"${outp}"; then bad "$2: token/signature leaked ($(basename "${f}"))"; return; fi
  done
  ok "$2: no token or signature in output"
}

echo "== guard jwt =="
OUT="$("${G[@]}" jwt --issuer "${ISS}" --audience https://api.example.com --scope read:orders --jwks "${T}/jwks.json" < "${T}/good.jwt")" \
  && ok "good token exits 0" || bad "good token did not exit 0"
grep -q 'RS256 signature valid' <<<"${OUT}" && ok "signature verified against JWKS" || bad "signature not verified"
grep -q '<redacted 128 bytes>' <<<"${OUT}" && ok "signature redacted to its length" || bad "signature not redacted"
leak_check "${OUT}" "jwt good"

OUT="$("${G[@]}" jwt --issuer "${ISS%/}" < "${T}/good.jwt" || true)"
grep -q 'only by the trailing slash' <<<"${OUT}" && ok "issuer trailing-slash mismatch flagged" || bad "slash mismatch not flagged"
OUT="$("${G[@]}" jwt < "${T}/expired.jwt" || true)"
grep -q '"check": "exp"' <<<"${OUT}" && grep -q 'expired' <<<"${OUT}" && ok "expired flagged" || bad "expired not flagged"
OUT="$("${G[@]}" jwt --audience https://api.example.com < "${T}/wrongaud.jwt" || true)"
grep -q 'wrong audience' <<<"${OUT}" && ok "wrong audience flagged" || bad "wrong audience not flagged"
OUT="$("${G[@]}" jwt --scope read:orders --scope write:orders < "${T}/good.jwt" || true)"
grep -q "missing \['write:orders'\]" <<<"${OUT}" && ok "missing scope flagged (403 case)" || bad "missing scope not flagged"
OUT="$("${G[@]}" jwt --audience https://api.example.com < "${T}/m2m.jwt" || true)"
grep -q '"kind": "m2m"' <<<"${OUT}" && ok "M2M token recognised (gty client-credentials)" || bad "M2M not recognised"
OUT="$("${G[@]}" jwt < "${T}/hs256.jwt" || true)"
grep -q 'symmetric signing' <<<"${OUT}" && ok "HS256 flagged" || bad "HS256 not flagged"
grep -q "'roles' is not namespaced" <<<"${OUT}" && ok "non-namespaced custom claim flagged" || bad "non-namespaced claim not flagged"
OUT="$("${G[@]}" jwt --jwks "${T}/jwks.json" < "${T}/tampered.jwt" || true)"
grep -q 'does NOT verify' <<<"${OUT}" && ok "tampered payload fails signature" || bad "tampered token verified"
leak_check "${OUT}" "jwt tampered"
set +e; printf 'opaque-token-value' | "${G[@]}" jwt >/dev/null 2>"${T}/err"; RC=$?; set -e
[[ ${RC} -eq 2 ]] && grep -q 'audience' "${T}/err" && ok "opaque token -> exit 2 with audience hint" || bad "opaque token handling (rc=${RC})"
grep -qF 'opaque-token-value' "${T}/err" && bad "opaque token echoed" || ok "opaque token not echoed"
export FIXTURE_TOKEN="$(<"${T}/good.jwt")"
"${G[@]}" jwt --token-env FIXTURE_TOKEN >/dev/null && ok "--token-env reads the token from the environment" || bad "--token-env failed"
unset FIXTURE_TOKEN

echo "== guard oidc-config =="
OUT="$("${G[@]}" oidc-config "${ISS}")" && ok "discovery exits 0" || bad "discovery did not exit 0"
grep -q '"kid": "fixture-kid-1"' <<<"${OUT}" && ok "key id listed" || bad "key id missing"
grep -q '"n":' <<<"${OUT}" && bad "key material printed" || ok "no key material printed"
OUT="$("${G[@]}" oidc-config "${ISS%/}" || true)"
grep -q 'copy the discovery value' <<<"${OUT}" && ok "slash-less issuer input flagged" || bad "slash-less issuer not flagged"
set +e; "${G[@]}" oidc-config "http://example.com/" >/dev/null 2>"${T}/err"; RC=$?; set -e
[[ ${RC} -eq 2 ]] && grep -q 'only https' "${T}/err" && ok "plain http to a non-local host refused" || bad "http to remote not refused"

echo "== guard probe =="
OUT="$("${G[@]}" probe "http://127.0.0.1:${PORT}/api/protected" --origin https://app.example.com || true)"
grep -q 'Access-Control-Allow-Origin: the browser will report a CORS' <<<"${OUT}" && ok "CORS-masked 401 flagged" || bad "CORS-masked 401 not flagged"
OUT="$("${G[@]}" probe "http://127.0.0.1:${PORT}/api/cors" --origin https://app.example.com)" && ok "401 with CORS headers exits 0" || bad "cors endpoint flagged ERROR"
grep -q '"preflight"' <<<"${OUT}" && ok "preflight checked" || bad "preflight missing"
set +e; "${G[@]}" probe "http://127.0.0.1:${PORT}/api/open" >/dev/null; RC=$?; set -e
[[ ${RC} -eq 1 ]] && ok "unprotected endpoint -> exit 1" || bad "unprotected endpoint rc=${RC}"

echo "== guard lint-policy =="
cat > "${T}/good-policy.yaml" <<'YAML'
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: orders-api-jwt
  namespace: orders
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: orders-api
  cors:
    allowOrigins: ["https://app.example.com"]
    allowMethods: ["GET", "POST"]
    allowHeaders: ["authorization", "content-type"]
  jwt:
    providers:
      - name: auth0
        issuer: "https://my-tenant.us.auth0.com/"   # trailing slash, exactly as discovery says
        audiences: ["https://api.example.com"]
        remoteJWKS:
          uri: https://my-tenant.us.auth0.com/.well-known/jwks.json
        extractFrom:
          headers:
            - name: Authorization
              valuePrefix: "Bearer "
        claimToHeaders:
          - header: x-auth-sub
            claim: sub
  authorization:
    defaultAction: Deny
    rules:
      - name: read-orders
        action: Allow
        principal:
          jwt:
            provider: auth0
            scopes: ["read:orders"]
YAML
cat > "${T}/bad-policy.yaml" <<'YAML'
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: broken
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: orders-api
      namespace: other
  cors:
    allowOrigins: ["*"]
    allowCredentials: true
  jwt:
    providers:
      - name: auth0
        issuer: https://my-tenant.us.auth0.com
        localJWKS:
          type: Inline
          inline: "{}"
  authorization:
    defaultAction: Allow
    rules:
      - name: x
        action: Allow
        principal:
          jwt:
            provider: typo
---
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: route-override
spec:
  targetRefs:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      name: health
  authorization:
    defaultAction: Deny
YAML
for MODE in pyyaml-if-present builtin; do
  if [[ "${MODE}" == builtin ]]; then export AUTH0_ENVOY_GUARD_NO_PYYAML=1; fi
  OUT="$("${G[@]}" lint-policy "${T}/good-policy.yaml")" && ok "[${MODE}] good policy: 0 errors" || { bad "[${MODE}] good policy has errors"; echo "${OUT}"; }
  OUT="$("${G[@]}" lint-policy "${T}/bad-policy.yaml" || true)"
  for needle in 'no trailing slash' 'no audiences' 'localJWKS pins keys' 'fails open' 'a namespace field is not allowed' \
                "references provider 'typo'" "allowOrigins '\\*' with allowCredentials" 'REPLACES a gateway-level jwt' '"policies": 2'; do
    grep -q -- "${needle}" <<<"${OUT}" && ok "[${MODE}] bad policy: ${needle}" || bad "[${MODE}] bad policy missing: ${needle}"
  done
done
unset AUTH0_ENVOY_GUARD_NO_PYYAML

echo "== auth0_envoy_mcp_server.py (stdio) =="
GOOD="$(<"${T}/good.jwt")"
REQ="$(printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"selftest","version":"0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"auth0_envoy_decode_jwt\",\"arguments\":{\"token\":\"Bearer ${GOOD}\",\"expected_audience\":\"https://api.example.com\",\"jwks_url\":\"${ISS}.well-known/jwks.json\"}}}" \
  "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"tools/call\",\"params\":{\"name\":\"auth0_envoy_openid_config\",\"arguments\":{\"issuer\":\"${ISS}\"}}}" \
  "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"auth0_envoy_probe_endpoint\",\"arguments\":{\"url\":\"http://127.0.0.1:${PORT}/api/protected\"}}}" \
  "{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"tools/call\",\"params\":{\"name\":\"auth0_envoy_lint_policy\",\"arguments\":{\"path\":\"${T}/bad-policy.yaml\"}}}" \
  '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"auth0_envoy_lint_policy","arguments":{"path":"/etc/hosts"}}}' \
  "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":\"tools/call\",\"params\":{\"name\":\"auth0_envoy_decode_jwt\",\"arguments\":{\"token\":\"${GOOD}\",\"jwks_url\":\"${T}/jwks.json\"}}}" \
  '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"no_such_tool","arguments":{}}}' \
  'not json')"
OUT="$(echo "${REQ}" | AUTH0_ENVOY_GUARD_ROOT="${T}" "${PY}" "${HERE}/auth0_envoy_mcp_server.py")"
[[ "$(grep -c '"jsonrpc"' <<<"${OUT}")" -eq 10 ]] && ok "10 responses: 9 requests + 1 parse error (notification unanswered)" || bad "wrong response count"
grep -q '"name": "auth0-envoy-guard"' <<<"${OUT}" && ok "initialize returns serverInfo" || bad "no serverInfo"
[[ "$(grep -o '"name": "auth0_envoy_[a-z_]*"' <<<"${OUT}" | sort -u | wc -l | tr -d ' ')" -eq 4 ]] && ok "tools/list has 4 tools" || bad "tools/list count"
grep -q 'RS256 signature valid' <<<"${OUT}" && ok "decode_jwt verifies via jwks_url" || bad "decode_jwt did not verify"
grep -q 'fixture-kid-1' <<<"${OUT}" && ok "openid_config lists kid" || bad "openid_config missing kid"
grep -q '\\"status\\": 401' <<<"${OUT}" && ok "probe reports 401" || bad "probe missing 401"
grep -q 'fails open' <<<"${OUT}" && ok "lint_policy by path inside root" || bad "lint_policy by path failed"
grep -q 'only .yaml/.yml/.json files are read' <<<"${OUT}" && ok "non-manifest path refused" || bad "non-manifest path not refused"
grep -q 'local files are not read through MCP' <<<"${OUT}" && ok "jwks_url file path refused" || bad "jwks_url file path accepted"
grep -q '"code": -32602' <<<"${OUT}" && grep -q '"code": -32700' <<<"${OUT}" && ok "unknown tool / parse error are JSON-RPC errors" || bad "error codes"
leak_check "${OUT}" "mcp"

echo
if [[ ${FAIL} -eq 0 ]]; then echo "ALL SELFTESTS PASSED"; else echo "SELFTEST FAILURES"; exit 1; fi
