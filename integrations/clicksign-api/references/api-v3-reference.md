# ClickSign API v3.0 — Endpoint & Field Reference

> Companion to `SKILL.md`. Load when you need the full endpoint catalog, field/state tables, or the
> v1.9→v3.0 migration map. All paths are relative to the host + `/api/v3`
> (`https://app.clicksign.com/api/v3` in prod, `https://sandbox.clicksign.com/api/v3` in sandbox).
> Wire format is **JSON:API** (`application/vnd.api+json`). Auth: `Authorization: <access_token>`.
>
> Field names, enum values, and paths below were captured from developers.clicksign.com (v3.0).
> The API evolves — verify against the live reference linked in `SKILL.md` before pinning an
> integration to an exact string, and prefer tolerant decoding (ignore unknown fields, keep a
> `default` branch) over brittle exhaustiveness.

## Table of contents
1. Resource model
2. Envelopes
3. Documents
4. Signers
5. Requirements (qualification + authentication)
6. Notifications
7. Observers
8. Models (modelos) & Folders (pastas)
9. Members & Users
10. Bulk operations
11. Pagination, filtering, sorting
12. v1.9 → v3.0 migration map

---

## 1. Resource model

```
Envelope (the transaction; draft → running → closed | canceled)
 ├── Documents      (files to be signed; .pdf .docx .doc .txt .png .jpeg)
 ├── Signers        (people who sign; identified by email and/or phone)
 ├── Requirements   (bind a Signer to a Document)
 │     ├── qualification  action=agree         role=sign|party|contractor
 │     └── authentication action=provide_evidence  auth=email|sms|whatsapp|icp_brasil|…
 ├── Observers      (notified, do not sign)
 └── Events         (audit timeline; also delivered via webhooks)

Account-level:  Webhooks · Models (modelos) · Folders (pastas) · Members · Users
```

A signer **only** signs documents it has a requirement for — that is the core difference from the
legacy v1.9 "everyone signs everything" batch model.

---

## 2. Envelopes

| Operation | Method | Path |
|--|--|--|
| Create | `POST` | `/envelopes` |
| Details | `GET` | `/envelopes/{id}` |
| List | `GET` | `/envelopes` |
| Update / activate | `PATCH` | `/envelopes/{id}` |
| Delete (draft only) | `DELETE` | `/envelopes/{id}` |

**Attributes (create):**

| Field | Type | Notes |
|--|--|--|
| `name` | string | envelope label |
| `locale` | string | `pt-BR` |
| `auto_close` | bool | auto-finish (`closed`) when all signed |
| `remind_interval` | string/int | reminder cadence in days (`1`,`2`,`3`,`7`,`14`) |
| `block_after_refusal` | bool | a refusal stops the envelope |
| `deadline_at` | ISO-8601 | signing deadline |
| `default_subject` | string | default email subject |
| `default_message` | string | default email body |

`remind_interval` is days between reminders — confirm the exact accepted set against the live
reference rather than hard-coding one.

**Response adds:** `status` (`draft` on create), `rubric_enabled` (field name per live reference),
`created`, `modified`, and a `relationships` block with links to `documents`, `signers`,
`requirements`.

**State machine:** `draft` (editable) → `running` (live; activated via `PATCH status=running`) →
`closed` (finished) **or** `canceled`. No transition back to `draft`. Structure (documents/signers/
requirements) is only mutable in `draft`.

**Activation rule:** `PATCH status=running` fails unless **every signer has ≥1 authentication
requirement**.

---

## 3. Documents

| Operation | Method | Path |
|--|--|--|
| Upload (or create from model) | `POST` | `/envelopes/{envelope_id}/documents` — body carries `content_base64` **or** a model/template ref |
| Details | `GET` | `/envelopes/{envelope_id}/documents/{id}` |
| List | `GET` | `/envelopes/{envelope_id}/documents` |
| Edit | `PATCH` | `/envelopes/{envelope_id}/documents/{id}` |
| Duplicate | `POST` | `/envelopes/{envelope_id}/documents/{id}/duplicate` |
| Delete (draft only) | `DELETE` | `/envelopes/{envelope_id}/documents/{id}` |

**Attributes (upload):**

| Field | Type | Notes |
|--|--|--|
| `filename` | string | with extension; accepted: `.pdf .docx .doc .txt .png .jpeg` |
| `content_base64` | string | **data URI**: `data:application/pdf;base64,<...>` |
| `metadata` | object | optional correlation data you control |

**Errors:** `400` invalid filename, `404` envelope not found, `422` missing/invalid content,
`503` envelope not active (legacy account).

---

## 4. Signers

| Operation | Method | Path |
|--|--|--|
| Create | `POST` | `/envelopes/{envelope_id}/signers` |
| Details | `GET` | `/envelopes/{envelope_id}/signers/{id}` |
| List | `GET` | `/envelopes/{envelope_id}/signers` |
| Delete | `DELETE` | `/envelopes/{envelope_id}/signers/{id}` |

**Attributes:**

| Field | Type | Notes |
|--|--|--|
| `name` | string | **minimum two words** |
| `email` | string | identity / notification channel |
| `phone_number` | string | 10–11 digits; used for SMS/WhatsApp auth |
| `has_documentation` | bool | when true, `documentation` (CPF) required (default per live reference) |
| `documentation` | string | CPF, formatted `NNN.NNN.NNN-NN` |
| `birthday` | date | `YYYY-MM-DD` |
| `refusable` | bool | may the signer refuse (default per live reference) |
| `group` | int | signing-order group; default `1` (lower groups sign first) |
| `location_required_enabled` | bool | capture geolocation at signing (field name per live reference) |
| `communicate_events` | object | per-event channel (below) |

`communicate_events` (the channel set per event may vary — confirm against the live reference):
- `signature_request`: `email` \| `whatsapp` \| `sms` \| `none`
- `signature_reminder`: `email` \| `none`
- `document_signed`: `email` \| `whatsapp`

> **PII:** every field above except `group`/booleans is personal data. Keep out of logs (non-negotiable
> #2 in `SKILL.md`).

---

## 5. Requirements

| Operation | Method | Path |
|--|--|--|
| Create | `POST` | `/envelopes/{envelope_id}/requirements` |
| List | `GET` | `/envelopes/{envelope_id}/requirements` |
| Details | `GET` | `/envelopes/{envelope_id}/requirements/{id}` |
| Delete | `DELETE` | `/envelopes/{envelope_id}/requirements/{id}` |
| Bulk | `POST` | bulk endpoint — see §10 |

Every requirement carries a `relationships` block binding exactly one `document` and one `signer`:

```jsonc
"relationships": {
  "document": { "data": { "type": "documents", "id": "<document_id>" } },
  "signer":   { "data": { "type": "signers",   "id": "<signer_id>" } }
}
```

**Qualification** (`action: "agree"`): how the signer participates.
- `role`: `sign` (signatory) \| `party` (parte) \| `contractor` (contratante). Additional roles may
  exist — confirm against the live reference.

**Authentication** (`action: "provide_evidence"`): how identity is proven. `auth` includes
(non-exhaustive — confirm the set for your account against the live reference): `email`, `sms`,
`whatsapp`, `pix`, `icp_brasil`, `handwritten`, `selfie`, `official_document`, `address_proof`,
`liveness`, `facial_biometrics`, `documentscopy`, `biometric`, `presential`, `embedded_signature`,
`auto_signature`.

- Stack multiple authentication requirements on the same (document, signer) for multi-factor.
- **Choosing `auth` is a compliance decision**; the API merely accepts these values.
- Zero authentication requirements on a signer ⇒ activation (`PATCH status=running`) fails.

---

## 6. Notifications

| Operation | Method | Path |
|--|--|--|
| Notify envelope (all pending) | `POST` | `/envelopes/{envelope_id}/notifications` |
| Notify a single signer | `POST` | `/envelopes/{envelope_id}/signers/{signer_id}/notifications` |

If signers carry `communicate_events`, activation already triggers the configured channels — explicit
notifications are for re-sends / manual nudges. Email subject/body customization is available
(`customizar-notificacoes-por-email`).

---

## 7. Observers

| Operation | Method | Path |
|--|--|--|
| Create | `POST` | `/envelopes/{envelope_id}/observers` |
| List | `GET` | `/envelopes/{envelope_id}/observers` |
| Delete | `DELETE` | `/envelopes/{envelope_id}/observers/{id}` |

Observers receive notifications about the envelope but do not sign.

---

## 8. Models (modelos) & Folders (pastas)

**Models** — reusable document templates with fillable fields (account-level):
`POST /models`, `GET /models`, `GET /models/{id}`, `PATCH /models/{id}`, `DELETE /models/{id}`.
Create a document from a model by referencing the model id when adding the document to an envelope.

**Folders** — organize envelopes (account-level): `POST /folders`, `GET /folders`,
`GET /folders/{id}`.

---

## 9. Members & Users

Account membership/administration (not signing):
- Members: `POST/GET/PATCH/DELETE /members` (and `/members/{id}`).
- Users: `POST/GET /users`, `GET /users/{id}`.

Used for managing who administers the ClickSign account — rarely touched from an integration service.

---

## 10. Bulk operations

For high-volume envelopes, requirements (and some other resources) support **batch** creation/
deletion (`operações em massa` / `bulk-requirements`) to stay under the rate limit. Prefer bulk over
N single calls when wiring many (document, signer) pairs. Confirm the exact bulk envelope shape
against the live reference — it groups multiple `requirements` resources in one request.

---

## 11. Pagination, filtering, sorting

v3.0 is JSON:API, so list endpoints support the standard conventions:
- Filtering: `filter[<field>]=<value>` (e.g. by creation date, modification date, deadline).
- Sorting: `sort=<field>` (prefix `-` for descending).
- Pagination: JSON:API `page[...]` params; follow `links.next` in responses.

Use server-side filtering to avoid pulling (and rate-spending on) full lists.

---

## 12. v1.9 → v3.0 migration map

| Concern | v1.9 (legacy) | v3.0 (envelope) |
|--|--|--|
| Path | `/api/v1/...` | `/api/v3/...` |
| Container | **Lote** (batch) — all signers sign all documents | **Envelope** — selective per-signer assignment |
| Document | `documents` (list-scoped) | `documents` (envelope-scoped) |
| Signer | `signers` + `lists` (sign batches) | `signers` + `requirements` (per document) |
| "who signs what" | implicit (everyone) | explicit (`requirements`) |
| Wire format | bespoke JSON | JSON:API |
| Query | manual | `filter[]`, `sort=` |
| Errors | generic | `errors[]` with `code/status/title/detail/source.pointer` |
| Status | legacy, frozen | active |

**Account version:** read the URL path (`/v1` vs `/v3`). Envelope is default for accounts created
**from 2024-07-01**; older accounts may still be on legacy and need migration (a `503` "envelope
inactive" on a v3 call is the tell). Plan migration around the conceptual shift (batch → envelope +
requirements), not a field-by-field rename. Full guide:
https://developers.clicksign.com/docs/migracao-da-api-19-para-30
