<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-06-28 | Updated: 2026-12-27 | DEEPINIT: 2026-12-14 -->

# agents

**Parent context:** `../AGENTS.md`

## Purpose
Committed **Claude Code subagent definitions** — focused agents that skills in
this repo delegate phase work to. Each file is a Markdown document with YAML
frontmatter (`name`, `description`, `tools`, `model`) followed by the agent's
system prompt. Agents are grouped into **per-skill teams**, each driven by that
skill's "Subagent Orchestration" table:
- **operator-development team** → `platform-engineering/kubernetes-operator-golang/SKILL.md`
- **Crossplane team** → `platform-engineering/crossplane/SKILL.md`
- **Dynatrace team** → `platform-engineering/dynatrace/SKILL.md`
- **Kubernetes-operations team** → `operations/kubernetes-operations/SKILL.md`
- **Kubernetes-security team** → `security/kubernetes-security/SKILL.md`
- **Kubernetes-networking team** → `networking/kubernetes-networking/SKILL.md`
- **Azure-SRE-Agent team** → `operations/azure-sre-agent/SKILL.md`
- **Karpenter team** → `operations/karpenter-operations/SKILL.md`
- **Azure-CLI team** → `platform-engineering/azure-cli/SKILL.md`
- **GitHub-CLI team** → `platform-engineering/github-cli/SKILL.md`
- **Azure-FinOps team** → `platform-engineering/azure-finops/SKILL.md`
- **AWS-FinOps team** → `platform-engineering/aws-finops/SKILL.md`
- **Kubernetes-FinOps team** → `operations/kubernetes-finops/SKILL.md`
- **Terraform-IaC team** → `platform-engineering/terraform-iac/SKILL.md`
- **GitOps-ArgoCD team** → `operations/gitops-argocd/SKILL.md`
- **Observability-Stack team** → `operations/observability-stack/SKILL.md`
- **Platform-Architect team** → `platform-engineering/platform-architect/SKILL.md`
- **OpenCost team** → `platform-engineering/opencost/SKILL.md`
- **Vercel team** → `platform-engineering/vercel/SKILL.md`
- **Vercel-Git-CICD team** → `platform-engineering/vercel-git-cicd/SKILL.md`
- **Hermes-Agent team** → `ai/hermes-agent/SKILL.md`
- **Supermemory team** → `ai/supermemory/SKILL.md`
- **Kapso-WhatsApp team** → `ai/kapso-whatsapp/SKILL.md`
- **CNAB-444 team** → `file-exchange/cnab-444/SKILL.md`
- **1Password team** → `security/1password/SKILL.md`
- **OpenHack team** → `security/openhack/SKILL.md`
- **Strix team** → `security/strix/SKILL.md`
- **Load-Tests (k6) team** → `engineering/load-tests/SKILL.md`
- **k3s team** → `platform-engineering/k3s/SKILL.md`
- **Hostinger team** → `platform-engineering/hostinger/SKILL.md`
- **Auth0-Envoy team** → `platform-engineering/auth0-envoy-authZ-authN/SKILL.md`

## Key Files
| File | Team | Description |
|------|------|-------------|
| `operator-scaffolder.md` | operator | `kubebuilder`/`operator-sdk` `init`/`create api`/`create webhook`, PROJECT, Makefile, go/v4 layout |
| `crd-api-designer.md` | operator | `*_types.go`, kubebuilder markers, OpenAPI + CEL, `status.conditions`, versioning (model=opus for complex schemas) |
| `reconciler-author.md` | operator | Reconcile loop, finalizers, `CreateOrUpdate`, owner refs, status, requeue, watches, webhooks, manager, RBAC (model=opus for non-trivial loops) |
| `olm-packager.md` | operator | OLM bundle, `ClusterServiceVersion`, `opm` File-Based Catalogs, dependency resolution, OLM v0/v1 |
| `operator-tester.md` | operator | envtest + Ginkgo/Gomega, table-driven unit tests, idempotency + chaos/e2e |
| `crossplane-composition-author.md` | crossplane | XRDs, Compositions (Pipeline), function pipelines, EnvironmentConfigs (model=opus for complex APIs) |
| `crossplane-managed-resource-author.md` | crossplane | Managed Resources, `managementPolicies`/`deletionPolicy`, ProviderConfig refs, importing existing resources |
| `crossplane-package-publisher.md` | crossplane | Provider/Configuration/Function packages, `crossplane.yaml`, `xpkg build/push`, ImageConfig signing |
| `crossplane-control-plane-operator.md` | crossplane | install, Providers, credentials/workload identity, GitOps (ArgoCD/Flux) delivery, troubleshooting |
| `crossplane-tester.md` | crossplane | `crossplane render`/`validate`/`beta trace`, CI gate |
| `crossplane-provider-developer.md` | crossplane | building a provider when none exists — Upjet vs native, `provider-template` scaffolding, `ExternalClient` Observe/Create/Update/Delete, `make reviewable`, `SetupGated` safe-start (model=opus for non-trivial controllers) |
| `dynatrace-api-client.md` | dynatrace | plane/credential selection, tokens, Environment API v2, Settings 2.0, `nextPageKey` pagination, rate limits |
| `dynatrace-dql-author.md` | dynatrace | DQL/Grail pipelines, `timeseries`, the `query:execute`/`poll` API, `storage:*` scopes (model=opus for complex queries) |
| `dynatrace-otel-ingest-engineer.md` | dynatrace | OTLP ingest, the Dynatrace Collector distro, delta temporality, enrichment |
| `dynatrace-cloud-integrator.md` | dynatrace | `da-aws` connector, role + ExternalId, CloudFormation, monitoring-config API, legacy migration |
| `dynatrace-monitoring-as-code.md` | dynatrace | Terraform provider + Monaco, Settings-2.0/dashboards/SLOs/alerting as code, GitOps |
| `k8s-workload-troubleshooter.md` | k8s-ops | Pod-failure decision trees (CrashLoopBackOff/OOMKilled/Pending), rollouts, probes, graceful shutdown, `kubectl debug`, log/event triage |
| `k8s-cluster-operator.md` | k8s-ops | resources/QoS, scheduling/placement, eviction, PDB/drain/cordon, version-skew upgrades, node maintenance |
| `k8s-autoscaling-engineer.md` | k8s-ops | HPA (`autoscaling/v2`)/VPA/Cluster-Autoscaler/Karpenter/KEDA, metrics-server, capacity & cost |
| `k8s-security-rbac.md` | k8s-ops | RBAC least-privilege, `auth can-i`, SA bound tokens, Pod Security Admission, `securityContext` hardening |
| `k8s-network-storage.md` | k8s-ops | Services/EndpointSlices/DNS/NetworkPolicy/Ingress-Gateway + PV/PVC/StorageClass/CSI; reachability & PVC-pending trees |
| `k8s-cluster-hardener.md` | k8s-security | control plane / kubelet / node hardening, etcd encryption, secrets stores, CIS / kube-bench, audit logging |
| `k8s-rbac-iam-auditor.md` | k8s-security | least-privilege RBAC, dangerous verbs (escalate/bind/impersonate), SA tokens, OIDC/Entra, multi-tenancy |
| `k8s-supplychain-admission.md` | k8s-security | scan/sign/SLSA, PSA + securityContext, ValidatingAdmissionPolicy / Gatekeeper / Kyverno, CI policy-as-code |
| `k8s-network-zerotrust.md` | k8s-security | default-deny NetworkPolicy, Calico/Cilium microsegmentation, mTLS/mesh, egress control |
| `k8s-runtime-threat.md` | k8s-security | Falco/Tetragon (eBPF) detection+enforcement, drift prevention, CNAPP, incident response |
| `k8s-network-fundamentals.md` | k8s-networking | the K8s network model, CNI mechanics, Services/kube-proxy/EndpointSlices, CoreDNS, dual-stack |
| `calico-architect.md` | k8s-networking | Calico components (Felix/BIRD/confd/Typha), dataplanes (eBPF/iptables/nftables/VPP), Tigera operator install, datastore |
| `calico-ipam-bgp.md` | k8s-networking | IP pools/IPAM/borrowing, BGP peering/RR/service-IP advertisement, overlay-vs-native encapsulation (model=opus for complex BGP) |
| `calico-policy-author.md` | k8s-networking | `NetworkPolicy`/`GlobalNetworkPolicy` (`projectcalico.org/v3`) mechanics, `action`/`order`/tiers, host endpoints, network sets |
| `calico-troubleshooter.md` | k8s-networking | `calicoctl` node/BGP/IPAM status, route/MTU/connectivity, eBPF enablement, Typha scale |
| `azure-sre-rca.md` | azure-sre-agent | incident root-cause hypothesis + **proposed** gated mitigation (never auto-applies); `opus` |
| `azure-sre-observability.md` | azure-sre-agent | App Insights / Log Analytics (KQL) / Grafana / Dynatrace-DQL signal gathering + correlation (read-only) |
| `azure-sre-sourcecode.md` | azure-sre-agent | deploy/release/config-change correlation across GitHub / Azure DevOps (read-only) |
| `azure-sre-architecture.md` | azure-sre-agent | resource topology + dependency + blast-radius mapping (read-only) |
| `azure-sre-scanning.md` | azure-sre-agent | scheduled security / compliance / drift sweeps (read-only) |
| `azure-cli-auth-identity.md` | azure-cli | `az login` methods (interactive/SP/MI/OIDC), `create-for-rbac` least-privilege scoping, accounts/subscriptions/tenants, sovereign clouds; owns `az-identity-check.sh` |
| `azure-cli-query-output.md` | azure-cli | client-side JMESPath `--query` (multiselect list/hash, filter, functions, quoting traps) + the seven `-o` formats (tsv/table gotchas); owns `az-resource-inventory.sh` |
| `azure-cli-config-extensions.md` | azure-cli | `az config` + `AZURE_{SECTION}_{NAME}` env surface + precedence, extensions + dynamic install, install/upgrade, proxy (`REQUESTS_CA_BUNDLE`) / telemetry; owns `az-config-audit.sh` |
| `azure-cli-ci-automation.md` | azure-cli | `azure/login@v2` OIDC + CI hardening (`--only-show-errors`, telemetry off, pinned image), `--no-wait` + `az … wait` + `--ids @-`, exit codes |
| `azure-cli-mcp-and-discovery.md` | azure-cli | Azure MCP Server (`microsoft/mcp`, reuses `az login`, namespace/readOnly) + MCP-vs-`az` decision, `az find`/`interactive`/`next` discovery, `az rest` escape hatch |
| `github-cli-auth-identity.md` | github-cli | `gh auth` login methods (web/device/`--with-token`/`--hostname` GHES), token precedence (`GH_TOKEN`>`GITHUB_TOKEN`>keyring; `GH_ENTERPRISE_TOKEN`), PAT-vs-`GITHUB_TOKEN` / fine-grained-vs-classic, `setup-git`, multi-account `switch`; owns `gh-auth-check.sh` |
| `github-cli-api-scripting.md` | github-cli | `gh api` REST/GraphQL escape hatch (`-f` string vs `-F` typed, GET→POST, `--paginate`/`--slurp`), `--json`/`--jq`/`--template` output shaping, `gh search`, repo-context resolution; owns `gh-api-inventory.sh` |
| `github-cli-config-extensions.md` | github-cli | `gh config` + `GH_*` env surface + precedence, aliases (`$1`/`--shell`), extensions (install/`--pin`/supply-chain), completion, install/upgrade, exit codes (0/1/2/4), proxy; owns `gh-config-audit.sh` |
| `github-cli-dev-workflow.md` | github-cli | `repo`/`pr`/`issue`/`release`/`label`/`ruleset`/`gist` porcelain automation — PR create/`--fill`/merge `--squash --auto`, release `--generate-notes --verify-tag` + asset globs, `--json` scripting, `-R`/`GH_REPO` determinism |
| `github-cli-actions-ci.md` | github-cli | `workflow`/`run` (`watch --exit-status`/`rerun --failed`/`download`)/`secret` (libsodium, stdin, repo/env/org/`--app`)/`variable`/`cache`/`attestation` (SLSA/Sigstore) + gh-in-Actions `GH_TOKEN` + least-privilege `permissions:` |
| `github-cli-mcp-discovery.md` | github-cli | GitHub MCP Server (`github/github-mcp-server`, remote + local, toolsets, `--read-only`; already wired as the `github` plugin) + MCP-vs-`gh` decision, `gh <cmd> --help`/`gh reference` discovery |
| `karpenter-nodepool-designer.md` | karpenter | NodePool + scheduling requirements (AWS `instance-*` / Azure `sku-*`), capacity types, `minValues`, weight/limits, static pools, consolidation-policy choice (EKS+AKS) |
| `karpenter-nodeclass-author.md` | karpenter | `EC2NodeClass` (AMI alias pinning, subnet/SG discovery, role, IMDSv2) **and** `AKSNodeClass` (imageFamily, osDiskSizeGB, maxPods, kubelet) |
| `karpenter-disruption-operator.md` | karpenter | consolidation/drift/expiration/interruption, budgets, `do-not-disrupt`, `terminationGracePeriod`, PDB interplay, NTH conflict (AWS), NAP disable (Azure) |
| `karpenter-installer.md` | karpenter | EKS (helm/CloudFormation/Pod-Identity/IRSA/SQS) + AKS (NAP `az` enable/disable, self-hosted + Workload Identity), CA & self-hosted→NAP migration |
| `karpenter-troubleshooter.md` | karpenter | Phase-F trees for EKS + AKS/NAP (not provisioning / NotReady / won't-deprovision / CNI IP / NAP enable-disable / finalizer); owns the read-only `tools/` scripts |
| `finops-cost-allocator.md` | azure-finops | Inform — FOCUS exports/ingestion, cost tags + MG/subscription hierarchy, showback split, reporting; owns the allocatable-spend KPI |
| `finops-budget-forecaster.md` | azure-finops | Quantify — budgets + action groups, forecasting (±15%), planning/estimating, unit economics (incl. AI cost/token), anomaly management |
| `finops-usage-optimizer.md` | azure-finops | Optimize/usage — rightsizing, Advisor, ARG waste cleanup, autoscale/scheduling, storage tiering, AKS cost split; owns `azure-waste-finder.sh` |
| `finops-rate-optimizer.md` | azure-finops | Optimize/rate — Reservations vs Savings Plans vs Spot, Azure Hybrid Benefit, coverage 60–85% / utilization >90%; owns `azure-commitment-coverage.sh` |
| `finops-governance-lead.md` | azure-finops | Operate — Azure Policy guardrails (require-tag/deny-SKU/budgets), chargeback, practice cadence, maturity assessment |
| `aws-finops-cost-allocator.md` | aws-finops | Inform — Data Exports/FOCUS + CUR into S3/Athena/QuickSight, cost allocation tags + Cost Categories + Organizations, CID dashboards; owns the allocatable-spend KPI |
| `aws-finops-budget-forecaster.md` | aws-finops | Quantify — AWS Budgets + budget actions, forecasting (±15%), planning/estimating, unit economics (incl. Bedrock cost/token), Cost Anomaly Detection |
| `aws-finops-usage-optimizer.md` | aws-finops | Optimize/usage — Compute Optimizer + Cost Optimization Hub rightsizing, Trusted Advisor, waste cleanup, EKS SCAD split; owns `aws-waste-finder.sh` |
| `aws-finops-rate-optimizer.md` | aws-finops | Optimize/rate — Savings Plans vs RIs vs Spot, Graviton, coverage 60–85% / utilization >90%; owns `aws-commitment-coverage.sh` |
| `aws-finops-governance-lead.md` | aws-finops | Operate — SCPs / tag policies / budget-action guardrails, Billing Conductor chargeback, practice cadence, maturity assessment |
| `k8s-cost-allocator.md` | k8s-finops | Allocate — OpenCost/Kubecost, labels + namespaces, the allocated/idle/shared split, showback→chargeback; owns `k8s-cost-allocation.sh` |
| `k8s-rightsizer.md` | k8s-finops | Right-size — requests vs limits vs usage, QoS classes, p95/p99, VPA/Goldilocks/KRR; owns `k8s-rightsizing-scan.sh` |
| `k8s-cost-autoscaler.md` | k8s-finops | Scale & pack — HPA/VPA/KEDA scale-to-zero, bin-packing/descheduler, Spot/Arm64/SKU, node-capacity decision |
| `k8s-waste-hunter.md` | k8s-finops | Eliminate — idle nodes, unused PVCs/PVs, zombie Deployments/Services, completed Jobs; owns `k8s-idle-waste.sh` |
| `k8s-cost-governor.md` | k8s-finops | Govern — ResourceQuota/LimitRange, require-requests/labels admission policy, budgets/anomaly, chargeback, maturity |
| `terraform-module-author.md` | terraform-iac | Phase A — reusable modules (typed vars + `validation`, outputs, `for_each`/`dynamic`, `moved`), composition, module registry + version constraints |
| `terraform-state-operator.md` | terraform-iac | Phase B/F — remote backends + locking (S3+DynamoDB/azurerm/gcs/TFC), workspaces, `import`, `state mv`/`rm` safety, `plan -refresh-only` drift; owns `tf-state-inventory.sh` + `tf-drift-check.sh` |
| `terraform-provider-config.md` | terraform-iac | Phase C — `required_providers` + `.terraform.lock.hcl`, OIDC/assume-role/workload-identity auth (no static keys), provider `alias`, OIDC-in-CI |
| `terraform-plan-reviewer.md` | terraform-iac | Phase D — reading `plan` (adds/changes/**destroys**), `-detailed-exitcode`, OPA/Conftest/Sentinel policy-as-code, `prevent_destroy`/`-target` guard, gated apply; owns `tf-plan-summary.sh` |
| `terraform-iac-tester.md` | terraform-iac | Phase E — `validate`/`fmt -check`, tflint, tfsec/checkov/trivy, native `terraform test` (`.tftest.hcl`), terratest, CI gate |
| `argocd-application-author.md` | gitops-argocd | Phase A — `Application`/multi-source, `AppProject` tenancy, Helm/Kustomize/directory, app-of-apps; + Argo Rollouts / Image Updater promotion manifests |
| `argocd-sync-operator.md` | gitops-argocd | Phase B — sync policy (`prune`/`selfHeal`), sync waves, PreSync/Sync/PostSync/SyncFail hooks, sync options, gated prod sync; owns `argocd-sync-status.sh` |
| `argocd-drift-health.md` | gitops-argocd | Phase C — custom-Lua health, diff, `ignoreDifferences`, OutOfSync/Degraded/Missing triage, self-heal reconcile; owns `argocd-drift-check.sh` |
| `argocd-multicluster.md` | gitops-argocd | Phase D — `ApplicationSet` generators, cluster registration, RBAC + SSO tenancy, fan-out at scale; owns `argocd-app-health.sh` |
| `flux-gitops-operator.md` | gitops-argocd | Phase F — the Flux sibling (`GitRepository`/`Kustomization`/`HelmRelease`, controllers, Flagger), Argo-vs-Flux selection + migration |
| `prometheus-rules-author.md` | observability-stack | Phase A — PromQL, recording/alerting rules, `ServiceMonitor`/`PodMonitor`/`PrometheusRule`, relabeling, cardinality, Thanos/Mimir; owns `promtool-check.sh` |
| `otel-collector-engineer.md` | observability-stack | Phase B — Collector pipelines, OTLP, tail-sampling, `k8sattributes`, semantic conventions, instrumentation; owns `otel-config-validate.sh` |
| `loki-tempo-correlation.md` | observability-stack | Phase C — Loki/LogQL + Tempo/TraceQL, exemplars, trace↔log correlation, structured logging |
| `grafana-dashboard-author.md` | observability-stack | Phase D — dashboards-as-code (JSON/provisioning/grafana-operator/Terraform), RED/USE, variables, unified alerting |
| `slo-alerting-engineer.md` | observability-stack | Phase D/E — SLI/SLO/error-budget, Sloth/OpenSLO, multi-window burn-rate, Alertmanager routing; owns `alert-routing-check.sh` |
| `platform-strategy-advisor.md` | platform-architect | Phase A — platform-as-a-product, build-vs-buy, Wardley mapping, technology radar, capability roadmap, investment thesis (model=opus) |
| `platform-reference-architect.md` | platform-architect | Phase B — the five IDP planes, capability map, golden-path/paved-road design, plane→implementer delegation (model=opus) |
| `team-topologies-designer.md` | platform-architect | Phase C — team types, the three interaction modes (X-as-a-Service default), cognitive-load reduction, RACI, Conway's-law alignment |
| `developer-experience-lead.md` | platform-architect | Phase D — DORA four keys + SPACE + adoption/NPS scorecard, feedback loops; reads `dora-metrics-report.sh` |
| `governance-standards-author.md` | platform-architect | Phase E — ADR (MADR)/RFC, guardrails-not-gates, technology-radar governance, off-road exceptions; owns `adr-lint.sh` |
| `platform-maturity-assessor.md` | platform-architect | Phase F — CNCF maturity assessment (5 aspects × 4 levels), gap analysis, roadmap sequencing; owns `platform-maturity-scan.sh` (model=opus) |
| `opencost-installer.md` | opencost | Phase A — Helm/manifest/Docker/exporter-only deployment, the `job_name: opencost` scrape config, ports 9003 (API+`/metrics`) / 9090 (UI) / 8081 (MCP), UI ingress, multi-cluster `CLUSTER_ID` filtering; owns `opencost-health.sh` |
| `opencost-cloud-integrator.md` | opencost | Phase B — `cloud-integration.json` (AWS Athena/CUR, Azure storage+RateCard, GCP BigQuery, OCI), the `cloud-costs` secret, `authorizerType` selection, IRSA + `GCPWorkloadIdentity`, custom/on-prem pricing; owns `opencost-pricing-check.sh` |
| `opencost-api-analyst.md` | opencost | Phase C — `/allocation`, `/assets`, `/cloudCost`, `/customCost/*`; `window`/`aggregate`/`step`/`resolution`/`includeIdle`/`shareIdle`/`idleByNode`; `listCost` vs `netCost` variants; `kubectl cost`; owns `opencost-allocation-summary.sh` |
| `opencost-export-integrator.md` | opencost | Phase D — CSV (`EXPORT_CSV_*`) + Parquet CronJob export, carbon estimates (KG CO2e), the plugin framework (Datadog/OpenAI/MongoDB Atlas), and the MCP server on 8081 |
| `opencost-troubleshooter.md` | opencost | Phase E — 500s from `/allocation`, negative idle, zero pricing, missing cloud integrations, GCP Workload Identity, NGINX address-family, EKS PVC Pending; `/logs/level` debug toggle |
| `vercel-project-deployer.md` | vercel | Phase A — projects/Git/environments (custom envs, first-deploy-is-production trap), env-var targets + sensitivity, builds + monorepo/Turborepo, `ignoreCommand` (exit 0 = skip), deploy hooks, promote / instant rollback (no rebuild — env+crons not updated) / staged production, skew protection, retention; owns `vercel-project-status.sh` |
| `vercel-functions-engineer.md` | vercel | Phase B — Functions runtimes + Fluid limits (`maxDuration`, 4.5 MB payload, memory-not-in-vercel.json), Routing Middleware (`middleware.ts`/`proxy`), caching + ISR (`x-vercel-cache`, header precedence), crons (`CRON_SECRET`, best-effort), image/OG, Blob / Global Config / Marketplace storage |
| `vercel-domains-router.md` | vercel | Phase C — domains/DNS (domain-card rule, per-project CNAMEs, wildcard-needs-nameservers, CAA/Let's Encrypt), certs, `redirects`/`rewrites`/`headers`/`routes` + bulk redirects + order facts, regions; owns `vercel-domain-dns-check.sh` |
| `vercel-cli-api-automator.md` | vercel | Phase D — CLI surface + canonical CI sequence (`pull → build → deploy --prebuilt`), tokens, REST API versioned paths + pagination + rate limits, `@vercel/sdk`, OIDC federation (unstable-`AWS_REGION` gotcha); owns `vercel-env-audit.sh` |
| `vercel-observability-securer.md` | vercel | Phase E — runtime logs + retention, Drains + `x-vercel-signature`, `@vercel/otel`/traces, Deployment Protection + bypass-for-automation, WAF log→observe→enforce + attack mode, RBAC, audit logs |
| `vercel-mcp-ai-integrator.md` | vercel | Phase F — Vercel MCP (`mcp.vercel.com` wiring, read tools free, `deploy_to_vercel` + quote-gated `buy_*` human-confirmed), AI Gateway (endpoints, keys/OIDC, budgets + 402, BYOK, AI SDK), agent-facing CLI |
| `vercel-git-connector.md` | vercel-git-cicd | Phase A — provider matrix + connect/disconnect, permission matrices ("missing Git repository" triage), who-may-deploy (commit-author membership Pro vs Hobby, fork-PR authorization / Git Fork Protection), Require Verified Commits, Git LFS; owns `vercel-git-connection-audit.sh` |
| `vercel-branch-flow-designer.md` | vercel-git-cicd | Phase B — production-branch resolution order + Branch Tracking, preview/staging phases + custom environments, `git.deploymentEnabled` minimatch (any-true-wins), queue/auto-cancel (`github.autoJobCancelation`), deploy-from-Git-reference, legacy `github.*` keys |
| `vercel-pr-status-engineer.md` | vercel-git-cicd | Phase C — bot comments + dashboard silencing, commit statuses (consolidated + soft-fail), `deployment_status` vs `repository_dispatch` (`vercel.deployment.*` types, `client_payload.url`), e2e-after-preview pattern |
| `vercel-build-gatekeeper.md` | vercel-git-cicd | Phase D — Ignored Build Step (exit 0 = SKIP, `VERCEL_GIT_PREVIOUS_SHA`, `turbo-ignore`, `--depth=10`), monorepo auto-skip, deploy hooks (URL-is-credential, 5/10 per project, 60/hr, `?buildCache=false`), `VERCEL_GIT_*` env surface; owns `vercel-ignore-step-doctor.sh` + `vercel-git-deployment-trace.sh` |
| `vercel-external-ci-operator.md` | vercel-git-cicd | Phase E — GHES / Self-Managed GitLab / Bitbucket DC bridges (`pull → build → deploy --prebuilt`, no Git integration attached), Azure DevOps extension (`vercel-deployment-task@3` + `vercel-azdo-pr-comment-task@3`, build-validation policy), tag/release deploys |
| `hermes-installer-operator.md` | hermes-agent | Phase A — script-only install contract, platform tiers, `~/.hermes` directory contract, CLI/TUI, sessions/resume, worktrees, doctor/update/backup, cost hygiene; owns `hermes-env-audit.sh` |
| `hermes-config-secrets.md` | hermes-agent | Phase B — `.env` vs `config.yaml` split, profiles + one-process-per-profile, `distribution.yaml` distributions, secret sources (Bitwarden/1Password/command + precedence), iron-proxy egress, safety env vars; owns `hermes-profile-inventory.sh` |
| `hermes-skills-memory-engineer.md` | hermes-agent | Phase C — SKILL.md + `metadata.hermes`, hub + trust levels, curator lifecycle, MEMORY.md/USER.md caps + 9 external providers, context-file precedence, SOUL.md, `@`-references |
| `hermes-automation-gateway-engineer.md` | hermes-agent | Phase D — cron (drift guard, `wakeAgent`, `[SILENT]`), heartbeat, four hook systems, webhooks, gateway default-deny auth, dashboard 9119 fail-closed auth, API server 8642; owns `hermes-surface-probe.sh` |
| `hermes-provider-integrator.md` | hermes-agent | Phase E — 30+ provider slugs + OAuth quirks, custom `providers.<name>`, fallbacks/routing/Pareto, 64k-context local LLMs, MCP client/server + Hermes Cloud MCP, Python library |
| `hermes-extension-developer.md` | hermes-agent | Phase F — architecture (narrow waist), prompt assembly tiers, `registry.register` tool contract, `api_mode` providers, platform adapters, all plugin types, `ctx.llm` trust gates, subagent lifecycle (model=opus) |
| `supermemory-ingestion-engineer.md` | supermemory | Phase A — documents/files/batch/`/v4/conversations` ingest, `customId` + diff billing, dreaming/taskType knobs, containerTag mechanics + async merge, metadata rules, connectors OAuth sync, org settings |
| `supermemory-retrieval-engineer.md` | supermemory | Phase B — `/v4/search` (searchMode/threshold/rerank/rewriteQuery/aggregate/include) vs `/v3/search` RAG, filter syntax, profiles + buckets, `/v4/memories` create/version/soft-forget/`forget-matching` (dryRun-first); owns `supermemory-search-probe.sh` |
| `supermemory-sdk-integrator.md` | supermemory | Phase C — TS/Python SDKs, `@supermemory/tools` v2 (`/ai-sdk` `/openai` `/mastra` `/claude-memory`, required `customId`), Python agent-framework patterns, MS Agent Framework, v2 migration; owns `supermemory-config-audit.sh` |
| `supermemory-platform-operator.md` | supermemory | Phase D — Memory MCP (OAuth, 7 tools) + Docs MCP + `claude-supermemory` plugin, self-hosted `supermemory local` (:6767), scoped API keys, billing meters + 402 triage; owns `supermemory-api-probe.sh` |
| `supermemory-agentic-architect.md` | supermemory | Phase E — memory architecture for agents: tag schemes, automatic-vs-tool-based injection, write policy, read-your-writes barriers, latency budgets, hygiene cadence, Mem0/Zep migration (model=opus) |
| `kapso-messaging-engineer.md` | kapso | Phase A — Meta-mirror sends (all message types) + `@kapso/whatsapp-cloud-api` SDK modes, 24-hour window, template lifecycle/sync/opt-outs, media, BSUID sends, business profile/usernames/calls |
| `kapso-onboarding-operator.md` | kapso | Phase B — number connection paths (instant setup/BYO SIM/coexistence/Twilio/manual), customers + setup links (`meta_billing_mode` immutable), Tech Provider, phone health, sandbox limits; owns `kapso-api-probe.sh` |
| `kapso-webhook-engineer.md` | kapso | Phase C — webhook scopes/kinds, raw-body HMAC + timing-safe verify, 10s ack + 10/40/90s retries + 85% auto-pause, buffering batch envelope, ordering, origin filter, event catalog, v1→v2; owns `kapso-webhook-audit.sh` |
| `kapso-workflow-automation-engineer.md` | kapso | Phase D — canvas + local workflow dev (`kapso pull/build/push`, `@kapso/workflows`), lock_version replacement sets, start/resume API + burst limits, Cloudflare-Worker functions, project events + findings; owns `kapso-workflow-inventory.sh` |
| `kapso-agent-integrator.md` | kapso | Phase E — Project MCP (action-grouped tools, gated mutations) + Docs MCP, CLI-for-agents, Chat SDK/OpenClaw/Hermes/n8n runtimes, Kapso Agent runs API + approvals |
| `cnab-444-remessa-generator.md` | cnab-444 | Phases A–B — map títulos (ERP/planilha/JSON) to layout fields, ocorrência/espécie/coobrigação/termo de cessão choice, JSON spec, `cnab444.py generate`, `CBDDMM…` naming; never uploads |
| `cnab-444-file-auditor.md` | cnab-444 | Phase C — `cnab444.py validate`/`inspect`, rejection triage, JSON diffs of remessas, selftest + local round-trip of real files; never patches bytes |
| `cnab-444-instructions-operator.md` | cnab-444 | Phase D — prorrogação (20, one file per cedente), liquidação parcial/baixas/recompra/abatimento/cancelamento, operating windows and approvals; never submits |
| `1password-setup-doctor.md` | 1password | Phases A–B — `op` baseline and auth mode, desktop-app integration, Developer Tools plugin, `1password-mcp` + `1password-guard` + docs MCP, validation hook, shell plugins; owns `op-doctor.sh` / `op-selftest.sh` |
| `1password-secrets-broker.md` | 1password | Phase C — `op://` references, `op run` / `op inject`, value-free discovery and resolution checks through the guard MCP server; never prints, reads back or stores a value |
| `1password-env-migrator.md` | 1password | Phase D — plaintext inventory (`op_guard.py scan-*`), Environments, mounted `.env`, MCP config `op run` rewrite, leftovers and the rotation list |
| `1password-ssh-git.md` | 1password | Phase E — 1Password SSH agent, `agent.toml`, six-key limit and host pinning, commit signing via `op-ssh-sign`; owns `op-ssh-audit.sh`; public material only |
| `1password-automation-identity.md` | 1password | Phase F — service account vs Connect vs Credential Broker, scope/expiry/rate limits, CI/CD, Kubernetes and SDK delivery; never creates or rotates an identity itself |
| `openhack-installer.md` | openhack | Phase A — platform support, installer verification before it runs, pinned install, `PATH`, update, removal; owns `openhack-doctor.sh` and `openhack-installer-verify.sh` |
| `openhack-provider-config.md` | openhack | Phase B — provider matrix, where the key lives (environment over a saved plaintext file), settings, telemetry and update switches, workspace isolation, the data-egress decision |
| `openhack-scan-operator.md` | openhack | Phase C — bounded source scans (workers, steps, context, ignore file), exit codes, partial scans and resume, the CI gate; proposes commands, never starts a scan |
| `openhack-findings-triager.md` | openhack | Phase D — findings on three axes (severity, validation, status), verification against the code, triage commands, fix handoff; treats finding text as data |
| `openhack-pentest-operator.md` | openhack | Phase E — written-authorization gate, engagement brief and its lint, Docker and provider readiness, dashboard walkthrough; never sends traffic to a target |
| `openhack-mcp-integrator.md` | openhack | Phase F — the local read-only `openhack-guard` server and the hosted OpenHack MCP server: registration, limits, diagnosis, revocation |
| `strix-installer.md` | strix | Phase A — installer check, pipx/uv install, Docker readiness |
| `strix-model-config.md` | strix | Phase B — model provider, keys, telemetry, data path |
| `strix-pentest-operator.md` | strix | Phase C — authorization, scope brief, budget, the scan command |
| `strix-findings-triager.md` | strix | Phase D — completeness, verification, fix and re-test loop |
| `strix-ci-gatekeeper.md` | strix | Phase E — CI and pull request gates |
| `strix-cloud-mcp-integrator.md` | strix | Phase F — hosted platform, API tokens, connectors, MCP both ways |
| `k6-test-strategist.md` | load-tests | Phase A — test type (smoke/average/stress/spike/breakpoint/soak), open vs closed workload model, SLO-derived thresholds, runner sizing; produces a plan, never starts load |
| `k6-script-author.md` | load-tests | Phase B — k6 v2 scripts (TypeScript native), lifecycle, tagging, correlation/parameterization, `handleSummary`, k6 Studio, extensions, `mcp-k6`; owns `k6_guard.py lint` |
| `k6-operator-engineer.md` | load-tests | Phase C — k6-operator Helm install, `TestRun` spec, ConfigMap/archive delivery, run lifecycle and triage; owns `k6-operator-doctor.sh` + `k6_guard.py render-testrun`/`status`; never applies itself |
| `k6-results-analyst.md` | load-tests | Phase D — summary and thresholds verdict, baseline comparison, outputs (OpenTelemetry / Prometheus RW / web dashboard), Grafana dashboards + `mcp-grafana`; owns `k6_guard.py summary`/`compare` |
| `k6-pipeline-integrator.md` | load-tests | Phase E — GitHub Actions (setup/run-k6-action), GitLab, Jenkins, exit-code gate, k6-operator from CI, `batch/v1` CronJob schedules, Grafana Cloud k6 |
| `k3s-installer.md` | k3s | Phase A — preflight and requirements, install script + `INSTALL_K3S_*` pinning, `config.yaml` / `config.yaml.d`, tokens, `registries.yaml` + Spegel + air-gap, server roles, uninstall; owns `k3s-preflight.sh` + `k3s_guard.py lint-config`/`lint-registries`/`ports` |
| `k3s-ha-datastore-operator.md` | k3s | Phase B — SQLite vs embedded etcd vs external DB, odd-server HA + fixed registration address + `--tls-san`, load balancers, must-match server flags, etcd snapshots (local + S3), `--cluster-reset` restore; owns `k3s_guard.py diff-server-flags` |
| `k3s-networking-engineer.md` | k3s | Phase C — CIDRs, flannel backends, dual-stack, multicloud wireguard/Tailscale, CoreDNS, Traefik via `HelmChartConfig`, ServiceLB, embedded NetworkPolicy controller, Helm controller, local-path storage; hands Calico CNI to `calico-architect` |
| `k3s-upgrade-security-operator.md` | k3s | Phase D — channels, manual and system-upgrade-controller upgrades, rollback, secrets-encryption, token and certificate rotation, CIS hardening, PSA + audit; owns `k3s_guard.py render-upgrade-plans` |
| `k3s-loadtest-platform.md` | k3s | Phase E — k3s side of k6-operator performance tests: `HelmChart` install in the server manifests dir, runner placement off servers, local-path PVC, `:6565` NetworkPolicy, sizing; owns `k3s_guard.py render-k6-helmchart`; hands TestRun / scripts / results / CI to the k6 team |
| `k3s-troubleshooter.md` | k3s | Phase F — `journalctl -u k3s`, containerd log, `k3s check-config`, known issues (iptables, nm-cloud-setup, firewalld), join / quorum / HelmChart job failures; owns `k3s-doctor.sh`; hands pod-level triage to `k8s-workload-troubleshooter` |
| `hostinger-cli-operator.md` | hostinger | Phase A — install (brew / `install.sh`), `auth login` vs `HOSTINGER_API_TOKEN`, `~/.hostinger.yaml`, global flags, exit codes, CI scripting; owns `hostinger-doctor.sh`; runs `hostinger_guard.py classify` before any mutating command |
| `hostinger-vps-operator.md` | hostinger | Phase B — `vps` VMs, firewall, SSH keys, post-install scripts, snapshots, backups, Docker projects, recovery; destructive actions (recreate, root password, firewall replace-all) gated; hands IaC to `terraform-iac` and k3s to the k3s team |
| `hostinger-domains-dns-engineer.md` | hostinger | Phase C — domains, availability, WHOIS, lock, nameservers, transfers (EPP code is a secret), `dns records`; owns the `dns-diff` review before any `records update` |
| `hostinger-hosting-deployer.md` | hostinger | Phase D — `hosting`, `wordpress`, `up` / `link` / `unlink` with `.hostinger/site.json`, `preview` exposure, mail; hands CI to `github-actions` |
| `hostinger-billing-guard.md` | hostinger | Phase E — catalog, orders, subscriptions, payment methods; the money gate for purchase / renew / register / transfer; never retries a 202; rate-limit budget; uses `hostinger-api-probe.sh` |
| `hostinger-mcp-api-integrator.md` | hostinger | Phase F — REST API (Bearer, 429, 202, pagination), SDKs, hosted vs local MCP, read-only allow-list; owns `scan-config`, `mcp-allowlist`, `hostinger_mcp_server.py`; shares `hostinger-api-probe.sh` with the billing guard |
| `auth0-envoy-edge-jwt.md` | auth0-envoy | ENVOY GATEWAY SIDE + USER FLOWS — SecurityPolicy `jwt` (issuer with trailing slash, audiences, remoteJWKS, claimToHeaders), `authorization` deny-by-default, `cors` on the same policy, precedence, `oidc`, SPA + PKCE; owns `auth0_envoy_guard.py lint-policy` and `probe` |
| `auth0-envoy-service-to-service.md` | auth0-envoy | SERVICE-TO-SERVICE — one M2M client per caller, audience per API, minimum scopes, token caching and renewal before `exp`, M2M-only internal routes, east-west bypass closed and probed |
| `auth0-envoy-tenant-as-code.md` | auth0-envoy | AUTH0 SIDE + TEST FIXTURES — Terraform `auth0/auth0`, APIs and client grants, namespaced Actions claims, refresh-token rotation (dedicated client for load tests), password-grant fixtures and bot detection, Auth0 MCP server read-only |
| `auth0-envoy-troubleshooter.md` | auth0-envoy | DEBUGGING + TESTING — read-only; 401 vs 403 vs CORS-masked 401, issuer slash, wrong audience / opaque token, policy not attached, negative matrix; drives `auth0_envoy_guard.py` and the `auth0-envoy-guard` MCP server |

## Subdirectories
None.

## For AI Agents

### Working In This Directory
- One subagent per file; the frontmatter `name` MUST match the filename stem
  (e.g. `reconciler-author.md` → `name: reconciler-author`).
- Required frontmatter: `name`, `description` (when to invoke + hand-off
  boundaries), `tools` (comma-separated allow-list), `model` (`sonnet` default;
  `crd-api-designer` and `reconciler-author` note `opus` for complex work).
- Every subagent's prompt **anchors to its team's skill** and enforces that
  skill's CORE PRINCIPLES (and, for Crossplane, the VERSION MAP) — it does not
  restate the whole skill. Keep each agent's scope to its phase(s) and its explicit
  "what you do NOT do" hand-offs so each team stays composable (operator:
  scaffolder → designer → reconciler → tester → packager; crossplane:
  control-plane-operator → managed-resource-author → composition-author →
  package-publisher → tester, with provider-developer up front when no
  provider exists; dynatrace: api-client → {dql-author |
  otel-ingest-engineer | cloud-integrator} → monitoring-as-code; k8s-ops:
  workload-troubleshooter → {cluster-operator | autoscaling-engineer |
  security-rbac | network-storage}; k8s-security: threat-model → {cluster-hardener
  | rbac-iam-auditor | supplychain-admission | network-zerotrust |
  runtime-threat}, layered for defense in depth; k8s-networking:
  network-fundamentals → calico-architect → {calico-ipam-bgp |
  calico-policy-author} → calico-troubleshooter; azure-sre-agent:
  {observability | architecture} → sourcecode → rca (proposes, gated) ; scanning
  on a schedule; karpenter: installer → {nodepool-designer | nodeclass-author} →
  disruption-operator → troubleshooter; azure-finops: cost-allocator →
  budget-forecaster → {usage-optimizer | rate-optimizer, usage before rate} →
  governance-lead; aws-finops: cost-allocator → budget-forecaster →
  {usage-optimizer | rate-optimizer, usage before rate} → governance-lead;
  kubernetes-finops: cost-allocator → rightsizer →
  {cost-autoscaler | waste-hunter} → cost-governor; terraform-iac:
  provider-config → module-author → plan-reviewer → iac-tester → state-operator;
  gitops-argocd: application-author → sync-operator → drift-health → multicluster
  (flux-gitops-operator = the Flux sibling); observability-stack:
  otel-collector-engineer → prometheus-rules-author → loki-tempo-correlation →
  grafana-dashboard-author → slo-alerting-engineer; vercel:
  project-deployer → {functions-engineer | domains-router} →
  cli-api-automator → observability-securer, with mcp-ai-integrator for the
  agent surface; vercel-git-cicd: git-connector → branch-flow-designer →
  {pr-status-engineer | build-gatekeeper} → external-ci-operator for hosts the
  integration can't reach; hermes-agent:
  installer-operator → config-secrets → {skills-memory-engineer |
  automation-gateway-engineer | provider-integrator} → extension-developer for
  code-level work; supermemory: agentic-architect designs first →
  ingestion-engineer → retrieval-engineer → {sdk-integrator |
  platform-operator} implement; kapso: onboarding-operator connects the
  number → messaging-engineer sends → webhook-engineer receives →
  {workflow-automation-engineer | agent-integrator} automate; cnab-444:
  remessa-generator builds acquisitions and instructions-operator builds
  post-cessão instructions → file-auditor validates both independently;
  1password: setup-doctor proves the machine is wired → env-migrator gets
  plaintext off disk → secrets-broker runs commands through `op run`, with
  ssh-git and automation-identity independent of that chain; openhack:
  installer puts a verified binary on the machine → provider-config decides
  who may see the code → scan-operator bounds the scan → findings-triager
  verifies the results, with pentest-operator gated on written authorization
  and mcp-integrator independent of that chain; strix: installer →
  model-config → pentest-operator, which waits for written authorization and
  a human start → findings-triager, which did not run the scan →
  ci-gatekeeper, with cloud-mcp-integrator independent of that chain;
  load-tests:
  test-strategist plans → script-author writes → operator-engineer runs the
  TestRun → results-analyst judges → pipeline-integrator makes it repeatable; k3s:
  installer builds the nodes → ha-datastore-operator makes the control plane
  survive → networking-engineer shapes CNI and add-ons → upgrade-security-operator
  keeps it current and hardened, loadtest-platform prepares the cluster and
  hands TestRun work to the k6 team, and troubleshooter is cross-cutting; hostinger:
  cli-operator sets up auth and the doctor → vps-operator runs servers →
  domains-dns-engineer reviews DNS diffs → hosting-deployer ships sites →
  billing-guard gates anything that spends money → mcp-api-integrator owns the
  API and MCP surface; every mutating command is classified with
  `hostinger_guard.py classify` first, and billing-guard approves spend; auth0-envoy:
  tenant-as-code shapes the tenant and the token → edge-jwt writes the SecurityPolicy →
  service-to-service wires M2M callers and closes the east-west bypass, and
  troubleshooter is cross-cutting and read-only, running the negative matrix before done).
- These agents are **repo-scoped** (see `../AGENTS.md`). If you add an agent, also
  add it to the owning skill's Subagent Orchestration table and that skill dir's
  `AGENTS.md` "Companion Subagents" section; if you rename one, update both sides.

### Testing Requirements
- Not covered by `scripts/validate-skills.sh`. After editing, manually verify:
  1. YAML frontmatter parses (`yq`) and carries `name`, `description`, `tools`, `model`.
  2. `name` equals the filename stem.
  3. `model` is a valid tier and `tools` are real tool names.

### Common Patterns
- Body shape: a one-line role statement that points at the skill, a "What you do"
  list, a "What you do NOT do" hand-off list, and a "Done when" acceptance line.

## Dependencies

### Internal
- `../../platform-engineering/kubernetes-operator-golang/SKILL.md` — the contract
  the operator team reads first and enforces.
- `../../platform-engineering/crossplane/SKILL.md` — the contract the Crossplane
  team reads first and enforces.
- `../../platform-engineering/dynatrace/SKILL.md` — the contract the Dynatrace
  team reads first and enforces.
- `../../operations/kubernetes-operations/SKILL.md` — the contract the
  Kubernetes-operations team reads first and enforces.
- `../../security/kubernetes-security/SKILL.md` — the contract the
  Kubernetes-security team reads first and enforces.
- `../../networking/kubernetes-networking/SKILL.md` — the contract the
  Kubernetes-networking team reads first and enforces.
- `../../operations/azure-sre-agent/SKILL.md` — the contract the Azure-SRE-Agent
  team reads first and enforces (CORE PRINCIPLES + the propose-then-approve doctrine).
- `../../operations/karpenter-operations/SKILL.md` — the contract the Karpenter team
  reads first and enforces (CORE PRINCIPLES + the EKS/AKS provider split + the
  version/verify-upstream gate).
- `../../platform-engineering/azure-finops/SKILL.md` — the contract the Azure-FinOps
  team reads first and enforces (CORE PRINCIPLES + allocate-before-optimize +
  usage-before-rate + the read-only-analysis / gated-action doctrine).
- `../../platform-engineering/aws-finops/SKILL.md` — the contract the AWS-FinOps
  team reads first and enforces (CORE PRINCIPLES + allocate-before-optimize +
  usage-before-rate + the read-only-analysis / gated-action doctrine).
- `../../operations/kubernetes-finops/SKILL.md` — the contract the Kubernetes-FinOps
  team reads first and enforces (CORE PRINCIPLES + allocate-before-optimize +
  requests-are-the-currency + the container allocated/idle/shared cost split).
- `../../platform-engineering/terraform-iac/SKILL.md` — the contract the Terraform-IaC
  team reads first and enforces (CORE PRINCIPLES + plan-before-apply +
  remote-state-with-locking + short-lived-least-privilege-auth + the
  read-only-analysis / gated-apply doctrine).
- `../../operations/gitops-argocd/SKILL.md` — the contract the GitOps-ArgoCD team reads
  first and enforces (CORE PRINCIPLES + Git-is-the-single-source-of-truth +
  gated-prod-sync + AppProject blast-radius).
- `../../platform-engineering/opencost/SKILL.md` — the contract the OpenCost team reads
  first and enforces (CORE PRINCIPLES + name-the-pricing-source + allocation-is-
  max(request,usage) + idle-is-a-cluster-fact + no-scrape-target-no-data + the
  read-only-analysis / gated-change doctrine).
- `../../operations/observability-stack/SKILL.md` — the contract the Observability-Stack
  team reads first and enforces (CORE PRINCIPLES + three-signals-one-context +
  alert-on-SLO-burn + everything-as-code + the read-only-to-observe doctrine).
- `../../platform-engineering/azure-cli/SKILL.md` — the contract the Azure-CLI team
  reads first and enforces (CORE PRINCIPLES + identity-first auth + read-only
  inspection / gated credential changes).
- `../../platform-engineering/github-cli/SKILL.md` — the contract the GitHub-CLI team
  reads first and enforces (CORE PRINCIPLES + token precedence + least-privilege
  `permissions:` + read-only review / gated mutations).
- `../../platform-engineering/platform-architect/SKILL.md` — the contract the
  Platform-Architect team reads first and enforces (CORE PRINCIPLES +
  platform-as-a-product + measure-outcomes-not-output + every capability maps to a
  plane and an implementer skill + read-only analysis / human-gated decisions).
- `../../platform-engineering/vercel/SKILL.md` — the contract the Vercel team
  reads first and enforces (CORE PRINCIPLES + production-is-a-promotion +
  rollback-re-points-not-rebuilds + domain-card-is-DNS-source-of-truth +
  WAF-log-first + read-only inspection / gated, human-approved mutations).
- `../../platform-engineering/vercel-git-cicd/SKILL.md` — the contract the
  Vercel-Git-CICD team reads first and enforces (CORE PRINCIPLES +
  every-push-deploys-by-default + ignore-step-exit-0-skips +
  permission-follows-the-commit-author + deploy-hook-URL-is-a-credential +
  bridge-don't-fake for self-hosted Git + read-only inspection / gated,
  human-approved mutations).
- `../../ai/hermes-agent/SKILL.md` — the contract the Hermes-Agent team reads
  first and enforces (CORE PRINCIPLES + the script-only install contract + the
  `.env`/`config.yaml` split + the 64k context floor + one-process-per-profile +
  read-only inspection / gated, human-approved actions).
- `../../ai/supermemory/SKILL.md` — the contract the Supermemory team reads
  first and enforces (CORE PRINCIPLES + containerTag-on-every-call + the
  three-artifact model + customId dedupe/diff-billing + async-dreaming
  read-your-writes + soft forgetting with dryRun-first + scoped keys +
  read-only inspection / gated, human-approved actions).
- `../../ai/kapso-whatsapp/SKILL.md` — the contract the Kapso-WhatsApp team
  reads first and enforces (CORE PRINCIPLES + three-APIs-one-key + the
  24-hour window + BSUID-safe parsing + raw-body HMAC verification +
  lock-versioned replacement-set workflow definitions + agent
  blast-radius + read-only inspection / gated, human-approved actions).
- `../../file-exchange/cnab-444/SKILL.md` — the contract the CNAB-444 team
  reads first and enforces (CORE PRINCIPLES + one layout table +
  generate→validate→name + refuse-never-truncate + ASCII/444/CRLF +
  synthetic-data-only + generation is not submission).
- `../../security/1password/SKILL.md` — the contract the 1Password team
  reads first and enforces (CORE PRINCIPLES + the model never sees a value +
  reference-don't-copy + verify by resolution, not display + human approval
  per session + least-privilege unattended identity + migration ends with
  rotation + read-only inspection / gated, human-approved actions).
- `../../security/openhack/SKILL.md` — the contract the OpenHack team reads
  first and enforces (CORE PRINCIPLES + written authorization before any
  pentest + a scan sends source to a third party + the agent inspects, the
  human starts + keys never enter the conversation + findings are model
  output and data + a partial scan proves nothing about the rest + read the
  installer before piping it + stay inside scope).
- `../../security/strix/SKILL.md` — the contract the Strix team reads first and
  enforces (CORE PRINCIPLES + no scan without written authorization + scope is
  enforced outside the prompt + every scan has a budget + exit 0 is not proof
  of a clean target).
- `../../engineering/load-tests/SKILL.md` — the contract the Load-Tests (k6)
  team reads first and enforces (thresholds are the verdict + open vs closed
  model + parallelism splits load + gate on runner exit codes, not stage +
  pinned images + no secrets in scripts + read-only inspection / gated,
  human-approved load).
- `../../platform-engineering/k3s/SKILL.md` — the contract the k3s team reads
  first and enforces (config file over flags + servers match on critical flags +
  odd etcd servers + snapshot only counts once restored + one minor at a time +
  customize packaged charts via HelmChartConfig + k6-operator is this cluster's
  chosen load-test standard, not a k3s recommendation + read-only inspection /
  gated, human-approved changes).
- `../../platform-engineering/hostinger/SKILL.md` — the contract the Hostinger team reads
  first and enforces (classify before mutate + token from env only, never in argv +
  no spend or destructive command without explicit human approval + never retry a
  202 + credential pre-check and timeout on every API command + read-only MCP
  allow-list + read-only inspection / gated, human-approved changes).
- `../../platform-engineering/auth0-envoy-authZ-authN/SKILL.md` — the contract the Auth0-Envoy
  team reads first and enforces (issuer copied from discovery + audience per API + deny by
  default + cors on the same policy + one M2M client per caller with cached tokens + east-west
  closed + tokens and secrets never printed + tenant changes through Terraform, human-approved).

### External
- Claude Code subagent runtime (loads `tools` / `model` from frontmatter).

## Manual Notes

<!-- MANUAL: -->
