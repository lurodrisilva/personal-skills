---
name: external-secrets-operator
description: >-
  MUST USE when delivering application secrets from **AWS Secrets Manager** to
  Kubernetes pods with the **External Secrets Operator (ESO)** — creating or
  reviewing a `ClusterSecretStore` / `SecretStore`, writing an `ExternalSecret`
  (`external-secrets.io/v1`), adding a key to an existing secret, rotating a
  value, forcing a re-sync, or debugging `SecretSyncedError`, `AccessDenied`,
  or a pod that still sees the old value. Covers the secret path (Secrets
  Manager JSON payload → store → ExternalSecret → Kubernetes Secret → pod env /
  volume), controller authentication with EKS Pod Identity or IRSA, the IAM
  prefix allowlist, `refreshInterval` / `refreshPolicy`, the `force-sync`
  annotation, `creationPolicy` vs `deletionPolicy`, rollout after rotation
  (manual restart or Reloader), KMS customer-managed keys, and the recovery
  window that blocks recreating a deleted secret name. Triggers on — "external
  secrets", "ExternalSecret", "ClusterSecretStore", "SecretStore", "ESO",
  "secrets manager to kubernetes", "rotate secret", "force-sync",
  "SecretSyncedError", "secret not updating in pod", "add key to secret".
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: security
  platform: kubernetes
  provider: aws-secrets-manager
  tool: external-secrets-operator
  pattern: secret-delivery
---

# External Secrets Operator with AWS Secrets Manager

Secrets live in **AWS Secrets Manager**; the **External Secrets Operator (ESO)**
copies them into Kubernetes `Secret` objects; pods read the `Secret`. Workloads
never call Secrets Manager themselves and need no Secrets Manager permission.

## The path

```
AWS Secrets Manager                 one JSON payload per secret, e.g. <owner>/<env>/<name>
        │  (read by the ESO controller's IAM role)
        ▼
ClusterSecretStore / SecretStore    provider: aws, service: SecretsManager, region
        │
        ▼
ExternalSecret                      maps remoteRef.key + remoteRef.property → secretKey
        │  (refreshInterval, default 1h with refreshPolicy: Periodic)
        ▼
Kubernetes Secret                   owned by the ExternalSecret (creationPolicy: Owner)
        │
        ▼
Pod                                 env.valueFrom.secretKeyRef or a mounted volume
```

### Store

With **EKS Pod Identity** the ESO controller's service account carries the IAM
role; the store has **no `auth` block**:

```yaml
apiVersion: external-secrets.io/v1
kind: ClusterSecretStore
metadata:
  name: aws-secrets-manager
spec:
  provider:
    aws:
      service: SecretsManager
      region: us-east-1
```

`auth.jwt.serviceAccountRef` **cannot** be used with Pod Identity — ESO cannot
impersonate a service account whose role is bound by Pod Identity, and the
store fails with `unable to create session: an IAM role must be associated with
service account ...`. With IRSA, `serviceAccountRef` is valid.

### ExternalSecret

```yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: app-config
  namespace: app
spec:
  refreshInterval: 1h
  secretStoreRef:
    kind: ClusterSecretStore
    name: aws-secrets-manager
  target:
    name: app-config            # Secret name; defaults to metadata.name
    creationPolicy: Owner       # default
  data:
    - secretKey: DATABASE_PASSWORD
      remoteRef:
        key: myteam/staging/app        # Secrets Manager secret name
        property: database_password    # key inside the JSON payload
```

Use `dataFrom: [{extract: {key: ...}}]` to copy every key of the JSON payload
instead of listing them.

## Procedures

### Add a new secret

1. Create the **container** in IaC (name, description, KMS key, tags). Keep the
   **value** out of IaC state — write it out of band (console, CLI from a
   secure shell, a secrets tool).
2. Write the value as a complete JSON object.
3. Confirm the ESO controller's IAM policy covers the secret's ARN. Policies
   usually allow a **name prefix** (`arn:...:secret:myteam/*`); a secret under a
   new prefix gets `AccessDenied`, visible **only** in the ExternalSecret status.
4. Apply the `ExternalSecret`.
5. Check `kubectl get externalsecret <name> -n <ns>` shows `SecretSynced` /
   `Ready=True` **before** referencing the Secret from a workload.

### Add a key to an existing secret

1. Write the **full** JSON with the new key — `put-secret-value` replaces the
   whole payload; sending only the new key erases the others.
2. Only then add the `remoteRef.property` to the ExternalSecret. Referencing a
   property that does not exist yet fails the **whole** ExternalSecret.

### Rotate a value

1. Write the new value (full JSON) to Secrets Manager.
2. Force a sync instead of waiting for `refreshInterval`:
   ```bash
   kubectl annotate externalsecret <name> -n <ns> force-sync=$(date +%s) --overwrite
   ```
3. Confirm the ExternalSecret status shows a fresh sync time.
4. **Restart the consumers.** Env vars never change in a running pod:
   ```bash
   kubectl rollout restart deployment/<name> -n <ns>
   ```
   Mounted volumes update eventually, but only if the app re-reads the file.
   An automatic restarter such as Stakater Reloader is **opt-in** per workload
   (an annotation on the Deployment's own `metadata`, not on the pod template) —
   check that the workload carries it before assuming a rollout will happen.
5. For a credential with two sides (e.g. a database password), change the
   server side and the client secret together, or support both values during
   the switch.

## refreshPolicy

| Policy | Behaviour |
|---|---|
| `Periodic` (default) | Polls the provider every `refreshInterval`. |
| `OnChange` | Re-syncs only when the ExternalSecret spec/metadata changes or `force-sync` is set. |
| `CreatedOnce` | Creates the Secret once and never updates it. |

ESO is pull-based; it does not watch the provider.

## Ownership and deletion

Two different fields, often confused:

- **`target.creationPolicy`** decides what happens to the Kubernetes Secret
  when the **ExternalSecret is deleted**. `Owner` (default) sets an
  `ownerReference`, so the Secret is **garbage-collected with the
  ExternalSecret**. `Orphan` and `CreateOrMerge` leave the Secret behind;
  `Merge` only merges keys into a Secret someone else created.
- **`target.deletionPolicy`** decides what happens when the **provider secret
  disappears**. `Retain` (default) keeps the Secret and the ExternalSecret goes
  to `SecretSyncedError`; `Delete` removes the Secret; `Merge` removes the keys
  but keeps the Secret.

Deleting an ExternalSecret to "reset" it therefore deletes the Secret under the
default policy — pods that restart in that window fail to start.

## Traps

- **Editing the Kubernetes Secret does nothing lasting.** `kubectl edit` /
  `patch` on an ESO-owned Secret is overwritten at the next sync. Change the
  value in Secrets Manager.
- **One missing property breaks every key.** A `remoteRef.property` absent from
  the payload puts the whole ExternalSecret in `SecretSyncedError`; no key is
  updated, including ones you just rotated. Read the status after every change.
- **Partial JSON erases keys.** Writing only the new key replaces the payload.
- **`SecretSynced=True` does not mean the pod has the value.** It proves the
  Kubernetes Secret changed, nothing more. Verify in the pod (or by behaviour)
  after the restart.
- **Shared secrets have several consumers.** When two ExternalSecrets read the
  same Secrets Manager entry, a rotation needs both force-synced and every
  consuming workload restarted.
- **`AccessDenied` hides in the status.** IAM failures do not crash pods; the
  old Secret keeps serving. `kubectl describe externalsecret` shows the error.
- **Deleted names are reserved.** Secrets Manager keeps a deleted secret in a
  recovery window (default 30 days, configurable 7–30); a secret with the same
  name cannot be created until it ends. Restore it, or use
  `--force-delete-without-recovery` only when you are sure.
- **Encryption key drift.** Secrets created outside IaC default to the
  AWS-managed `aws/secretsmanager` key, not your customer-managed KMS key; the
  ESO role then also needs `kms:Decrypt` on whichever key was used.
- **Not everything belongs in this path.** TLS certificates issued in-cluster
  (cert-manager) and CI-only secrets follow their own flow.

## Debugging checklist

```bash
kubectl get clustersecretstore                        # Ready / Valid?
kubectl get externalsecret -A                         # STATUS column, READY
kubectl describe externalsecret <name> -n <ns>        # events: AccessDenied, property not found
kubectl get secret <target> -n <ns> -o jsonpath='{.data}' | jq 'keys'   # keys only, never values
kubectl logs -n external-secrets deploy/external-secrets --since=15m
```

Never print secret values into a terminal transcript, a ticket, or an agent
conversation; compare keys, lengths, or hashes instead.

## References

- ESO API spec: https://external-secrets.io/latest/api/spec/
- ExternalSecret: https://external-secrets.io/latest/api/externalsecret/
- AWS access / Pod Identity: https://external-secrets.io/latest/provider/aws-access/
- Ownership and deletion policy: https://external-secrets.io/latest/guides/ownership-deletion-policy/
- Related skills: `security/kubernetes-security` (secrets at rest, RBAC), `security/1password` (local developer secrets).
