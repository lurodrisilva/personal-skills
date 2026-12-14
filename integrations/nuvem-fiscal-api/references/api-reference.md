# Nuvem Fiscal API — Consultation Reference (NF-e modelo 55)

Companion to `SKILL.md`. Endpoint catalog, schemas, and SEFAZ codes for **consulting/validating**
NF-e. Field names marked *(confirm)* should be verified against the live OpenAPI
(https://dev.nuvemfiscal.com.br/docs/api) before pinning an integration to them — the API evolves.

---

## Hosts & auth

| | Value |
|--|--|
| API base | `https://api.nuvemfiscal.com.br` |
| Auth server | `https://auth.nuvemfiscal.com.br/oauth/token` |
| Auth flow | OAuth2 `client_credentials`, credentials in the **form-urlencoded body** |
| API auth header | `Authorization: Bearer <access_token>` |
| Token lifetime | `expires_in` up to **2 592 000 s (30 days)** — cache & reuse |

### Token request

```http
POST /oauth/token HTTP/1.1
Host: auth.nuvemfiscal.com.br
Content-Type: application/x-www-form-urlencoded

grant_type=client_credentials&client_id=<id>&client_secret=<secret>&scope=nfe%20distribuicao-nfe%20empresa
```

```jsonc
// 200
{
  "access_token": "eyJ...",
  "token_type": "Bearer",
  "expires_in": 2592000,
  "scope": "nfe distribuicao-nfe empresa"
}
```

**Scopes** (space-separated): `empresa`, `cep`, `cnpj`, `nfe`, `nfce`, `nfse`, `cte`, `mdfe`, and
**`distribuicao-nfe`** for the distribuição surface *(confirm the exact distribuição scope string)*.
Request only what you use.

---

## Pré-requisitos — empresa + certificado A1

Distribuição and authorized consultation require the company registered in Nuvem Fiscal **with its A1
certificate uploaded** (scope `empresa`). One-time provisioning:

1. `POST /empresas` — register the empresa (CNPJ, razão social, endereço, …). *(confirm body)*
2. Upload the **A1 certificate** for that empresa (PFX + password) via the empresa certificate
   endpoint. *(confirm path — e.g. `PUT /empresas/{cpf_cnpj}/certificado`)*
3. Configure the NF-e settings for the empresa (ambiente, série) if required.

For receivables the registered CNPJ is the **assignor/seller** (note emitter / party you act for). Distribuição
returns documents **only** for a CNPJ whose certificate Nuvem Fiscal holds and which is authorized to
consume that distribuição (own notes as emitter, or notes where it is destinatário).

> Certificate custody and the legal authorization to consult a third party's notes (procuração /
> mandato) are **business/legal** questions, not API ones. The API simply requires the cert present.

---

## Consultation surface — `/nfe`

`{id}` = Nuvem Fiscal's internal NF-e id (returned at emission/registration). Use these when the
platform **owns** the note via Nuvem Fiscal; for third-party notes use Distribuição.

| Method | Path | Returns |
|--------|------|---------|
| `GET` | `/nfe` | List NF-e — paged `$top` (1–100), `$skip`, `$inlinecount`; filterable by `cpf_cnpj`, `ambiente`, `referencia`, date range *(confirm filters)* |
| `GET` | `/nfe/{id}` | NF-e detail incl. SEFAZ situação (`status`/`cStat`, protocolo, chave) |
| `GET` | `/nfe/{id}/xml` | Authorized NF-e XML (procNFe) |
| `GET` | `/nfe/{id}/xml/protocolo` | Protocol XML |
| `GET` | `/nfe/{id}/pdf` | DANFE PDF |
| `GET` | `/nfe/{id}/cancelamento` | Cancellation event (if any) |
| `GET` | `/nfe/{id}/cancelamento/xml` · `/pdf` | Cancellation XML / PDF |
| `GET` | `/nfe/{id}/carta-correcao` | Carta de correção (if any) |
| `GET` | `/nfe/{id}/carta-correcao/xml` · `/pdf` | CC-e XML / PDF |
| `GET` | `/nfe/sefaz/status` | **Status do serviço na SEFAZ Autorizadora** — pre-flight health gate |

### `GET /nfe/{id}` — shape (essentials, *confirm*)

```jsonc
{
  "id": "...",
  "ambiente": "producao",
  "status": "autorizado",         // mapped from cStat
  "chave": "3525...<44>",
  "autorizacao": {
    "cStat": 100,                 // 100 = Autorizada
    "xMotivo": "Autorizado o uso da NF-e",
    "nProt": "135...",
    "dhRecbto": "2026-06-18T10:00:00-03:00"
  }
  // ... emitente, destinatário, valores, itens
}
```

---

## Distribuição DF-e surface — `/distnfe`

API equivalent of SEFAZ `NFeDistribuicaoDFe`. **The only way to validate notes you are not the emitter
of.** Requires scope `distribuicao-nfe` and the CNPJ's certificate registered.

### `POST /distnfe/distribuicoes` — request a distribution

```jsonc
// Pick exactly ONE distribution mode.
{
  "cpf_cnpj": "<cnpj>",     // CNPJ to pull for (cert registered)
  "ambiente": "producao",            // "producao" | "homologacao"

  "ult_nsu": "<nsu>"       // MODE A: incremental sweep from last consumed NSU
  // "nsu":   "<nsu>"      // MODE B: one specific NSU
  // "chave": "3525...<44>"          // MODE C: one note by 44-digit access key
}
```

Response (essentials, *confirm*):

```jsonc
{
  "id": "<distribuicao_id>",
  "cpf_cnpj": "<cnpj>",
  "ambiente": "producao",
  "ult_nsu": "<nsu>",
  "max_nsu": "<nsu>",      // advance your cursor to this
  "documentos": [ /* see below */ ]
}
```

> **NSU discipline:** store `max_nsu` per `(cpf_cnpj, ambiente)`; next sweep passes it as `ult_nsu`.
> Never replay from `0`. Pulling too aggressively → SEFAZ `cStat 656` (Consumo Indevido) and the CNPJ
> is throttled. Target ~1 sweep/hour per CNPJ unless signalled otherwise.

### List endpoints

| Method | Path | Query | Returns |
|--------|------|-------|---------|
| `GET` | `/distnfe/distribuicoes` | `cpf_cnpj`, `ambiente`, paging | distribution requests made |
| `GET` | `/distnfe/documentos` | `cpf_cnpj`, `ambiente`, `$top` (1–100), `$skip`, `$inlinecount` | distributed documents (resumos, NF-e, eventos) |

### Document shapes returned by distribuição

| Schema | What it is | Notes for the receivable backing |
|--------|-----------|------------------|
| `resNFe` | **Resumo** da NF-e: chave, CNPJ emitente, valor (`vNF`), `cSitNFe` (situação) | Signal only — **never anticipate on resumo alone** |
| `procNFe` | **NF-e completa** (authorized XML) | Available after destinatário gives Ciência/Confirmação (or you're the emitter) |
| `resEvento` / `procEvento` | **Eventos** vinculados à chave | Cancelamento, carta de correção, manifestação (see below) |

`cSitNFe` (situação no resumo): `1` Autorizada · `2`/`3` Denegada · `4`/`5`... cancelada/others
*(confirm enumeration)*. Prefer the authoritative `cStat` from the full note over the resumo's
situação when both are available.

---

## Manifestação do destinatário (eventos)

Registered as events against a chave. For receivables these are the credit-safety levers.

| Evento | tpEvento | Effect |
|--------|----------|--------|
| Ciência da Operação | `210210` | Unlocks full XML; weak signal |
| **Confirmação da Operação** | **`210200`** | Debt acknowledged **and issuer can no longer cancel** the NF-e |
| Desconhecimento da Operação | `210220` | Kill switch — possible nota fria |
| Operação não Realizada | `210240` | Kill switch — refuse |

**Registering a manifestação** *(confirm exact path/body against the reference)* — typically a POST
under the distribuição/eventos surface, e.g.:

```jsonc
// POST /distnfe/manifestacoes   (confirm)
{
  "cpf_cnpj": "<cnpj>",
  "ambiente": "producao",
  "chave": "3525...<44>",
  "tipo_evento": "210200",          // Confirmação da Operação
  "justificativa": ""                // required only for 210220 / 210240
}
```

Cancelamento event to watch on the monitor: **`110111`** (cancelamento de NF-e); carta de correção:
**`110110`**.

---

## SEFAZ `cStat` table (consultation-relevant subset)

| cStat | Meaning | Receivable verdict |
|-------|---------|--------------------|
| `100` | Autorizado o uso da NF-e | **OK** (necessary, not sufficient) |
| `101` | Cancelamento homologado | **Reject** |
| `110` | Uso Denegado | **Reject** |
| `135` | Evento registrado e vinculado | event OK |
| `155` | Cancelamento fora de prazo homologado | **Reject** |
| `301` / `302` | Uso denegado (irreg. emitente/destinatário) | **Reject** |
| `656` | **Consumo Indevido** (distribuição) | **Back off hard**, lengthen interval |
| other | rejection/processing codes | **Fail closed** (do not anticipate) |

Always branch with a `default` that fails closed. The full national `cStat` list is in the SEFAZ technical manuals (Manual de Orientação do Contribuinte).

---

## HTTP errors (Nuvem Fiscal layer)

| Status | Cause | Action |
|--------|-------|--------|
| `400` | malformed request | fix body/params |
| `401` | invalid/expired token | refresh token, retry once |
| `403` | scope/permission (e.g. missing `distribuicao-nfe`, cert not registered) | fix scopes/provisioning |
| `404` | unknown id | check id source |
| `422` | validation | inspect message |
| `429` | rate limit | jittered backoff |
| `5xx` | provider/SEFAZ unavailable | backoff; verdict `pending`, never `approved` |

---

## Pagination

OData-style: `$top` (page size, 1–100), `$skip` (offset), `$inlinecount` (request total count).
Sweep with `$top=100` and advance `$skip` until exhausted; for distribuição, the **NSU cursor** is the
real "have I seen everything" mechanism — pagination is within a single distribution response.
