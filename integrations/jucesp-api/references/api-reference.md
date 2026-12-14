# JUCESP / Prodesp APIs — Reference

Companion to `SKILL.md`. Portal & auth model, the three JUCESP products + the NIRE sibling lookup, field
tables, the SP-coverage decision, and the (inferred) error envelope.

> **Confidence:** the Prodesp/JUCESP portal is **JS-rendered and partly login/convênio-gated**. Concrete
> paths, exact field names, scopes, and token endpoints were **not directly captured**. Everything marked
> *(confirm)* is **inferred** — verify against the live portal (https://api.prodesp.sp.gov.br/) and the
> convênio documentation before pinning an integration. The **product names** and the **coverage/limitation
> facts** below were confirmed in a provider evaluation; most wire-level detail is inferred.

---

## Portal, auth & environments

| | Value |
|--|--|
| Portal de APIs | `https://api.prodesp.sp.gov.br/` (confirmed) |
| Cadastro de aplicação | `https://api.prodesp.sp.gov.br/cadastro-de-aplicacao` (confirmed) |
| Catálogo JUCESP | `https://api.prodesp.sp.gov.br/portaldeapis/category/cat%C3%A1logo-de-apis/apis-para-governo/jucesp` (confirmed) |
| Integrador estadual | `https://integrador.sp.gov.br/` (confirmed) |
| Auth | OAuth 2.0 **client_credentials** via **IDP.SP.GOV.BR** (confirmed model; exact token URL *(confirm)*) |
| Credentials | **Client ID + Secret Token** issued by IDP.SP.GOV.BR for the registered app (confirmed) |
| Call header | `Authorization: Bearer <access_token>` *(confirm)* |
| Environments | homologação → produção, provisioned via the convênio (confirmed model) |
| Pricing | **not public / agreement-based**: per transaction (volume) + one-off dev fee per API (confirmed; numbers not published) |

### Access requires a convênio (not just registration)

```
1. Register the application on the Prodesp portal  → Client ID + Secret (IDP.SP.GOV.BR)   (confirmed)
2. Adesão à REDESIM / convênio (VRE | REDESIM)     → grants JUCESP/REDESIM integration    (confirmed model;
                                                      exact path for a private company is (confirm))
3. Homologação                                      → wire & test
4. Produção                                         → real cadastral data
```

Governo-a-governo is the **primary** case. Registration alone does **not** reach produção.

### Token (client_credentials) — inferred shape

```bash
curl -X POST "https://idp.sp.gov.br/oauth/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials" \
  -d "client_id=$PRODESP_CLIENT_ID" \
  -d "client_secret=$PRODESP_CLIENT_SECRET"                 # (confirm exact URL, scopes + expiry)
```

```jsonc
// (confirm) typical OAuth response
{ "access_token": "<token — cache in memory until expiry, never log/persist>",
  "token_type": "Bearer", "expires_in": 3600 }
```

Cache the token until expiry; refresh on `401`. **Never** log or persist the token, Client ID, or Secret.

---

## The three JUCESP products (+ the NIRE sibling lookup)

| Product | Returns | Input | Coverage | Confidence |
|---------|---------|-------|----------|------------|
| **`jucesp-rfb`** | Situação da empresa na **Receita Federal** | CNPJ *(confirm)* | RFB national by nature; **national exposure of THIS product vs SP/REDESIM-only is (confirm)** | name confirmed; wire inferred |
| **`jucesp-empresas-por-cnpj`** | Empresa + **NIRE** for a CNPJ (the lookup that unlocks `jucesp-cnaes`) | **CNPJ** | **SP-only** | name *(confirm)*; role confirmed |
| **`jucesp-cnaes`** | **CNAEs** principal + secundárias | **NIRE** | **SP-only** | name confirmed; wire inferred |
| **`cdesp-empresas`** | **Representantes/sócios e seus poderes** | **NIRE and/or CNPJ** *(confirm)* | **SP-only** | name confirmed; wire inferred |

> **DECISIVE LIMITATION:** `cdesp-empresas` and `jucesp-cnaes` only cover companies registered at the **SP
> Junta Comercial**. Companies of other Juntas (**JUCERJA, JUCEMG**, …) **do not appear**. JUCESP is an
> enrichment/verification layer for SP companies on top of a national source — never the primary
> onboarding gate for a national book.

---

### `jucesp-rfb` — situação na Receita Federal

```jsonc
// GET  .../jucesp-rfb?cnpj=<cnpj>           (path + params (confirm))
// 200  (shape (confirm))
{ "cnpj": "<cnpj>", "situacaoCadastral": "ATIVA", "dataSituacao": "2020-01-01" }
```

Use to confirm "empresa ATIVA" before onboarding an **SP** company. **If `jucesp-rfb` national exposure is
unconfirmed, use the national source for RFB situação** of non-SP companies.

---

### `jucesp-empresas-por-cnpj` — CNPJ → NIRE (the prerequisite lookup)

```jsonc
// GET  .../jucesp-empresas-por-cnpj?cnpj=<cnpj>     (path + name (confirm))
// 200  (shape (confirm))
{ "cnpj": "<cnpj>", "nire": "<nire>", "razaoSocial": "EMPRESA SP LTDA" }
```

`nire` is the key for `jucesp-cnaes` (and possibly `cdesp-empresas` when you only hold a CNPJ). A `404`
here typically means **"not an SP company"** → fall back to the national source, do not fail the company.

---

### `jucesp-cnaes` — CNAEs by NIRE (SP-only)

```jsonc
// GET  .../jucesp-cnaes?nire=<nire>               (path + params (confirm))  — NIRE, NOT CNPJ
// 200  (shape (confirm))
{ "nire": "<nire>",
  "cnaePrincipal": { "codigo": "6499905", "descricao": "..." },
  "cnaesSecundarios": [ { "codigo": "6619302", "descricao": "..." } ] }
```

**Chaining is mandatory:** `jucesp-empresas-por-cnpj` (CNPJ → NIRE) → `jucesp-cnaes` (NIRE → CNAEs). There
is no CNPJ entry point to `jucesp-cnaes`.

---

### `cdesp-empresas` — representantes e poderes (SP-only, highest value)

```jsonc
// GET  .../cdesp-empresas?nire=<nire>   (or ?cnpj=<cnpj>)   (path + params (confirm))
// 200  (shape (confirm))
{ "nire": "<nire>",
  "representantes": [
    { "nome": "...", "cpf": "***", "cargo": "ADMINISTRADOR",
      "poderes": "pode assinar isoladamente", "podeAssinar": true } ] }
```

The standout use: at the signature step, confirm the person placed in the signature envelope is in
`representantes` with `podeAssinar` powers per the Junta record. PII-heavy — log only the *decision*, never
the names/CPFs.

---

## The SP-coverage decision (always before any JUCESP call)

```
national source (national CNPJ lookup) → Junta/UF of registration
   ├── SP        → enrich via JUCESP (rfb / nire lookup → cnaes / cdesp powers)
   └── not SP    → DO NOT call JUCESP → use the national source (no JUCESP enrichment)
```

- A JUCESP **miss is not a company failure** — it usually means the company is registered in another Junta.
- Only the **national source** can gate a national onboarding. JUCESP is advisory enrichment for SP
  companies.

---

## Error envelope (inferred — confirm against the live portal)

```jsonc
// (confirm) exact shape — Prodesp/IDP error bodies were not captured
{ "error": "invalid_request", "error_description": "..." }
```

| Status | Cause | Action |
|--------|-------|--------|
| 400 | malformed CNPJ/NIRE, missing param | validate input, map to field (no PII in logs) |
| 401 | bad/expired token, wrong Client ID/Secret | refresh token / fix creds; mint via IDP.SP |
| 403 | convênio/scope not granted for product or environment | check convênio + environment |
| 404 | **often "not an SP company"** | **fall back to national source — do not fail the company** |
| 429 | rate/quota limit (per-transaction billing) | jittered backoff, retry idempotently |
| 5xx | upstream outage | timeout + fall back to national source |

Never log the CNPJ/NIRE/representante data; log a correlation id, the product, the environment, and the
error *category*.

---

## Confirmed vs inferred — quick map

| Confirmed | Inferred / `(confirm)` |
|-----------|------------------------|
| Portal, cadastro-de-aplicação, catálogo JUCESP, integrador URLs | Exact API base paths per product |
| Client ID + Secret via IDP.SP.GOV.BR, client_credentials model | Exact token endpoint, scopes, expiry, call header |
| Convênio/REDESIM (VRE\|REDESIM) access; homolog→prod; governo-a-governo | Exact convênio path for a private company |
| Pricing model (per transaction + dev fee; not public) | The actual numbers + SLA |
| Three products + their coverage (SP-only for cdesp/cnaes) | All wire-level field names & response shapes |
| `jucesp-cnaes` keyed by NIRE → needs CNPJ→NIRE chaining | Exact name/path of `jucesp-empresas-por-cnpj` |
| DECISIVE LIMITATION (SP-only; other Juntas absent) | `jucesp-rfb` national vs SP-pipeline exposure |
