# CenProt / IEPTB (via Direct Data) — Reference

Companion to `SKILL.md`. The data source vs the access path, the `GET /api/ProtestosOnline` endpoint,
request params, sync vs async, the protest response shape, pricing, and the portal/reseller map.
Fields/paths marked *(confirm)* should be verified against the live docs
(https://www.directd.com.br/protestos-ieptb) before pinning an integration — the API evolves and some
pages were not directly captured.

---

## Data source vs access path

| | Value |
|--|--|
| **Data source** | CenProt / **Central Nacional de Protesto (IEPTB)** — base of **+3.760 cartórios de protesto** do Brasil |
| **Lookup key** | **CPF/CNPJ** |
| **Returns** | protest **flag**, **count**, total **values**, per-**estado**/per-**cartório** breakdown — a strong credit-risk signal |
| **Access path (B2B/API)** | **Direct Data** — the **only platform homologated by CENPROT/IEPTB** |
| **Citizen path (free)** | self-query of **own** document on the public portals (not B2B) |

---

## Host, auth, endpoint

| | Value |
|--|--|
| Base | `https://apiv3.directd.com.br` |
| Endpoint | **`GET /api/ProtestosOnline`** — consulta de protestos |
| Auth | **Token** (credential) + **CPF/CNPJ** on the REST request |
| Modes | **síncrono** (result inline) \| **assíncrono** (submit, then collect) |
| Token env | `DIRECTD_TOKEN` (secret store — never the repo/log) |
| Base env | `DIRECTD_BASE_URL` |

```bash
# Shape only — confirm exact param names (CPFCNPJ / TOKEN / sync toggle) against the live docs.
curl "https://apiv3.directd.com.br/api/ProtestosOnline?CPFCNPJ=<cnpj-digits-only>&TOKEN=$DIRECTD_TOKEN"
```

---

## `GET /api/ProtestosOnline` — consulta de protestos

### Request params *(confirm exact names)*

| Param | Req | Notes |
|-------|-----|-------|
| CPF/CNPJ | yes | the document being consulted (PII — never log) |
| Token | yes | the Direct Data credential (from `DIRECTD_TOKEN`) |
| mode (sync/async) | no | sync returns the result inline; async submits then collects *(confirm)* |

### Response shape *(confirm field names)*

```jsonc
// Conceptual shape — verify the real field names against the Direct Data docs.
{
  "temProtesto": true,            // protest flag
  "quantidade": 3,                // count of protests
  "valorTotal": 12500.00,         // total protested value (reais decimal)
  "detalhamento": [               // per-estado / per-cartório breakdown
    {
      "uf": "SP",
      "cartorio": "1º Tabelião de Protesto de São Paulo",
      "quantidade": 2,
      "valor": 9000.00
      // dates, título refs, etc. — confirm
    }
  ]
}
```

- A **clean** result (no protests) is a **valid** result — map it explicitly (`temProtesto: false`),
  not an error.
- An **empty/partial** payload is **"unknown"**, not "clean" — surface it to the use case.
- The breakdown carries debtor/título detail — **PII**; never log it.

### Sync vs async

- **Síncrono** — the `GET` response carries the protest result. Use when the use case needs an answer
  inline (e.g. an onboarding analysis step). Bound the timeout.
- **Assíncrono** — submit the consulta, then collect the result via the async contract. Use for batch /
  non-blocking flows. Never block forever waiting on an async result; bound the wait. *(confirm the
  exact submit/collect endpoints.)*

---

## Pricing

| Path | Price |
|------|-------|
| **Citizen self-query** (own CPF/CNPJ, public portals) | **free** |
| **API / B2B** (Direct Data) | **pay-per-use, value NOT published** — cadastro/contrato with Direct Data; every call is billable |

Do not assume a free quota for B2B. Cache per your policy; never poll blindly.

---

## Portals & resellers

| Kind | Where | Use |
|------|-------|-----|
| Homologated B2B/API | **Direct Data** — https://www.directd.com.br/protestos-ieptb | **the path this skill uses** |
| Citizen portal (free, self-query) | https://www.pesquisaprotesto.com.br/ | person/company querying own document |
| Citizen portal (free, self-query) | https://protestosp.com.br/ | idem (SP) |
| Non-homologated reseller | Infosimples, Netrin, others | exist, but **not homologated** — prefer Direct Data for auditability/legitimacy |

---

## Error handling

| Situation | Action |
|-----------|--------|
| Wrong/missing Token | auth failure — fix the credential; do not retry-loop (billable) |
| No protests found | valid **clean** result — map `temProtesto: false`, not an error |
| Async result not ready | poll/collect per the async contract; bound the wait |
| Empty/partial payload | treat as "unknown"; do not assume "clean" |
| Rate / quota | back off; respect cache policy; never blind-retry |

> Direct Data's exact error envelope and status codes are provider-defined — **confirm** against the
> live docs and keep a `default` branch. Never log the CPF/CNPJ or the protest details on error.
