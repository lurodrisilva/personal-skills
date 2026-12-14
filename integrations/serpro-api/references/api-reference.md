# Serpro APIs — Reference (Consulta CNPJ + Datavalid V4)

Companion to `SKILL.md`. Endpoint catalog, the Consulta CNPJ tier matrix, the Datavalid capability
surface, the OAuth token contract, the pricing table, and the error table. Fields/paths marked
*(confirm)* should be verified against the official docs before pinning an integration — the API
evolves and some pages were not directly captured:

- Consulta CNPJ: https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/
- Datavalid: https://apicenter.estaleiro.serpro.gov.br/documentacao/datavalid/

---

## Hosts and auth

| | Value |
|--|--|
| Consulta CNPJ — production | `https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-v2/` |
| Consulta CNPJ — trial | `https://gateway.apiserpro.serpro.gov.br/consulta-cnpj-df-trial/v2/` (**mock data**) |
| Datavalid (V4) — base | `https://gateway.apiserpro.serpro.gov.br/datavalid/v4/` *(confirm exact base/path)* |
| Auth flow | OAuth2 — Consumer Key + Consumer Secret → token endpoint → **Bearer token (1h)** |
| Token endpoint | `POST https://gateway.apiserpro.serpro.gov.br/token` (confirmed in the quick-start doc) |
| API auth header | `Authorization: Bearer <access_token>` — **not** the raw key/secret |
| Token lifetime | ~**3600 s (1 h)** — cache and reuse; refresh on `401` |

Both products share **one** Consumer Key/Secret pair and therefore **one** token.

### Token request

```http
POST https://gateway.apiserpro.serpro.gov.br/token
Authorization: Basic base64(ConsumerKey:ConsumerSecret)
Content-Type: application/x-www-form-urlencoded

grant_type=client_credentials
```

```jsonc
// 200
{
  "access_token": "<token>",
  "token_type": "Bearer",
  "expires_in": 3600                     // ~1 h — cache and reuse, refresh on 401
}
```

> Standard Serpro gateway (WSO2) OAuth2 `client_credentials` pattern — Basic-auth the key:secret to
> mint, then Bearer the token on calls. Token endpoint confirmed against the Consulta CNPJ
> [quick-start](https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/quick_start/).

---

## Consulta CNPJ — tiers

The official RFB cadastral source. **One CNPJ in, cadastral data out.** Three tiers, increasing
breadth and price. Path shape `{tier}/{cnpj}` confirmed for Básica (the quick-start curl uses
`/basica/{cnpj}`); Empresa path *(confirm)*.

| Tier | Path | Returns (delta over the previous tier) |
|------|------|----------------------------------------|
| **Básica** | `GET /basica/{cnpj}` | `situacao_cadastral` (+ data/motivo), full address, **`cnae_fiscal`** (principal + secondary), **`natureza_juridica`**, telefone, `nome_empresarial`/`nome_fantasia`, capital social |
| **QSA** | `GET /qsa/{cnpj}` | Básica **+ quadro de sócios e administradores** (`qsa[]`) **+ opção pelo MEI / pelo Simples** |
| **Empresa** | `GET /empresa/{cnpj}` *(confirm)* | Básica + QSA **+ CPF/CNPJ dos sócios** (the identifiers behind each member of the `qsa`) |

### Sample CNPJs (trial/mock host)

The vendor quick-start lists the sample identifiers accepted by the trial host. Look them up there
rather than hard-coding them; the set covers:

| Case | Estado | Note |
|------|--------|------|
| Active company | Ativa | includes Básica + QSA data |
| Alphanumeric identifier | Ativa | the new alphanumeric CNPJ format |
| Suspended company | Suspensa | exercises a non-active `situacao_cadastral` |

> **Tier discipline:** Básica answers the onboarding gate and CNAE matching; only escalate to QSA /
> Empresa when you actually need the quadro societário or the partners' documents. Cost rises per
> tier (table below).

### `GET /basica/{cnpj}` — shape (essentials, *confirm*)

```jsonc
{
  "ni": "<cnpj>",                          // the queried CNPJ
  "nome_empresarial": "EMPRESA EXEMPLO LTDA",
  "nome_fantasia": "EXEMPLO",
  "situacao_cadastral": {
    "codigo": "02",                        // 02 = ATIVA (confirm enumeration)
    "data": "2005-11-03",
    "motivo": ""
  },
  "natureza_juridica": { "codigo": "2062", "descricao": "Sociedade Empresária Limitada" },
  "cnae_fiscal": { "codigo": "6201501", "descricao": "..." },   // used for sector matching
  "cnaes_secundarios": [ /* ... */ ],
  "endereco": { "logradouro": "...", "numero": "...", "bairro": "...",
                "municipio": "...", "uf": "SP", "cep": "01234567" },
  "telefones": [ { "ddd": "11", "numero": "..." } ],
  "capital_social": 100000.0
}
```

`situacao_cadastral.codigo` enumeration (typical RFB): `01` Nula · `02` Ativa · `03` Suspensa ·
`04` Inapta · `08` Baixada *(confirm against the docs)*. **Your policy decides which value blocks
onboarding** — the API only reports it.

### `GET /qsa/{cnpj}` and `GET /empresa/{cnpj}` (deltas)

```jsonc
{
  // ... all Básica fields, plus:
  "qsa": [
    { "nome_socio": "FULANO DE TAL",
      "qualificacao": "49",                // sócio-administrador, etc. (confirm)
      "cpf_cnpj_socio": "***000000**"      // present at the EMPRESA tier (confirm masking)
    }
  ],
  "opcao_mei": false,
  "opcao_simples": { "optante": true, "data_opcao": "2018-01-01" }
}
```

---

## Datavalid (V4) — PF identity

Validates a **person (PF)** against RFB/Senatran bases. Request carries the claimed PF data and/or a
biometric sample; response is a **match / score per requested field**. Exact endpoints, request
bodies, and field names are *(confirm)* against the Datavalid docs.

| Capability | What it validates | Notes |
|------------|-------------------|-------|
| **Dados cadastrais** | CPF + nome + data de nascimento (and related cadastral fields) | match/no-match per field |
| **Biometria facial** | a supplied face vs the base photo | returns a similarity verdict |
| **Liveness / prova de vida** | the person is live (anti-spoof) | composed with facial for the strongest tier |
| **Digitais (até 10)** | fingerprint match | up to 10 fingers |
| **Decode QR Code CNH** | read/validate the QR on a digital CNH | extracts/validates CNH data |

```jsonc
// POST /datavalid/v4/<recurso>   (confirm exact path)
// Authorization: Bearer <token>
{
  "key": { "cpf": "<cpf>" },
  "answer": {
    "nome": "FULANO DE TAL",
    "data_nascimento": "1990-01-01"
  }
  // facial/liveness/digital payloads where applicable (confirm field shape)
}
```

```jsonc
// 200 — per-field match verdict (confirm shape)
{
  "cpf": true,
  "nome": { "similaridade": 0.98, "compatibilidade": true },
  "data_nascimento": true
}
```

> Datavalid validates the **legal representative (PF)** at onboarding. If your onboarding scope relies
> on document upload only, facial/liveness is the path for when that requirement is switched on. Keep
> biometric payloads out of logs entirely.

---

## Pricing (public, pay-per-use)

Public list price, **pay-per-use** — **no mensalidade / no setup fee**; **30 dias / 3.000 consultas
grátis** to start. Price falls by **volume tier**. **Snapshot: nov/2025 — confirm current prices on
the API Center before relying on them.**

| Product / tier | Initial-tier price (per call) | Falls by volume to ~ |
|----------------|-------------------------------|----------------------|
| Consulta CNPJ — **Básica** | **R$ 0,6591** | ~R$ 0,025 |
| Consulta CNPJ — **QSA** | **R$ 0,8683** | ~R$ 0,067 |
| Consulta CNPJ — **Empresa** | **R$ 1,1717** | ~R$ 0,108 |
| Datavalid — cadastral simples | **R$ 0,80** | (per volume tier) |
| Datavalid — biométrica c/ prova de vida (composta) | **R$ 2,91** | (per volume tier) |

Cost discipline: the per-call delta between Básica and Empresa is ~2x, and Datavalid biometric is ~4x
the cadastral tier — pick the cheapest product/tier that answers the question (NON-NEGOTIABLE #7).

---

## Contratação e trial (confirmed against the official docs)

Two distinct free paths — do not confuse them:

| Path | Login? | What you get | Limit |
|------|--------|--------------|-------|
| **Demonstração (mock / Swagger)** | **No login** | interactive Swagger against the **trial host** (mock data); paste a trial token, `Try it Out` | — |
| **Degustação (real trial contract)** | Yes — create/login Área do Cliente | **real Consumer Key/Secret** in `cliente.serpro.gov.br` | **30 dias / 3.000 consultas**, then cancel by day 30 or on reaching the cap |

**How to contract (degustação → production):**

1. Loja Serpro product page → **Quero Contratar** ([Consulta CNPJ](https://www.loja.serpro.gov.br/consulta-cnpj/product/consultacnpj) · [Datavalid](https://loja.serpro.gov.br/datavalid)).
2. Login with **SerproID** or create an account (CPF/CNPJ + email).
3. **Signing the contract online requires an `e-CNPJ` (PJ digital certificate).** No e-CNPJ → use the
   **manual form** path (documented for companies without a certificate). A personal CPF/`e-CPF`
   logs in and runs the **mock demo**, but does **not** sign the production/degustação contract for
   the company.
4. ~10 min after signing → **Consumer Key + Consumer Secret** appear in the Área do Cliente
   (`cliente.serpro.gov.br`). These identify the contract.
5. Put them in the secret store (`SERPRO_CONSUMER_KEY` / `SERPRO_CONSUMER_SECRET`) — never the repo.
   Mint the Bearer at `POST /token` and call the trial host first.

> **e-CNPJ for contracting:** recommended **e-CNPJ A1 (arquivo `.pfx`)** — no hardware, exportable,
> works on a headless server/CI, ~1-year validity. A3 (token/cartão) only if you need 2–3-year
> validity with manual-only, non-exportable use. The certificate ties the contract to the **company
> CNPJ**, not a personal CPF.

**Reference docs:**
- Como contratar: https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/como_contratar/
- Quick start (token + trial curl): https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/quick_start/
- Demonstração v2 (Swagger mock): https://apicenter.estaleiro.serpro.gov.br/documentacao/consulta-cnpj/pt/demonstracao-v2/
- Datavalid degustação (form): https://www.loja.serpro.gov.br/datavalid/form-degustacao.html

---

## Error table

| Status | Cause | Action |
|--------|-------|--------|
| `400` | malformed CNPJ/CPF or params | fix the request |
| `401` | no minted token / expired-revoked token / raw key-secret instead of Bearer | refresh token, retry once |
| `403` | credential lacks access to that product/tier | check the contracted product/scope |
| `404` | CNPJ/PF not found in base | check the identifier source |
| `422` | validation | inspect the message |
| `429` | gateway rate limit | jittered backoff |
| `5xx` | RFB/Senatran or gateway unavailable | backoff; **fail closed** (never approve) |

Always branch with a `default` that **fails closed** — a non-`200` is never an approval. Log the
status + your internal reference id; **never** the cadastral or biometric payload (LGPD).
