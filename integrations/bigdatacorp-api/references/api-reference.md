# BigDataCorp API — Reference (Plataforma)

Companion to `SKILL.md`. Host/auth, the datasets-on-demand request model, the dataset catalog, and
the pricing table. Fields/paths/slugs marked *(confirm)* should be verified against the live docs
(https://docs.bigdatacorp.com.br/plataforma) before pinning an integration — the API evolves and
some pages were not directly captured.

## Host and auth

| | Value |
|--|--|
| Base | `https://plataforma.bigdatacorp.com.br` *(confirm exact base/version)* |
| Docs | https://docs.bigdatacorp.com.br/plataforma |
| Auth header #1 | **`AccessToken: <token>`** — NOT `Authorization: Bearer` |
| Auth header #2 | **`TokenId: <id>`** — both required (BigDataCorp standard) |
| Content type | `application/json` (writes) |
| Cost model | **`nº de chamadas × nº de datasets por chamada`** |
| Free tier | **500 consultas grátis/mês** em datasets internos; daí pay-as-you-use |
| Coverage | ~100% das empresas BR; CNPJ fora da base interna → fonte pública em tempo real, sem custo extra |

Both tokens come from the secret store (`BIGDATACORP_ACCESS_TOKEN`, `BIGDATACORP_TOKEN_ID`) — never
the repo. Lookups are read-only → retries are safe.

## The datasets-on-demand request model

You POST a **document** (CNPJ/CPF) plus the **set of datasets** you want. One call can request
multiple datasets; **you are billed for every dataset in the call**.

```jsonc
// POST /empresas  (shape is illustrative — confirm against the docs)
{
  "Datasets": "basic_data, qsa_data",        // comma-separated dataset slugs (confirm exact slugs)
  "q": "doc{<cnpj>}"                          // the queried CNPJ (confirm query syntax)
}
```

```jsonc
// 200 — one block per requested dataset (shape illustrative — confirm)
{
  "Result": [
    {
      "MatchKeys": "doc{<cnpj>}",
      "BasicData": { /* razão social, situação RFB, CNAE, endereço … (confirm field names) */ },
      "QSA":       { /* sócios + administradores … (confirm field names) */ }
    }
  ],
  "Status": { "basic_data": [ { "Code": 0, "Message": "OK" } ] }   // per-dataset status (confirm)
}
```

> **Cost note:** the example above requests **two** datasets → it is billed as **two** dataset
> consultations on **one** call. Request only what the step needs.

## Datasets for company onboarding

### Empresas / Dados Básicos — CNPJ cadastral (the cheap gate)

Razão social, nome fantasia, **situação cadastral RFB**, natureza jurídica, **CNAE** principal e
secundários, endereço, data de abertura. The low-cost cadastral check for onboarding.
*(exact field names: confirm.)*

### QSA dinâmico / QSA de Recência Configurável

Quadro de **sócios e administradores**, pulled from the **Receita Federal in real time**; "recência
configurável" tunes how fresh the RFB pull must be.
Endpoint: `empresas_dynamic_qsa_data`
(https://docs.bigdatacorp.com.br/plataforma/reference/empresas_dynamic_qsa_data).
The QSA is **named-individual PII** — never log it. *(field names: confirm.)*

### Relacionamentos — rede societária / UBO

Sócios de sócios; the basis for **UBO / beneficiário final** resolution beyond the first-level QSA.

### Compliance / risco

Sanctions / PEP / risk datasets. *(slugs + fields: confirm.)*

### Marketplace de scores de crédito (terceiros)

3rd-party scores billed per dataset (e.g. SCR Score Positivo, Credit Bureau Data). Use only when the
flow calls for a score; the *credit policy* is a business decision.

## Pricing (PUBLIC, pay-as-you-use) — *(confirm; varies by login/região)*

> Values below are the published reference prices. **500 consultas grátis/mês** em datasets internos.
> Prices may vary by login / região — **confirm** against
> https://docs.bigdatacorp.com.br/plataforma/docs/tabela-de-precos.

| Dataset | Preço / consulta | Notes |
|---------|------------------|-------|
| Dados Básicos | **R$ 0,02** | teto ~R$ 14.000/mês |
| Histórico de Dados Básicos | **R$ 0,05** | |
| Relacionamentos | **R$ 0,03** | rede societária / UBO |
| **QSA de Recência Configurável** | **R$ 0,09** | **sem teto** — QSA dinâmico (RFB real time) |
| Compliance / risco | **R$ 0,05 – 0,41** | range por dataset |
| Marketplace — SCR Score Positivo | **R$ 7,00** | score de terceiro |
| Marketplace — Credit Bureau Data | **R$ 13,01** | score de terceiro |

**Total cost = nº de chamadas × nº de datasets por chamada.** A call requesting Dados Básicos + QSA
de Recência Configurável bills R$ 0,02 + R$ 0,09 = R$ 0,11.

## Errors and status

| Symptom | Cause | Action |
|--------|-------|--------|
| Auth failure | wrong/missing `AccessToken` or `TokenId`, or `Bearer` used | fix both headers |
| Empty / partial dataset | CNPJ outside internal base, or dataset has no data | map "no data" explicitly |
| Unexpected cost | too many datasets per call | request only needed datasets |
| 4xx validation | malformed document / dataset slug | read error body (no PII in logs) |
| 429 / throttling | rate limit | jittered backoff; safe to retry (read-only) |

Per-dataset status typically rides in a `Status` block keyed by dataset *(confirm)*. Log status
*codes* and *dataset names* — never the queried document or the QSA.
