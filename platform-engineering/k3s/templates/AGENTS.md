<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-13 | DEEPINIT: 2026-12-13 -->

# templates

**Parent context:** `../AGENTS.md`

## Purpose

Copy-ready manifests and config files that the k3s `SKILL.md` phases point at. Every file is a starting point a human reviews and edits. Nothing in this directory is applied automatically, and none of the files hold real credentials.

## Key Files

| File | Description |
|------|-------------|
| `config-server-init.yaml` | `/etc/rancher/k3s/config.yaml` for the first server, starting embedded etcd (`cluster-init: true`) (Phase A/B) |
| `config-server-join.yaml` | Config for the second and later servers, with a comment listing the flags that must match on every server (check with `k3s_guard.py diff-server-flags`) |
| `config-agent.yaml` | Agent (worker) config that joins through the fixed registration address |
| `registries.yaml` | `/etc/rancher/k3s/registries.yaml` mirrors, rewrites and auth placeholders. It must be on every node, and k3s must be restarted after a change |
| `traefik-helmchartconfig.yaml` | `HelmChartConfig` override for the packaged Traefik. Copy it into the manifests directory on every server (Phase C) |
| `k6-operator-helmchart.yaml` | `HelmChart` for k6-operator chart 4.8.0, dropped into `/var/lib/rancher/k3s/server/manifests`. This is the cluster standard; the k3s docs do not mention it (see k3s discussion #10482) (Phase E) |
| `k6-runner-networkpolicy.yaml` | Allows controller → runner TCP 6565. k3s is not default-deny, but its NetworkPolicy controller enforces any default-deny policy you add |
| `k6-testrun-smoke.yaml` | Smoke `TestRun` with 2 runners scheduled off server nodes. Applying it needs human approval |
| `system-upgrade-plans.yaml` | system-upgrade-controller `Plan`s: servers first, then agents, pinned to v1.37.3+k3s1 (Phase D) |

## For AI Agents

### Working In This Directory
- Keep the version pins (`v1.37.3+k3s1`, chart `4.8.0`) in step with the `SKILL.md` metadata, and update them together.
- Never put real tokens, passwords or registry credentials here. Use obvious placeholders.
- Every key must trace to a `docs.k3s.io` page cited in the `SKILL.md` References. Do not invent config keys.
- Do not add a `SKILL.md` here: the validator and the README badge count every `SKILL.md`.
- `k3s_guard.py render-k6-helmchart` and `render-upgrade-plans` print equivalent YAML. Keep the templates and the renderers consistent.

### Testing Requirements
- `yq '.' platform-engineering/k3s/templates/*.yaml >/dev/null` (all files parse).
- `python3 ../tools/k3s_guard.py lint-config <file>` on the config files, and `lint-registries` on `registries.yaml`.
- `bash ../tools/k3s-selftest.sh` and `./scripts/validate-skills.sh` from the repo root.
- With a live cluster, use `kubectl apply --dry-run=server -f <file>` for the Kubernetes objects. Never apply them for real without approval.

## Dependencies

### Internal
- `../SKILL.md` (phases that reference each template), `../tools/k3s_guard.py` (lint and render), and the `.claude/agents/k3s-*` agents.
- `engineering/load-tests` and the `k6-*` agents own TestRun and script design beyond the smoke example.

### External
- K3s v1.37.3+k3s1, grafana/k6-operator chart 4.8.0, system-upgrade-controller.

## Manual Notes

<!-- MANUAL: -->
