<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-13 | DEEPINIT: 2026-12-13 -->

# k3s

**Parent context:** `../AGENTS.md`

## Purpose

Skill for **installing, operating and hardening K3s**, the lightweight CNCF-conformant Kubernetes distribution. It covers the full loop: requirements and install (`get.k3s.io`, `INSTALL_K3S_*` pinning, `/etc/rancher/k3s/config.yaml` + `config.yaml.d`, tokens, `registries.yaml`, Spegel, air-gap, server roles, uninstall), HA and datastore (SQLite vs embedded etcd vs external DB, fixed registration address + `--tls-san`, must-match server flags, etcd snapshots to disk or S3, `--cluster-reset` restore), networking and bundled add-ons (CIDRs, flannel backends, dual-stack, CoreDNS, Traefik via `HelmChartConfig`, ServiceLB, the embedded NetworkPolicy controller, the Helm controller, local-path storage), upgrades and security (channels, `system-upgrade-controller` Plans, rollback, secrets encryption, certificate and token rotation, CIS hardening), troubleshooting, and the k3s-side prerequisites for k6-operator performance tests. Versions pinned: K3s `v1.37.3+k3s1`, k6-operator 1.8.0, Helm chart 4.8.0 (last verified 2026-12-13). k6-operator is this cluster's chosen load-test standard; the k3s docs do not mention k6, and k6 itself (scripts, `TestRun`, results, CI) belongs to `engineering/load-tests`.

## Key Files

| File | Description |
|------|-------------|
| `SKILL.md` | The skill: CORE PRINCIPLES, Phases A-F (install, HA + datastore, networking, upgrade + security, load-test platform, troubleshooting), MCP surface, tools, anti-patterns and the pre-done checklist |

## Subdirectories

| Directory | Purpose |
|-----------|---------|
| `templates/` | Nine copy-ready manifests: `config-server-init.yaml`, `config-server-join.yaml`, `config-agent.yaml`, `registries.yaml`, `traefik-helmchartconfig.yaml`, `k6-operator-helmchart.yaml`, `k6-runner-networkpolicy.yaml`, `k6-testrun-smoke.yaml`, `system-upgrade-plans.yaml` (see `templates/AGENTS.md`) |
| `tools/` | Read-only preflight, doctor, guard CLI, MCP server and self-test (see `tools/AGENTS.md`) |

## For AI Agents

### Working In This Directory

- Read `SKILL.md` before acting; check `k3s --version` on the nodes and the pinned versions in the frontmatter first.
- **Changes are gated.** Never run the installer, restart k3s, apply a manifest, drop a file into `/var/lib/rancher/k3s/server/manifests/`, run `--cluster-reset`, rotate keys or certificates, or upgrade without explicit human approval of the exact command.
- Every fact in `SKILL.md` must trace to the k3s docs (`docs.k3s.io`). Do not invent flags, `--disable` values, CRD fields, versions or URLs; when sources disagree, record the conflict.
- Never claim the k3s docs recommend k6 or k6-operator. Frame it as this cluster's chosen standard; cite `k3s-io/k3s` discussion #10482 for "tools that work on other distros should work on K3s".
- The embedded NetworkPolicy controller is not default-deny: the `:6565` controller-to-runner rule matters only once a default-deny policy is applied.
- Keep the traps intact when editing: re-running the installer without the original options loses them; critical server flags must match on all servers; restore onto a new host needs the original `--token`; the Traefik chart v40 key is `service.spec.type`.
- Tool names and exit codes in `SKILL.md` must match `tools/`; change both together.
- Tables: escape `|` inside cells as `\|`. Keep code fences balanced.

### Testing Requirements

```bash
./scripts/validate-skills.sh                                              # from the repo root; 0 = pass
yq --front-matter=extract '.description | type' platform-engineering/k3s/SKILL.md   # must print !!str
bash platform-engineering/k3s/tools/k3s-selftest.sh
bash -n platform-engineering/k3s/tools/*.sh
python3 -m py_compile platform-engineering/k3s/tools/*.py
# templates: dry-run when a cluster is available, otherwise YAML parse only
kubectl apply --dry-run=server -f platform-engineering/k3s/templates/k6-runner-networkpolicy.yaml
yq '.' platform-engineering/k3s/templates/*.yaml > /dev/null
```

### Common Patterns

- Phase owners: A `k3s-installer`, B `k3s-ha-datastore-operator`, C `k3s-networking-engineer`, D `k3s-upgrade-security-operator`, E `k3s-loadtest-platform`, F `k3s-troubleshooter`.
- Config lives in `/etc/rancher/k3s/config.yaml` (and `config.yaml.d/`), never only in installer flags.
- Packaged charts (Traefik) are customized with a `HelmChartConfig`; your own charts (k6-operator) are `HelmChart` files with `valuesContent`.
- Servers one at a time, then agents; one minor version at a time; snapshot first.
- Verification is `tools/k3s-doctor.sh` exit code (0 ok, 2 kubectl missing, 3 API unreachable, 4 nodes NotReady, 5 component unhealthy, 6 incomplete (checks could not run), 64 usage).

## Companion Subagents

Defined in `../../.claude/agents/`:

| Agent | Phase |
|-------|-------|
| `k3s-installer` | A - requirements, install, config file, tokens, registries, uninstall |
| `k3s-ha-datastore-operator` | B - datastore choice, HA topology, snapshots, restore |
| `k3s-networking-engineer` | C - CIDRs, flannel, Traefik, CoreDNS, ServiceLB, Helm controller, storage |
| `k3s-upgrade-security-operator` | D - upgrades, rollback, secrets encryption, certificates, CIS hardening |
| `k3s-loadtest-platform` | E - k3s side of k6-operator performance tests; hands TestRun work to the k6 agents |
| `k3s-troubleshooter` | F - logs, join failures, known issues, doctor triage |

## Dependencies

### Internal

- `../../scripts/validate-skills.sh` - frontmatter / fence / metadata checks.
- `../../README.md` - skill table entry and badge.
- `../../.claude/agents/k3s-*.md` - the six companion agents (see `../../.claude/agents/AGENTS.md`).
- Sibling skills: `../../engineering/load-tests` (k6 scripts, `TestRun`, results, CI), `../../operations/kubernetes-operations`, `../../security/kubernetes-security`, `../../networking/kubernetes-networking`, `../helm-chart-packages`.

### External

- `k3s` `v1.37.3+k3s1`, `kubectl`, `python3` (stdlib only); optionally `helm` and `yq`.
- A Linux host per node (systemd or openrc); Kubernetes cluster for the doctor and template dry-runs.
- k6-operator 1.8.0 (Helm chart `grafana/k6-operator` 4.8.0) installed through the k3s Helm controller.
- Optional MCP server: `k3s-guard` (`tools/k3s_mcp_server.py`, read-only).

## Manual Notes

<!-- MANUAL: -->
