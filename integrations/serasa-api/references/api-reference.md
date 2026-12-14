# Serasa Experian — Reference (products, protocols, auth)

Companion to `SKILL.md`. Product catalog, the two-generation REST-vs-SOAP map, protocol codes, the
auth/transport model, and the pricing posture.

> **Read this first.** The Serasa API is **contract / login-gated**: exact REST paths,
> request/response field schemas, OAuth/token shapes, and SOAP WSDLs are **not public**. Everything
> below that is a wire detail is marked **(confirm)** — verify against the developer portal
> (https://developer.serasaexperian.com.br/apis) and your commercial integration kit before pinning an
> integration. The **product names, score range, protocol family, auth model, and pricing posture**
> are stated as confirmed; the **endpoint/field tables are scaffolds, not contracts**.

---

## Hosts & auth

| | Value |
|--|--|
| Developer portal (REST/JSON, new work) | `https://developer.serasaexperian.com.br/apis` |
| Portal de integração (legacy/general) | `https://www.serasaexperian.com.br/portal-integracao/` |
| Base URL | `SERASA_BASE_URL` — env-specific; **homologação vs produção** driven from config |
| Auth | **usuário/senha over HTTPS POST** (NOT a public bearer token) |
| Transport security | **TLS 1.2+** required |
| Wire format | **REST/JSON** (dev portal) **or** **SOAP/XML** (legacy protocols) |
| Homologação | **mandatory** before production access to a product |
| Token/OAuth layer over usuário/senha | *(confirm — some dev-portal APIs may issue a token; not public)* |

```
# Shape only — paths/fields are (confirm). Prefer the REST dev-portal API for new work.
POST $SERASA_BASE_URL/<product-path>          # (confirm path)
  HTTPS, TLS 1.2+
  credentials: usuário/senha                  # (confirm exact auth mechanism: header? body? token exchange?)
  Content-Type: application/json              # REST  (legacy: text/xml; SOAPAction: ...)
  body: { ...product request... }            # (confirm schema)
```

---

## The two generations

```
LEGACY bureau line (mostly SOAP/XML)              NEW developer portal (REST/JSON)
  protocol codes: B49C, IP20, CB27/CB28,            prefer for new integrations
  PRP6, InfoMais                                     • Consulta CNPJ
  • Concentre                                        • Score e Atributos via API
  • Credit Bureau / Crednet                          • (modern productized endpoints)
  • Relatório Básico / Avançado PJ
  • Credit Rating · Combo Concessão
```

**Rule:** use the **REST dev-portal** API for new work. Only reach for a **SOAP** legacy product when a
required capability exists *only* there. The protocol codes (B49C, IP20, CB27/CB28, PRP6, InfoMais) are
Serasa's identifiers for legacy transaction types — map each to the product you actually need
**(confirm which code → which product against your integration kit)**.

---

## Products

### Consulta CNPJ (cadastral)

Cadastral data from the Receita Federal base + **QSA** (quadro de sócios e administradores). The
cadastral backbone of the company check.

| Field (illustrative — **(confirm)**) | Notes |
|--|--|
| `cnpj` | input |
| `razaoSocial` / `nomeFantasia` | cadastral identity |
| `situacaoCadastral` | RFB status (ativa/baixada/…) |
| `qsa[]` | sócios e administradores |
| `cnae` / `naturezaJuridica` / `porte` | classification |

- Product page: https://www.serasaexperian.com.br/solucoes/consulta-cnpj/
- Exact request/response schema and endpoint path: **(confirm)**.

### Serasa Score Positivo PJ

A **0–1000** score expressing default probability (higher = lower risk). Primary numeric signal.

| Field (illustrative — **(confirm)**) | Notes |
|--|--|
| `score` | integer **0–1000** |
| `faixa` / `classe` | risk band (mapping is product-defined — **(confirm)**) |
| `probabilidadeInadimplencia` | implied default probability *(confirm)* |

### Score e Atributos via API

Score in isolation **plus attributes**. Lets you consume only the signals you need.

| Attribute (per product) | Meaning |
|--|--|
| capacidade de pagamento | ability to pay |
| pontualidade | payment punctuality |
| comprometimento | income/revenue commitment |
| score | the 0–1000 score |

- Product page: https://www.serasaexperian.com.br/solucoes/score-e-atributos-api/
- Exact attribute list, codes, and response schema: **(confirm)**.

### Negativações (the "is it clean?" picture)

| Negativação type | Notes |
|--|--|
| Dívidas / pendências financeiras | Pefin (a vencer/empresas) / Refin (financeiras) |
| Cheques sem fundo | bounced cheques |
| Protestos | registry office (cartório) protests |
| Falências / recuperação judicial | insolvency |
| Ações judiciais | lawsuits |

Field names, how the categories are returned, and whether they come bundled in a report or per-product:
**(confirm)**.

### "Serasa Recomenda" (recommended limit)

A recommended credit limit derived by Serasa. Field/shape: **(confirm)**.

### Connect (antifraude)

Fraud-prevention layer. Scope, endpoints, and whether it belongs in a seller credit flow at all:
**(confirm)**.

### Legacy products (SOAP, use only if needed)

`Concentre`, `Credit Bureau`, `Crednet`, `Relatório Básico/Avançado PJ`, `Credit Rating`,
`Combo Concessão`. SOAP/XML over the protocol codes above. WSDLs and envelope shapes: **(confirm)** —
they ship with the legacy integration kit, not the public dev portal.

---

## Pricing posture (separate tiers — do not merge)

| Tier | What it is | Binding for the API? |
|--|--|--|
| **API** (this skill) | "Fale com o representante comercial" — **contract-only**, figures not public | **the only one that is** — under contract |
| Public **web storefront** (consulta CNPJ *web*, NOT API) | self-service web product with public prices | **No** — does not reflect API pricing |
| **Your running cost** | what your operation currently pays per query | **No** — operational context only |

When asked "what does the Serasa API cost?", the answer is **under contract**, not any public number.

---

## Errors

Exact HTTP statuses / SOAP fault codes / Serasa error codes are **(confirm)** against the live docs.
Whatever they are, map them in `errors.go` to typed domain errors and **fail closed**:

| Class | Domain mapping | Action |
|--|--|--|
| Auth / credential failure | `ErrUnauthorized` | never a "clean" verdict; surface error |
| TLS / transport failure | transport error | never downgrade; retry per policy |
| Timeout / 5xx | transient | jittered backoff; use case may fall back to a second bureau or mark `PENDING` |
| Validation / bad input | `ErrInvalidRequest` | map to field (no PII in logs) |
| Rate limit / consumo | back off | lengthen interval |
| Unparseable response | parse error (`ErrParse`) | fail closed; log correlation id, **not** the payload |

Never log a Serasa payload, CPF/CNPJ, or score — log a correlation id + the verdict band.
