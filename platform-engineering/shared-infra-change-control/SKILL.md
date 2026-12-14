---
name: shared-infra-change-control
description: >-
  MUST USE before changing any infrastructure that more than one environment
  depends on — a Kubernetes cluster shared by staging and production, its node
  pools, the API endpoint and its IP allowlist, the NAT gateway / egress IP and VPC,
  the GitOps controller (Argo CD / Flux), CI deploy runners, alert rules and
  Alertmanager routing, the identity tenant, or an application Helm chart that every
  service consumes. Owns the change-control loop for agent-driven or human-driven
  work on shared infra — a change table (id, description, risk, repo/file:lines,
  environment, order, proof, rollback) read from the main branch → the owner's ok per
  item (no hitchhiking) → an executor plus an independent reviewer working in its own
  worktree → merge only on the exact approved head
  (`gh pr merge --squash --match-head-commit <sha>`) → check the squash commit
  message → apply only in the agreed window, with a rollback per item and a recorded
  "applied at". Covers why a "staging" change on shared infra is a production change,
  why merge is not apply when CI only validates Terraform, why a GitOps merge IS a
  deploy, `terraform -target` dragging unapplied changes, and why production-only
  changes must not touch staging. Use for — "change the node pool", "shared
  cluster", "staging and production share", "change window", "who approves",
  "change table", "rollback plan", "apply after merge", "--match-head-commit",
  "reviewer worktree", "is this safe to merge".
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: platform-engineering
  platform: kubernetes, terraform, gitops
  pattern: change-management
---

# Shared infrastructure change control

When staging and production share a cluster, an egress IP, a GitOps controller or a
chart, the word "staging" stops being a safety boundary. This skill is the loop that
keeps changes to shared pieces explicit, approved item by item, merged on exactly the
reviewed code, and applied only inside a window with a way back.

---

## CORE PRINCIPLES

1. **Shared means production.** A change to a shared resource is a production change,
   whatever environment asked for it.
2. **A table before a PR.** Every change is a row with its risk stated as "what breaks
   for whom", read from the main branch, with file and line numbers.
3. **Ok per row.** The owner approves each row. Nothing rides along with an approved
   row; a new finding becomes a new row.
4. **Two people, two worktrees.** An executor writes the change; an independent
   reviewer reads it in its own worktree and answers `APPROVE` or `REQUEST_CHANGES`
   citing the commit SHA.
5. **Merge the reviewed bytes.** Merge only the exact head the reviewer approved. A new
   commit after approval means a new review.
6. **Merge is not apply, except when it is.** If CI only validates Terraform, merging
   changes nothing in the cloud until someone applies. If a GitOps controller syncs the
   branch, merging is deploying. Know which before you press merge.
7. **Window and rollback.** Apply only in the agreed window, with a rollback written per
   row, and record when it was applied and what proved it.
8. **Production-only changes stay production-only.** Do not "also fix staging" inside a
   production change; that is a separate row with its own ok.

---

## WHAT COUNTS AS SHARED

| Resource | Why it is shared | Typical risk |
|---|---|---|
| Cluster + add-ons | One control plane for both environments | Add-on upgrade restarts system pods everywhere |
| Node pools | Pod template hash covers every node | One field change drifts all nodes; rolling replacement |
| API endpoint allowlist | Every operator and controller connects through it | Removing a CIDR cuts out other people or the GitOps controller |
| NAT gateway / egress IP, VPC | All outbound traffic leaves through one IP | A rate limit or WAF rule triggered by one test hits everyone |
| GitOps controller | Syncs both environments | Bad controller config stops all deploys |
| CI deploy runners | Same runners deploy both | Runner change breaks production deploys |
| Alert rules / Alertmanager | One rule file, one routing tree | A rule change pages production on-call |
| Identity tenant | Same tenant for both | A client or rule change affects real users |
| Shared application chart | Every service renders it | Each chart bump restarts every consumer once |

---

## PHASE A — The change table

Read every file from the main branch (`git show origin/main:<path>`), not from a stale
clone or a feature branch.

| id | description | repo · file:lines | risk (what breaks for whom) | env | order | proof | rollback |
|---|---|---|---|---|---|---|---|
| C1 | Add a grace period to the node pool | infra · nodepool.tf:30-34 | changes the node pool hash → every node `Drifted`, replaced 10% at a time | staging + prod | 1, in window | plan shows only that field; nodes replaced, pods Ready | revert the line, apply |
| C2 | Annotate one database pod | app · values-staging.yaml:12 | applied in place, no restart | staging | 2 | annotation present on the running pod | remove the key |

Also write the alternative you did not choose and why. Read the **whole** plan: with
`terraform -target`, unapplied changes already on main that the target depends on (an
endpoint CIDR list, an OIDC thumbprint) come along. Every extra line in the plan becomes
a row, or you stop.

## PHASE B — Owner ok per row

- Present the table; wait for an explicit ok per row.
- A row approved for staging is not approved for production.
- If the plan or diff grows, go back to the table.

## PHASE C — Executor and independent reviewer

- Executor: one PR per repo, minimal diff, PR body written from a file
  (`--body-file`), never pasted through a numbered viewer.
- Reviewer: works in its own worktree and never checks out the executor's:

```bash
git fetch origin
git worktree add "$SCRATCH/rev1" <head-sha>
# review in $SCRATCH/rev1, then:
git worktree remove "$SCRATCH/rev1"
```

- Verdict: `APPROVE` or `REQUEST_CHANGES`, citing the SHA reviewed.

## PHASE D — Merge on the approved head only

```bash
gh pr merge <N> --repo <org>/<repo> --squash --match-head-commit <approved-sha>
```

- `--match-head-commit` refuses if anyone pushed after the review.
- Never `--admin` to get around a failing check or a missing review.
- For a GitOps-synced path, the merge is the deploy: merge inside the window.

Check the squash commit message afterwards. Text copied through `cat -n` or a numbered
viewer keeps its line-number prefixes:

```bash
git log -1 --format=%B --output="$SCRATCH/msg.txt" <squash-sha>
grep -nE '^\s*[0-9]+\s{2,}\S' "$SCRATCH/msg.txt" && echo "line-number leak"
```

## PHASE E — Apply in the window

- Apply only the reviewed plan, only in the agreed window.
- Record per row: `applied at <time>`, the command, and the proof.
- If a row is merged but not applied, write "pending apply" where the team will see it;
  the next apply of anything in that root will drag it in.
- Roll back per row, not "all of it", unless the table says so.

---

## ANTI-PATTERNS

| Violation | Why it hurts | Do instead |
|---|---|---|
| Calling a change on a shared resource "staging only" | Production depends on it too | Treat it as a production change, with a window |
| Approving the whole PR when the table had three rows | Hitchhikers reach production | Ok per row |
| Reviewer checks out the executor's worktree | Detached checkouts orphan commits and mix states | `git worktree add <scratch>/revN <sha>` |
| Merging after a push that came after the approval | Unreviewed bytes go out | `--match-head-commit <approved-sha>` |
| Assuming merge applied Terraform | CI only validated; the cloud is unchanged | Apply in the window, record "applied at" |
| Assuming a GitOps merge is "just code" | The controller deploys it immediately | Merge inside the window |
| Skimming a `-target` plan | Unapplied main changes come along | Read every line; extra line → new row or stop |
| Fixing staging inside a production-only change | Unreviewed scope | Separate row, separate ok |

---

## PRE-DONE CHECKLIST

- [ ] Every row has file:lines from main, risk as "what breaks for whom", order, proof, rollback.
- [ ] Owner ok recorded per row.
- [ ] Reviewer verdict cites the merged SHA; merge used `--match-head-commit`.
- [ ] Squash message checked for line-number prefixes.
- [ ] Applied in the window; "applied at" and proof recorded; pending applies written down.

## REFERENCE

- Sibling skills: `terraform-iac` (plan review, `-target`, endpoint windows), `gitops-argocd` (sync policy, self-heal), `karpenter-operations` (node pool drift), `alert-triage` (where the change request usually starts), `github-cli` (`gh pr merge` flags), `create-harness` (operating rules for agent-written changes).
