#!/usr/bin/env python3
"""auth0_envoy_guard.py — read-only, value-free checks for Auth0 + Envoy Gateway auth.

Standard library only (Python 3.9+). Nothing here writes to Auth0, to a cluster or to disk,
and nothing prints a token or a secret: JWT signatures are replaced by their length, and the
token itself is never echoed.

Subcommands
  jwt          decode a JWT read from stdin or from an env var (never from argv), check
               alg / kid / iss trailing slash / aud / exp / scope / gty / namespaced claims,
               optionally verify the RS256 signature against a JWKS (URL or file)
  oidc-config  GET <issuer>/.well-known/openid-configuration and the JWKS; report the exact
               issuer string, jwks_uri and the key ids (no key material)
  probe        GET an endpoint with no token and with a garbage token; expect 401 and report
               WWW-Authenticate + CORS headers on the 401 (the CORS-masked-401 trap)
  lint-policy  lint Envoy Gateway SecurityPolicy manifests (YAML or JSON, multi-document)

Exit codes: 0 no ERROR finding, 1 at least one ERROR, 2 usage / input error.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

MAX_FETCH_BYTES = 1024 * 1024
TIMEOUT = 10
USER_AGENT = "auth0-envoy-guard/1.0"
LOCAL_HOSTS = {"localhost", "127.0.0.1", "::1"}

STANDARD_CLAIMS = {
    "iss", "sub", "aud", "exp", "nbf", "iat", "jti", "azp", "scope", "gty", "permissions",
    "org_id", "org_name", "sid", "nonce", "auth_time", "acr", "amr", "at_hash", "c_hash",
    "name", "given_name", "family_name", "nickname", "email", "email_verified", "picture",
    "updated_at", "locale", "client_id",
}


class GuardError(Exception):
    """Input or network problem: reported, never a crash."""


def finding(level: str, check: str, message: str) -> dict:
    return {"level": level, "check": check, "message": message}


def _errors(findings: list[dict]) -> int:
    return sum(f["level"] == "ERROR" for f in findings)


# ---------------------------------------------------------------- JWT


def _b64url_decode(part: str) -> bytes:
    pad = "=" * (-len(part) % 4)
    try:
        return base64.urlsafe_b64decode(part + pad)
    except (ValueError, TypeError) as e:
        raise GuardError(f"invalid base64url segment: {e}") from None


def split_jwt(token: str) -> tuple[dict, dict, bytes, bytes]:
    token = token.strip()
    if token.lower().startswith("bearer "):
        token = token[7:].strip()
    parts = token.split(".")
    if len(parts) != 3:
        raise GuardError(
            f"not a JWS JWT ({len(parts)} dot-separated parts). An Auth0 access token that is not a "
            "JWT is opaque: the token request was made without an `audience` (or the audience is "
            "only the /userinfo endpoint). Encrypted JWE tokens (5 parts) are not decoded here.")
    try:
        header = json.loads(_b64url_decode(parts[0]))
        claims = json.loads(_b64url_decode(parts[1]))
    except json.JSONDecodeError as e:
        raise GuardError(f"header or payload is not JSON: {e}") from None
    if not isinstance(header, dict) or not isinstance(claims, dict):
        raise GuardError("header and payload must be JSON objects")
    signing_input = f"{parts[0]}.{parts[1]}".encode("ascii")
    return header, claims, _b64url_decode(parts[2]), signing_input


def _aud_list(aud: Any) -> list[str]:
    if aud is None:
        return []
    return [aud] if isinstance(aud, str) else [str(a) for a in aud]


def check_claims(header: dict, claims: dict, *, expected_issuer: str | None = None,
                 expected_audience: str | None = None, required_scopes: list[str] | None = None,
                 now: float | None = None, claim_namespace: str | None = None) -> list[dict]:
    now = time.time() if now is None else now
    out: list[dict] = []

    alg = header.get("alg")
    if alg == "RS256":
        out.append(finding("OK", "alg", "RS256"))
    elif isinstance(alg, str) and alg.startswith("HS"):
        out.append(finding("ERROR", "alg", f"{alg}: symmetric signing, the client secret can forge tokens; use RS256"))
    elif alg == "none":
        out.append(finding("ERROR", "alg", "alg none: unsigned token"))
    else:
        out.append(finding("WARN", "alg", f"{alg}: Auth0 APIs normally sign with RS256"))
    if not header.get("kid"):
        out.append(finding("WARN", "kid", "no kid in header: the gateway cannot pick a key from the JWKS"))

    iss = claims.get("iss")
    if not iss:
        out.append(finding("ERROR", "iss", "no iss claim"))
    else:
        host = urllib.parse.urlparse(iss).hostname or ""
        if not iss.endswith("/"):
            level = "WARN" if host.endswith(".auth0.com") else "INFO"
            out.append(finding(level, "iss", f"iss {iss!r} has no trailing slash; Auth0 issuers end with '/' "
                                             "and the gateway compares byte for byte"))
        if expected_issuer is not None:
            if iss == expected_issuer:
                out.append(finding("OK", "iss", "matches the expected issuer exactly"))
            elif iss.rstrip("/") == expected_issuer.rstrip("/"):
                out.append(finding("ERROR", "iss", f"differs from expected {expected_issuer!r} only by the trailing "
                                                   "slash: every token gets 401"))
            else:
                out.append(finding("ERROR", "iss", f"{iss!r} != expected {expected_issuer!r} (other tenant/domain?)"))

    auds = _aud_list(claims.get("aud"))
    if not auds:
        out.append(finding("ERROR", "aud", "no aud claim"))
    else:
        if all(a.endswith("/userinfo") for a in auds):
            out.append(finding("ERROR", "aud", "audience is only /userinfo: no API audience was requested"))
        if expected_audience is not None:
            if expected_audience in auds:
                out.append(finding("OK", "aud", f"contains {expected_audience!r}"))
            else:
                out.append(finding("ERROR", "aud", f"{auds} does not contain {expected_audience!r}: wrong audience -> 401"))

    exp = claims.get("exp")
    if not isinstance(exp, (int, float)):
        out.append(finding("ERROR", "exp", "no numeric exp claim"))
    else:
        left = int(exp - now)
        if left <= 0:
            out.append(finding("ERROR", "exp", f"expired {-left}s ago"))
        else:
            out.append(finding("OK", "exp", f"expires in {left}s"))
        iat = claims.get("iat")
        if isinstance(iat, (int, float)):
            life = int(exp - iat)
            level = "WARN" if life > 86400 else "INFO"
            out.append(finding(level, "lifetime", f"{life}s from iat to exp; a JWT cannot be revoked before exp"))
    nbf = claims.get("nbf")
    if isinstance(nbf, (int, float)) and nbf > now + 60:
        out.append(finding("ERROR", "nbf", f"not valid for another {int(nbf - now)}s"))

    scopes = str(claims.get("scope") or "").split()
    if required_scopes:
        missing = [s for s in required_scopes if s not in scopes]
        if missing:
            out.append(finding("ERROR", "scope", f"missing {missing}: an authorization rule requiring them returns 403"))
        else:
            out.append(finding("OK", "scope", f"has {required_scopes}"))

    gty = claims.get("gty")
    sub = str(claims.get("sub") or "")
    is_m2m = gty == "client-credentials" or (isinstance(gty, list) and "client-credentials" in gty)
    if is_m2m and not sub.endswith("@clients"):
        out.append(finding("WARN", "gty", "gty is client-credentials but sub does not end in @clients"))
    if not is_m2m and sub.endswith("@clients"):
        out.append(finding("WARN", "gty", "sub ends in @clients but gty is not client-credentials"))

    for key in sorted(claims):
        if key in STANDARD_CLAIMS:
            continue
        if key.startswith(("http://", "https://")):
            host = urllib.parse.urlparse(key).hostname or ""
            if host.endswith(("auth0.com", "webtask.io", "webtask.run")):
                out.append(finding("WARN", "claims", f"{key!r} uses an Auth0-owned namespace; Auth0 drops it"))
            elif claim_namespace and not key.startswith(claim_namespace):
                out.append(finding("INFO", "claims", f"{key!r} is outside the expected namespace {claim_namespace!r}"))
        else:
            out.append(finding("WARN", "claims", f"{key!r} is not namespaced; use a URL you own "
                                                 "(non-namespaced custom claims are refused on Auth0 API audiences)"))
    return out


def summarize(header: dict, claims: dict, signature: bytes) -> dict:
    gty = claims.get("gty")
    kind = "m2m" if gty == "client-credentials" or str(claims.get("sub", "")).endswith("@clients") else "user"
    return {
        "kind": kind,
        "header": header,
        "claims": claims,
        "signature": f"<redacted {len(signature)} bytes>",
        "scopes": str(claims.get("scope") or "").split(),
        "audiences": _aud_list(claims.get("aud")),
    }


# -- RS256 verification (PKCS#1 v1.5, SHA-256), stdlib only

_SHA256_DIGESTINFO = bytes.fromhex("3031300d060960864801650304020105000420")


def _int_from_b64(s: str) -> int:
    return int.from_bytes(_b64url_decode(s), "big")


def rs256_verify(signing_input: bytes, signature: bytes, n: int, e: int) -> bool:
    k = (n.bit_length() + 7) // 8
    if len(signature) != k:
        return False
    s = int.from_bytes(signature, "big")
    if s >= n:
        return False
    em = pow(s, e, n).to_bytes(k, "big")
    t = _SHA256_DIGESTINFO + hashlib.sha256(signing_input).digest()
    if k < len(t) + 11:
        return False
    expected = b"\x00\x01" + b"\xff" * (k - len(t) - 3) + b"\x00" + t
    return em == expected


def verify_with_jwks(header: dict, signing_input: bytes, signature: bytes, jwks: dict) -> dict:
    if header.get("alg") != "RS256":
        return finding("ERROR", "signature", f"alg {header.get('alg')} not verifiable here (RS256 only)")
    keys = jwks.get("keys") if isinstance(jwks, dict) else None
    if not isinstance(keys, list):
        return finding("ERROR", "signature", "JWKS has no keys array")
    kid = header.get("kid")
    cands = [k for k in keys if isinstance(k, dict) and k.get("kty") == "RSA" and (kid is None or k.get("kid") == kid)]
    if not cands:
        return finding("ERROR", "signature", f"kid {kid!r} not in the JWKS (token from another tenant, or a rotated key)")
    for key in cands:
        try:
            if rs256_verify(signing_input, signature, _int_from_b64(key["n"]), _int_from_b64(key["e"])):
                return finding("OK", "signature", f"RS256 signature valid for kid {key.get('kid')!r}")
        except (KeyError, GuardError):
            continue
    return finding("ERROR", "signature", "RS256 signature does NOT verify against the JWKS key")


# ---------------------------------------------------------------- HTTP (GET/OPTIONS only)


def _check_url(url: str) -> None:
    p = urllib.parse.urlparse(url)
    if p.scheme == "https":
        return
    if p.scheme == "http" and (p.hostname or "") in LOCAL_HOSTS:
        return
    raise GuardError(f"refusing {url!r}: only https:// (or http:// on localhost) is fetched")


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):  # report redirects instead of following them
        return None


_OPENER = urllib.request.build_opener(_NoRedirect)


def http_request(url: str, method: str = "GET", headers: dict | None = None) -> tuple[int, dict, bytes]:
    _check_url(url)
    if method not in {"GET", "HEAD", "OPTIONS"}:
        raise GuardError(f"method {method} not allowed (read-only)")
    req = urllib.request.Request(url, method=method, headers={"User-Agent": USER_AGENT, **(headers or {})})
    try:
        with _OPENER.open(req, timeout=TIMEOUT) as r:
            return r.status, {k.lower(): v for k, v in r.headers.items()}, r.read(MAX_FETCH_BYTES)
    except urllib.error.HTTPError as e:
        body = e.read(MAX_FETCH_BYTES) if e.fp else b""
        return e.code, {k.lower(): v for k, v in (e.headers or {}).items()}, body
    except (urllib.error.URLError, OSError) as e:
        raise GuardError(f"{method} {url}: {e}") from None


def fetch_json(url: str) -> Any:
    status, _, body = http_request(url)
    if status != 200:
        raise GuardError(f"GET {url} -> HTTP {status}")
    try:
        return json.loads(body)
    except json.JSONDecodeError as e:
        raise GuardError(f"GET {url}: not JSON ({e})") from None


def load_jwks(source: str) -> dict:
    if source.startswith(("https://", "http://")):
        return fetch_json(source)
    with open(source, encoding="utf-8") as f:
        return json.load(f)


def check_openid_config(issuer: str) -> dict:
    issuer = issuer.strip()
    if "://" not in issuer:
        issuer = "https://" + issuer
    url = issuer.rstrip("/") + "/.well-known/openid-configuration"
    doc = fetch_json(url)
    out: list[dict] = []
    real_iss = doc.get("issuer")
    if real_iss == issuer:
        out.append(finding("OK", "issuer", f"discovery issuer equals the input exactly: {real_iss!r}"))
    elif isinstance(real_iss, str) and real_iss.rstrip("/") == issuer.rstrip("/"):
        out.append(finding("ERROR", "issuer", f"discovery says {real_iss!r}, input was {issuer!r}: copy the discovery value "
                                              "(trailing slash included) into SecurityPolicy jwt.providers[].issuer"))
    else:
        out.append(finding("ERROR", "issuer", f"discovery issuer {real_iss!r} does not match {issuer!r}"))
    jwks_uri = doc.get("jwks_uri")
    kids: list[dict] = []
    if not jwks_uri:
        out.append(finding("ERROR", "jwks_uri", "discovery document has no jwks_uri"))
    else:
        jwks = fetch_json(jwks_uri)
        for k in jwks.get("keys", []) if isinstance(jwks, dict) else []:
            if isinstance(k, dict):
                kids.append({f: k.get(f) for f in ("kid", "kty", "alg", "use") if f in k})
        out.append(finding("OK" if kids else "ERROR", "jwks", f"{len(kids)} key(s) published"))
    algs = doc.get("id_token_signing_alg_values_supported")
    return {
        "issuer": real_iss,
        "jwks_uri": jwks_uri,
        "authorization_endpoint": doc.get("authorization_endpoint"),
        "token_endpoint": doc.get("token_endpoint"),
        "id_token_signing_alg_values_supported": algs,
        "grant_types_supported": doc.get("grant_types_supported"),
        "keys": kids,
        "findings": out,
        "errors": _errors(out),
    }


_CORS_HEADERS = ("access-control-allow-origin", "access-control-allow-credentials",
                 "access-control-allow-methods", "access-control-allow-headers", "vary")


def probe_endpoint_auth(url: str, origin: str | None = None) -> dict:
    out: list[dict] = []
    results = []
    base = {"Origin": origin} if origin else {}
    cases = [("no-token", base), ("garbage-token", {**base, "Authorization": "Bearer invalid.token.value"})]
    for name, headers in cases:
        status, resp_headers, _ = http_request(url, "GET", headers)
        cors = {h: resp_headers[h] for h in _CORS_HEADERS if h in resp_headers}
        results.append({"case": name, "status": status,
                        "www-authenticate": resp_headers.get("www-authenticate"), "cors": cors})
        if status == 401:
            out.append(finding("OK", name, "401"))
        elif status in (301, 302, 303, 307, 308):
            out.append(finding("WARN", name, f"{status} redirect to {resp_headers.get('location')!r}: "
                                             "an oidc (cookie) policy, not a bearer API policy"))
        elif status == 403:
            out.append(finding("WARN", name, "403: rejected, but 401 is expected for a missing/invalid token"))
        elif 200 <= status < 300:
            out.append(finding("ERROR", name, f"{status}: the endpoint answered WITHOUT a valid token — policy not attached?"))
        else:
            out.append(finding("WARN", name, f"unexpected HTTP {status}"))
        if origin and status == 401 and "access-control-allow-origin" not in resp_headers:
            out.append(finding("WARN", name, "401 carries no Access-Control-Allow-Origin: the browser will report a CORS "
                                             "error instead of the 401 (add cors to the same SecurityPolicy)"))
    if origin:
        status, resp_headers, _ = http_request(url, "OPTIONS", {
            "Origin": origin, "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "authorization"})
        cors = {h: resp_headers[h] for h in _CORS_HEADERS if h in resp_headers}
        results.append({"case": "preflight", "status": status, "cors": cors})
        if 200 <= status < 300 and "access-control-allow-origin" in resp_headers:
            out.append(finding("OK", "preflight", f"{status} with CORS headers"))
        else:
            out.append(finding("WARN", "preflight", f"preflight {status} without allow-origin: browsers block the call"))
    return {"url": url, "origin": origin, "results": results, "findings": out, "errors": _errors(out)}


# ---------------------------------------------------------------- YAML (subset) for policy lint


def _scalar(tok: str) -> Any:
    tok = tok.strip()
    if not tok:
        return None
    if tok[0] in "\"'" and tok[-1] == tok[0] and len(tok) >= 2:
        inner = tok[1:-1]
        return inner.replace("''", "'") if tok[0] == "'" else bytes(inner, "utf-8").decode("unicode_escape")
    if tok.startswith("[") and tok.endswith("]"):
        return [_scalar(x) for x in _split_flow(tok[1:-1])]
    if tok.startswith("{") and tok.endswith("}"):
        d = {}
        for item in _split_flow(tok[1:-1]):
            k, _, v = item.partition(":")
            d[str(_scalar(k))] = _scalar(v)
        return d
    low = tok.lower()
    if low in ("true", "false"):
        return low == "true"
    if low in ("null", "~"):
        return None
    if re.fullmatch(r"-?\d+", tok):
        return int(tok)
    return tok


def _split_flow(s: str) -> list[str]:
    parts, depth, cur, quote = [], 0, "", None
    for ch in s:
        if quote:
            cur += ch
            if ch == quote:
                quote = None
            continue
        if ch in "\"'":
            quote = ch
        elif ch in "[{":
            depth += 1
        elif ch in "]}":
            depth -= 1
        elif ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
            continue
        cur += ch
    if cur.strip():
        parts.append(cur)
    return [p.strip() for p in parts if p.strip()]


def _strip_comment(line: str) -> str:
    quote = None
    for i, ch in enumerate(line):
        if quote:
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
        elif ch == "#" and (i == 0 or line[i - 1] in " \t"):
            return line[:i].rstrip()
    return line.rstrip()


def _split_kv(text: str) -> tuple[str, str] | None:
    quote = None
    depth = 0
    for i, ch in enumerate(text):
        if quote:
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
        elif ch in "[{":
            depth += 1
        elif ch in "]}":
            depth -= 1
        elif ch == ":" and depth == 0 and (i + 1 == len(text) or text[i + 1] == " "):
            return text[:i].strip().strip("\"'"), text[i + 1:].strip()
    return None


def _parse_block(lines: list[tuple[int, str]], i: int, indent: int) -> tuple[Any, int]:
    if i >= len(lines):
        return None, i
    ind, text = lines[i]
    if text.startswith("- ") or text == "-":
        seq = []
        while i < len(lines) and lines[i][0] == indent and (lines[i][1].startswith("- ") or lines[i][1] == "-"):
            rest = lines[i][1][2:].strip() if lines[i][1] != "-" else ""
            if not rest:
                val, i = _parse_block(lines, i + 1, lines[i + 1][0]) if i + 1 < len(lines) and lines[i + 1][0] > indent else (None, i + 1)
                seq.append(val)
                continue
            kv = _split_kv(rest)
            if kv and not rest.startswith(("[", "{", "\"", "'")):
                # "- key: value" starts a mapping whose other keys sit at indent + 2
                lines[i] = (indent + 2, rest)
                val, i = _parse_block(lines, i, indent + 2)
                seq.append(val)
            else:
                seq.append(_scalar(rest))
                i += 1
        return seq, i
    mapping: dict = {}
    while i < len(lines) and lines[i][0] == indent:
        text = lines[i][1]
        if text.startswith("- "):
            break
        kv = _split_kv(text)
        if not kv:
            raise GuardError(f"cannot parse YAML line: {text!r} (install PyYAML or pass JSON)")
        key, rest = kv
        if rest in ("|", ">", "|-", ">-"):
            i += 1
            block = []
            while i < len(lines) and lines[i][0] > indent:
                block.append(lines[i][1])
                i += 1
            mapping[key] = "\n".join(block)
            continue
        if rest:
            mapping[key] = _scalar(rest)
            i += 1
            continue
        i += 1
        if i < len(lines) and (lines[i][0] > indent or (lines[i][0] == indent and lines[i][1].startswith("- "))):
            val, i = _parse_block(lines, i, lines[i][0])
            mapping[key] = val
        else:
            mapping[key] = None
    return mapping, i


def parse_yaml_subset(text: str) -> list[Any]:
    docs, cur = [], []
    for raw in text.splitlines():
        if raw.strip() == "---" or raw.startswith("--- "):
            docs.append(cur)
            cur = []
            continue
        line = _strip_comment(raw)
        if not line.strip():
            continue
        cur.append((len(line) - len(line.lstrip(" ")), line.strip()))
    docs.append(cur)
    out = []
    for d in docs:
        if d:
            val, _ = _parse_block(d, 0, d[0][0])
            out.append(val)
    return out


def load_manifests(text: str) -> list[Any]:
    s = text.lstrip()
    if s.startswith(("{", "[")):
        doc = json.loads(s)
        if isinstance(doc, dict) and doc.get("kind") == "List":
            return doc.get("items", [])
        return doc if isinstance(doc, list) else [doc]
    if not os.environ.get("AUTH0_ENVOY_GUARD_NO_PYYAML"):
        try:
            import yaml  # type: ignore
            return [d for d in yaml.safe_load_all(text) if d is not None]
        except ImportError:
            pass
    return parse_yaml_subset(text)


# ---------------------------------------------------------------- SecurityPolicy lint

_ARRAY_CLAIM_HINT = re.compile(r"(roles|permissions|groups|scopes)$", re.I)


def lint_security_policy(text: str) -> dict:
    docs = load_manifests(text)
    policies = [d for d in docs if isinstance(d, dict) and d.get("kind") == "SecurityPolicy"]
    out: list[dict] = []
    if not policies:
        out.append(finding("ERROR", "kind", "no SecurityPolicy document found"))
    for pol in policies:
        name = (pol.get("metadata") or {}).get("name", "<unnamed>")
        pre = f"{name}: "
        api = str(pol.get("apiVersion", ""))
        if not api.startswith("gateway.envoyproxy.io/"):
            out.append(finding("ERROR", "apiVersion", pre + f"{api!r} is not gateway.envoyproxy.io/*"))
        spec = pol.get("spec") or {}
        refs = spec.get("targetRefs") or ([spec["targetRef"]] if spec.get("targetRef") else [])
        if not refs and not spec.get("targetSelectors"):
            out.append(finding("ERROR", "targetRefs", pre + "no targetRefs/targetRef/targetSelectors: the policy protects nothing"))
        for r in refs if isinstance(refs, list) else []:
            if not isinstance(r, dict):
                continue
            if r.get("kind") not in ("Gateway", "HTTPRoute", "GRPCRoute", "TCPRoute", "UDPRoute", "TLSRoute"):
                out.append(finding("ERROR", "targetRefs", pre + f"kind {r.get('kind')!r} is not a Gateway or *Route"))
            if r.get("group") not in (None, "gateway.networking.k8s.io"):
                out.append(finding("ERROR", "targetRefs", pre + f"group {r.get('group')!r} should be gateway.networking.k8s.io"))
            if "namespace" in r:
                out.append(finding("ERROR", "targetRefs", pre + "targetRefs are local: a namespace field is not allowed; "
                                                          "put the policy in the target's namespace"))
            if not r.get("name"):
                out.append(finding("ERROR", "targetRefs", pre + "targetRef without name"))
        jwt = spec.get("jwt")
        authz = spec.get("authorization")
        cors = spec.get("cors")
        oidc = spec.get("oidc")
        provider_names: set[str] = set()
        if jwt:
            providers = jwt.get("providers") or []
            if not providers:
                out.append(finding("ERROR", "jwt", pre + "jwt without providers"))
            if jwt.get("optional"):
                out.append(finding("WARN", "jwt", pre + "jwt.optional: requests without a token pass; "
                                                  "only safe with an authorization rule that requires a JWT principal"))
            for p in providers:
                if not isinstance(p, dict):
                    continue
                pn = p.get("name", "<unnamed>")
                provider_names.add(pn)
                pp = pre + f"provider {pn}: "
                iss = p.get("issuer")
                if not iss:
                    out.append(finding("ERROR", "issuer", pp + "no issuer: iss is not checked"))
                else:
                    host = urllib.parse.urlparse(str(iss)).hostname or ""
                    if not str(iss).endswith("/"):
                        level = "ERROR" if host.endswith(".auth0.com") else "WARN"
                        out.append(finding(level, "issuer", pp + f"{iss!r} has no trailing slash; Auth0 tokens carry "
                                                                 "'https://<domain>/' and every token would get 401"))
                if not p.get("audiences"):
                    out.append(finding("ERROR", "audiences", pp + "no audiences: a token minted for any other API passes"))
                if p.get("localJWKS"):
                    out.append(finding("ERROR", "jwks", pp + "localJWKS pins keys; the next Auth0 key rotation is an outage"))
                rj = p.get("remoteJWKS") or {}
                uri = rj.get("uri") if isinstance(rj, dict) else None
                if not uri and not p.get("localJWKS"):
                    out.append(finding("ERROR", "jwks", pp + "no remoteJWKS.uri"))
                elif uri:
                    if iss and urllib.parse.urlparse(str(uri)).hostname != urllib.parse.urlparse(str(iss)).hostname:
                        out.append(finding("WARN", "jwks", pp + f"remoteJWKS host differs from issuer host ({uri!r})"))
                    if not str(uri).startswith("https://"):
                        out.append(finding("ERROR", "jwks", pp + "remoteJWKS uri is not https"))
                ef = p.get("extractFrom")
                if not ef:
                    out.append(finding("WARN", "extractFrom", pp + "no extractFrom: Envoy also accepts ?access_token= "
                                                                   "query params, which end up in logs"))
                elif isinstance(ef, dict) and ef.get("params"):
                    out.append(finding("WARN", "extractFrom", pp + "token accepted from query params"))
                for c in p.get("claimToHeaders") or []:
                    if isinstance(c, dict) and _ARRAY_CLAIM_HINT.search(str(c.get("claim", ""))):
                        out.append(finding("WARN", "claimToHeaders", pp + f"claim {c.get('claim')!r} is usually an array; "
                                                                          "claimToHeaders does not forward arrays"))
        if jwt and not authz:
            out.append(finding("WARN", "authorization", pre + "jwt without authorization: any valid token for the audience "
                                                         "passes (fine only if the service checks scopes, with a test)"))
        if authz:
            da = authz.get("defaultAction")
            if da == "Allow":
                out.append(finding("ERROR", "authorization", pre + "defaultAction Allow: fails open"))
            elif da is None:
                out.append(finding("INFO", "authorization", pre + "defaultAction omitted (defaults to Deny); write it explicitly"))
            for rule in authz.get("rules") or []:
                if not isinstance(rule, dict):
                    continue
                pj = ((rule.get("principal") or {}).get("jwt") or {})
                prov = pj.get("provider")
                if prov and prov not in provider_names:
                    out.append(finding("ERROR", "authorization", pre + f"rule {rule.get('name')!r} references provider "
                                                                       f"{prov!r} not defined in this policy"))
        if (authz or cors) and not jwt and not oidc and not spec.get("extAuth") and not spec.get("basicAuth"):
            out.append(finding("WARN", "precedence", pre + "no authentication block: a route-level policy without jwt "
                                                      "REPLACES a gateway-level jwt policy for its target"))
        if jwt and not cors:
            out.append(finding("WARN", "cors", pre + "jwt without cors: a 401 reaches the browser without CORS headers "
                                                "and shows up as a CORS error (ignore for non-browser APIs)"))
        if cors:
            origins = cors.get("allowOrigins") or []
            if "*" in origins and cors.get("allowCredentials"):
                out.append(finding("ERROR", "cors", pre + "allowOrigins '*' with allowCredentials true"))
        if oidc:
            cs = oidc.get("clientSecret")
            if isinstance(cs, str):
                out.append(finding("ERROR", "oidc", pre + "clientSecret must be a Secret reference, not a literal"))
            iss = ((oidc.get("provider") or {}).get("issuer"))
            if iss and urllib.parse.urlparse(str(iss)).hostname and str(iss).find(".auth0.com") > 0 and not str(iss).endswith("/"):
                out.append(finding("WARN", "oidc", pre + "oidc provider issuer without trailing slash"))
    return {"policies": len(policies), "findings": out, "errors": _errors(out)}


# ---------------------------------------------------------------- CLI


def _read_token(args: argparse.Namespace) -> str:
    if args.token_env:
        tok = os.environ.get(args.token_env, "")
        if not tok:
            raise GuardError(f"env var {args.token_env} is empty or unset")
        return tok
    if sys.stdin.isatty():
        raise GuardError("pipe the token on stdin or use --token-env VAR (never pass a token as an argument)")
    return sys.stdin.read()


def decode_and_check(token: str, *, expected_issuer=None, expected_audience=None, required_scopes=None,
                     jwks: dict | None = None, claim_namespace=None, now=None) -> dict:
    header, claims, sig, signing_input = split_jwt(token)
    out = check_claims(header, claims, expected_issuer=expected_issuer, expected_audience=expected_audience,
                       required_scopes=required_scopes, claim_namespace=claim_namespace, now=now)
    if jwks is not None:
        out.append(verify_with_jwks(header, signing_input, sig, jwks))
    res = summarize(header, claims, sig)
    res["findings"] = out
    res["errors"] = _errors(out)
    return res


def _print(obj: Any) -> None:
    print(json.dumps(obj, indent=2, ensure_ascii=False))


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    j = sub.add_parser("jwt", help="decode and check a JWT from stdin or --token-env")
    j.add_argument("--token-env", help="name of the env var holding the token")
    j.add_argument("--issuer")
    j.add_argument("--audience")
    j.add_argument("--scope", action="append", default=[], help="required scope (repeatable)")
    j.add_argument("--jwks", help="JWKS URL or file to verify the RS256 signature")
    j.add_argument("--namespace", help="expected custom-claim namespace prefix")
    o = sub.add_parser("oidc-config", help="fetch discovery + JWKS for an issuer")
    o.add_argument("issuer")
    p = sub.add_parser("probe", help="expect 401 without a token; report CORS on the 401")
    p.add_argument("url")
    p.add_argument("--origin")
    lp = sub.add_parser("lint-policy", help="lint SecurityPolicy manifests")
    lp.add_argument("files", nargs="+", help="YAML/JSON files, '-' for stdin")
    args = ap.parse_args(argv)
    try:
        if args.cmd == "jwt":
            jwks = load_jwks(args.jwks) if args.jwks else None
            res = decode_and_check(_read_token(args), expected_issuer=args.issuer, expected_audience=args.audience,
                                   required_scopes=args.scope or None, jwks=jwks, claim_namespace=args.namespace)
        elif args.cmd == "oidc-config":
            res = check_openid_config(args.issuer)
        elif args.cmd == "probe":
            res = probe_endpoint_auth(args.url, args.origin)
        else:
            results = []
            for f in args.files:
                text = sys.stdin.read() if f == "-" else open(f, encoding="utf-8").read()
                r = lint_security_policy(text)
                r["file"] = f
                results.append(r)
            res = results[0] if len(results) == 1 else {"files": results, "errors": sum(r["errors"] for r in results)}
    except (GuardError, OSError, json.JSONDecodeError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    _print(res)
    return 1 if res.get("errors") else 0


if __name__ == "__main__":
    sys.exit(main())
