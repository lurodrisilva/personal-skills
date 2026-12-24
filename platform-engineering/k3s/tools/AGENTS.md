<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-12-13 | Updated: 2026-12-13 | DEEPINIT: 2026-12-13 -->

# tools

**Parent context:** `../AGENTS.md`

## Purpose
The executable half of the `k3s` skill: a read-only host preflight for a would-be K3s node, a
read-only cluster doctor, a stdlib Python library and CLI that lints `config.yaml` /
`registries.yaml`, compares the critical server flags that must match across servers, renders
the k6-operator `HelmChart` and the `system-upgrade-controller` Plans for review, and prints the
required inbound ports; an MCP stdio server that exposes the same functions to an agent; and an
offline self-test. Together they let an agent **check, review and render** without ever
installing, restarting, applying or upgrading anything. Those are always separate,
human-approved actions.

## Key Files
| File | Surfaces |
|------|----------|
| `k3s-preflight.sh` | Host check against https://docs.k3s.io/installation/requirements and https://docs.k3s.io/known-issues. `--role server\|agent [--ha etcd\|external\|none] [--flannel vxlan\|wireguard-native\|host-gw\|none]`: OS (non-Linux = `FAIL not a Linux host`) and arch, CPU/RAM vs role minimum (server 2 CPU / 2 GB, agent 1 CPU / 512 MB), required inbound ports already bound (`ss` / `netstat` listing, else per-port `lsof`; a tool error is `WARN cannot check`, never `PASS`), swap, cgroup v2 / memory controller, firewalld / ufw active, nm-cloud-setup enabled, SELinux mode, iptables 1.8.0-1.8.4 (k3s#3117, `--prefer-bundled-bin`), existing K3s install. One `PASS`/`WARN`/`FAIL`/`INFO` line per check. Exit `0` no FAIL / `1` any FAIL / `64` usage |
| `k3s-doctor.sh` | Cluster health via `kubectl get` only (honours `KUBECONFIG`, `--context NAME`): nodes Ready, version skew (agent kubelet never newer than the oldest server; control-plane and etcd-only nodes count as servers), packaged components in `kube-system` (coredns, local-path-provisioner, metrics-server, traefik, svclb; absent ones are reported `disabled or missing`, not a failure), `HelmChart` CRs and `helm-install-*` jobs with condition `Failed=True` (jobs still in backoff are not failures), `ETCDSnapshotFile` count (when the CRD exists), k6-operator namespace `k6-operator-system` + CRD `testruns.k6.io` (informational). A check that fails (Forbidden, timeout) prints `UNKNOWN (check failed: <first stderr line>)`, never healthy/absent. Never reads Secrets. Exit `0` ok / `2` kubectl missing / `3` API unreachable / `4` nodes NotReady / `5` component unhealthy / `6` incomplete (no problem found but some checks could not run) / `64` usage |
| `k3s_guard.py` | Library + CLI, global `--json`. `lint-config FILE...` (unknown-looking keys vs a server/agent flag allowlist, literal `token` / `agent-token` → use `token-file`, `key+:` append semantics noted, `cluster-init` + `server` together → ERROR, world-readable `write-kubeconfig-mode`, `disable` values vs `coredns`, `servicelb`, `traefik`, `local-storage`, `metrics-server`, `runtimes`, `gateway-api-crd`); `lint-registries FILE` (`mirrors` / `configs` schema, endpoints must be http(s) URLs and are printed as `scheme://host[:port]/path` only — userinfo in a URL is a WARN, value not shown, plaintext `auth` password, `insecure_skip_verify: true`); `diff-server-flags FILE FILE...` (must-match flags incl. `token`, see below; secrets redacted; a `token-file` / `agent-token-file` on any server is INFO "cannot compare (file reference)"); `render-k6-helmchart [--chart-version 4.8.0] [--namespace k6-operator-system]`; `render-upgrade-plans --version vX.Y.Z+k3sN [--concurrency N]`; `ports --role server\|agent [--ha ...] [--flannel ...]`. Exit `0` clean / `1` ERROR findings or mismatch / `2` bad input (missing or unparsable file, invalid value) / `64` usage. PyYAML when importable, otherwise a built-in subset parser (`K3S_GUARD_NO_PYYAML=1` forces it; it rejects `a: b: c` and unterminated quotes like PyYAML). Parse errors report `line N, column M` only, never the line text |
| `k3s_mcp_server.py` | MCP stdio server `k3s-guard`: `k3s_lint_config`, `k3s_lint_registries`, `k3s_diff_server_flags`, `k3s_render_k6_helmchart`, `k3s_render_upgrade_plans`, `k3s_ports`. All tools annotated `readOnlyHint`. `K3S_GUARD_ROOT` (default: working directory) confines file arguments to one tree; a set-but-missing root makes the server exit `2` at startup. Only `.yaml` / `.yml` files up to 1 MiB are read, and error texts never include the absolute root. **Always set `K3S_GUARD_ROOT`** to the directory holding the configs: the cwd default exposes every YAML file under wherever the client launched the server. Never shells out |
| `k3s-selftest.sh` | Offline self-test with throw-away fixtures: `bash -n` + `py_compile`, every guard subcommand and exit code under both YAML backends, secret non-disclosure, render outputs parsed as YAML (yq or PyYAML), an MCP round-trip (initialize, tools/list, tools/call, root confinement, each error code), preflight argument handling and non-Linux degradation, doctor scenarios against a stub `kubectl` (healthy, NotReady, skew, etcd-only server, helm job failed vs in backoff, Forbidden → exit 6, unreachable). Run it with any bash: scripts are invoked via `"$BASH"`. No cluster, network or `k3s` binary needed |

Must-match server flags used by `diff-server-flags` (https://docs.k3s.io/cli/server, "critical
configuration" flags, plus https://docs.k3s.io/datastore/ha-embedded): `agent-token`,
`cluster-cidr`, `cluster-dns`, `cluster-domain`, `disable-cloud-controller`,
`disable-helm-controller`, `disable-kube-proxy`, `disable-network-policy`, `disable=servicelb`,
`egress-selector-mode`, `embedded-registry`, `flannel-backend`, `flannel-external-ip`,
`flannel-ipv6-masq`, `secrets-encryption`, `secrets-encryption-provider`, `service-cidr`.
An absent key is compared as its documented default. Other `disable` differences are WARN.

## For AI Agents

### Working In This Directory
- **Read-only is a hard invariant.** No tool may install, restart, apply, patch, delete, drain,
  `exec`, read Secrets, use `sudo` or write outside a temp dir. The doctor uses `kubectl get`
  only; the preflight reads `/proc`, `/sys`, `/etc` and runs version / status queries.
- No MCP tool runs a process. Rendered manifests go to stdout for human review and apply.
- Arguments are data: the MCP server rejects values with a leading `-` or control characters,
  file paths outside `K3S_GUARD_ROOT`, non-`.yaml`/`.yml` files and files over 1 MiB.
- Never print secret values: tokens, `agent-token` and registry passwords are reported by key
  only or as `<redacted>`. YAML parse errors give a position, never the offending line; registry
  endpoint URLs are printed without userinfo.
- Python is stdlib only (PyYAML optional), Python 3.9+ with `from __future__ import annotations`.
  Shell scripts use `set -euo pipefail` and keep the read-only header comment.
- Every flag, `--disable` value, port and CRD must trace to `docs.k3s.io` (cited in the
  References section of `../SKILL.md`). Do not add invented keys to the allowlists.
- Exit codes are part of the contract with `../SKILL.md` and `../AGENTS.md`; change them together.

### Testing Requirements
```bash
bash platform-engineering/k3s/tools/k3s-selftest.sh      # must end with "failed: 0"
bash -n platform-engineering/k3s/tools/*.sh
python3 -m py_compile platform-engineering/k3s/tools/*.py
bash platform-engineering/k3s/tools/k3s-preflight.sh --role server; echo $?   # 1 on macOS (not a Linux host)
bash platform-engineering/k3s/tools/k3s-doctor.sh; echo $?                    # 3 when no cluster is reachable
```

### Common Patterns
- `k3s_guard.py --json <subcommand>` prints exactly one JSON object; without `--json` it prints
  human-readable findings (`ERROR` / `WARN` / `INFO`) or the rendered YAML.
- MCP tool failures (bad input, path outside root) come back as `isError: true` results; protocol
  errors use JSON-RPC codes `-32700`, `-32600`, `-32601`, `-32602`, `-32603`.
- Agent ownership: `k3s-installer` (preflight, `lint-config`, `lint-registries`, `ports`),
  `k3s-ha-datastore-operator` (`diff-server-flags`), `k3s-upgrade-security-operator`
  (`render-upgrade-plans`), `k3s-loadtest-platform` (`render-k6-helmchart`),
  `k3s-troubleshooter` (doctor).

## Dependencies

### External
- `bash`, `python3` (3.9+); optional `PyYAML`, `yq`.
- `kubectl` and a reachable cluster for `k3s-doctor.sh` only.
- Linux host (`ss` / `lsof` / `netstat`, `systemctl`, `getenforce`, `iptables` when present) for a
  meaningful preflight.
- MCP registration:
  `claude mcp add --scope user -e K3S_GUARD_ROOT=/ABSOLUTE/PATH/TO/CONFIGS k3s-guard -- python3 /ABSOLUTE/PATH/platform-engineering/k3s/tools/k3s_mcp_server.py`

## Manual Notes

<!-- MANUAL: -->
