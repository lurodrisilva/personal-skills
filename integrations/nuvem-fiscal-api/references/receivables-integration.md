# Antecipação de Recebíveis — Validation Pipeline + Go Adapter Blueprint

Companion to `SKILL.md`. How NF-e consultation via Nuvem Fiscal turns into a **go / no-go** verdict for
anticipating a receivable, and how to wire it into the Go Hexagonal/Clean integration service.

> Credit policy (haircut, concentration, eligible debtors, whether Confirmação is mandatory) is a
> business decision outside this skill. This file is the *technical* mechanism, not the policy.

---

## 1. The validation pipeline (fail closed)

```
chave de acesso (44)
   │  ① local validation (mod-11, structure)            ─ reject junk, no API call
   ▼
② GET /nfe/sefaz/status                                  ─ SEFAZ down? → PENDING (retry), never APPROVED
   ▼
③ fetch the note
     • third party  → POST /distnfe/distribuicoes {chave}   (assignor CNPJ, cert registered)
     • own note     → GET /nfe/{id}
   ▼
④ require cStat 100 (Autorizada)                         ─ 101/110/301/302 → REJECT
   ▼
⑤ events: no cancelamento 110111                         ─ cancelled → REJECT
   ▼
⑥ manifestação per policy                                ─ 210200 Confirmação ideal;
                                                            210220/210240 → REJECT (kill)
   ▼
⑦ persist verdict (idempotent, keyed by chave+ambiente, with NSU/timestamp)
   ▼
⑧ schedule monitor (sweep distribuição during risk window for late cancel/manifestação)
```

**Verdict states:** `APPROVED` · `REJECTED` · `PENDING` (transient — SEFAZ down, awaiting
manifestação, awaiting full XML). Only `APPROVED` releases funds. `PENDING` re-runs later. A monitor
hit (late cancelamento/desconhecimento) flips an already-approved receivable to a flagged/reversal
state per the credit policy.

### ① Chave de acesso — local validation (no API call)

44 digits, numeric. Layout: `cUF(2) AAMM(4) CNPJ(14) mod(2) série(3) nNF(9) tpEmis(1) cNF(8) cDV(1)`.
The last digit `cDV` is a **mod-11** check over the first 43:

```
weights cycle 2,3,4,5,6,7,8,9 from right to left over the 43 digits
sum = Σ(digit_i × weight_i); r = sum % 11
cDV = (r == 0 || r == 1) ? 0 : 11 - r
```

Reject on length, non-numeric, or `cDV` mismatch **before** spending an API call.

### ⑥ Manifestação policy hook

The pipeline asks the credit policy: *for this product, is `Ciência (210210)` enough, or is `Confirmação
(210200)` required?* Default posture for credit safety: **require Confirmação** — it both proves the
debt and locks out issuer cancellation. Always hard-stop on `210220`/`210240`.

---

## 2. NSU cursor & the monitor

```
per (cnpj, ambiente):  ult_nsu  (durable)

initial backfill:  loop POST /distnfe/distribuicoes {ult_nsu} until max_nsu stops advancing
steady state:      one sweep per ~hour (or on signal); resume from stored ult_nsu; advance txn-ally
on cStat 656:      back off hard, lengthen interval (consumo indevido)
```

The monitor exists because **a note can be cancelled after anticipation**. For every chave the platform
is exposed to, the sweep watches for `110111` (cancelamento) and manifestação kill events and reports
them to the receivables domain. Advance `ult_nsu` **only after** the documents in the batch are
durably processed, so a crash never skips an NSU.

---

## 3. Go Hexagonal/Clean adapter blueprint

Aligned with Go Hexagonal/Clean conventions. Domain/application never import Nuvem Fiscal HTTP types.

### Port (owned by application / domain)

```go
// internal/application/port/fiscal_gateway.go
package port

type FiscalGateway interface {
    SefazStatus(ctx context.Context, amb domain.Ambiente) (domain.SefazStatus, error)
    ConsultByID(ctx context.Context, id string) (domain.NFeStatus, error)
    ConsultByChave(ctx context.Context, chave domain.Chave, amb domain.Ambiente) (domain.NFeStatus, error)
    Distribute(ctx context.Context, cnpj domain.CNPJ, amb domain.Ambiente, cursor domain.NSU) (domain.DistBatch, error)
    Manifestar(ctx context.Context, m domain.Manifestacao) error
}

// Compile-time conformance in the adapter package:
//   var _ port.FiscalGateway = (*Client)(nil)
```

`domain.NFeStatus` carries fiscal concepts only: `Chave`, `CStat int`, `Situacao` (autorizada/
cancelada/denegada), `Manifestacao`, `NSU`, `Ambiente`, `ConsultedAt`. No JSON tags, no provider types.

### Adapter (`internal/adapter/outbound/external/nuvemfiscal`)

```
nuvemfiscal/
  client.go          // *Client: base URL, http.Client w/ timeout, token cache, FiscalGateway impl
  token.go           // OAuth2 client_credentials, in-memory cache, proactive refresh, retry-on-401
  dto.go             // request/response DTOs (private) + mapping DTO ↔ domain
  distribuicao.go    // POST/GET /distnfe/*, document-shape decoding (resNFe/procNFe/resEvento)
  errors.go          // HTTP status + cStat → typed errors (e.g. ErrConsumoIndevido, ErrNotAutorizada)
  client_test.go     // httptest server: token, cStat 100/101/656, paged distribuição, 401-refresh
```

Token cache (sketch):

```go
func (t *tokenSource) get(ctx context.Context) (string, error) {
    t.mu.RLock()
    if t.tok != "" && time.Until(t.exp) > t.skew { defer t.mu.RUnlock(); return t.tok, nil }
    t.mu.RUnlock()
    t.mu.Lock(); defer t.mu.Unlock()
    // double-check, then POST client_credentials, store tok + exp (now + expires_in - skew)
}
```

- **Retry-once on 401:** clear the cached token, refetch, replay the request a single time.
- **Backoff:** jittered on `429`/`5xx`; **hard** (lengthen interval, surface `ErrConsumoIndevido`) on
  `cStat 656`. Never tight-loop distribuição.
- **Idempotency:** the *use case*, not the adapter, persists the verdict keyed by `(chave, ambiente)`
  and short-circuits a re-validation that already concluded.

### Use case (application)

```
ValidateNFeForAnticipation(intent{chave, cnpj, ambiente, productPolicy}) → Verdict
  1. chave mod-11           (pure, in domain)
  2. gw.SefazStatus        → PENDING if down
  3. gw.ConsultByChave/ID  → NFeStatus
  4. cStat==100 else REJECT
  5. no 110111 else REJECT
  6. manifestação vs policy (210200 ideal; 210220/210240 → REJECT)
  7. repo.SaveVerdict (idempotent)
  8. scheduler.WatchChave(cnpj, ambiente, chave, window)
```

### Config (env, Viper-bound)

```
NUVEM_FISCAL_BASE_URL      = https://api.nuvemfiscal.com.br
NUVEM_FISCAL_AUTH_URL      = https://auth.nuvemfiscal.com.br/oauth/token
NUVEM_FISCAL_CLIENT_ID     = <secret>
NUVEM_FISCAL_CLIENT_SECRET = <secret>          # from the secret store, never repo
NUVEM_FISCAL_SCOPES        = nfe distribuicao-nfe empresa
NUVEM_FISCAL_AMBIENTE      = producao           # producao | homologacao
```

---

## 4. Test matrix (minimum)

| Case | Expect |
|------|--------|
| chave with bad `cDV` | reject locally, **no** API call |
| `GET /nfe/sefaz/status` down | verdict `PENDING` |
| `cStat 100`, no events, Confirmação 210200 | `APPROVED` |
| `cStat 101` (cancelada) | `REJECTED` |
| event `110111` present | `REJECTED` |
| manifestação `210220` (desconhecimento) | `REJECTED` |
| policy requires Confirmação, only Ciência 210210 present | `PENDING` |
| `cStat 656` on distribuição | `ErrConsumoIndevido`, interval lengthened, NSU **not** advanced |
| `401` then valid token | refresh + retry once, success |
| same chave validated twice | second call short-circuits (idempotent) |
| homologação response | never marks a producao receivable approved |

---

## 5. Gotchas

- **`200 OK` ≠ note is good.** The verdict is `cStat` in the body. Fail closed on unknown codes.
- **Resumo ≠ proof.** `resNFe` lacks the full authorization; require the authoritative status.
- **Full XML needs Ciência/Confirmação** when you're the destinatário-side consumer — plan for a
  `PENDING` window before manifestação.
- **NSU is sacred.** Lose/replay the cursor → consumo indevido and a throttled CNPJ.
- **Late cancellation is the real credit risk** — the monitor, not the initial check, catches it.
- **Cert + authorization** to consult a third party's notes is a legal prerequisite (procuração /
  mandato) — a legal decision; the API just needs the cert registered.
