---
name: k3s
description: >-
  MUST USE when installing, configuring, operating, upgrading, securing,
  troubleshooting or load-testing a **K3s** cluster (the lightweight,
  CNCF-conformant Kubernetes distribution from k3s-io), and when running
  performance tests on K3s with **Grafana k6-operator** (this cluster's chosen
  load-test standard). Triggers: "k3s", "K3s", "k3s cluster", "k3s server",
  "k3s agent", "get.k3s.io", "INSTALL_K3S_VERSION", "INSTALL_K3S_CHANNEL",
  "INSTALL_K3S_EXEC", "K3S_URL", "K3S_TOKEN", "node-token", "k3s token
  rotate", "--cluster-init", "embedded etcd", "kine", "external datastore",
  "--datastore-endpoint", "k3s HA", "fixed registration address", "tls-san",
  "critical configuration value mismatch", "k3s etcd-snapshot",
  "--cluster-reset", "cluster-reset-restore-path", "ETCDSnapshotFile",
  "k3s-killall.sh", "k3s-uninstall.sh", "k3s-agent-uninstall.sh", "flannel",
  "--flannel-backend", "wireguard-native", "host-gw", "klipper-lb",
  "ServiceLB", "svccontroller.k3s.cattle.io", "Traefik HelmChartConfig",
  "helm.cattle.io/v1", "HelmChart", "HelmChartConfig", "helm-controller",
  "auto-deploying manifests", "local-path", "local-path-provisioner",
  "metrics-server on k3s", "Spegel", "--embedded-registry", "registries.yaml",
  "k3s air-gap", "k3s-airgap-images", "system-upgrade-controller",
  "upgrade.cattle.io/v1", "kind: Plan", "rancher/k3s-upgrade",
  "k3s secrets-encrypt", "k3s certificate rotate", "rotate-ca",
  "k3s CIS hardening", "protect-kernel-defaults", "k3s check-config",
  "KINE_SCHEMA_MIGRATION", "k6-operator on k3s", "TestRun on k3s",
  "instalar k3s", "cluster k3s", "configurar k3s", "alta disponibilidade
  k3s", "atualizar k3s", "backup do etcd k3s", "restaurar snapshot k3s",
  "teste de desempenho no k3s", "teste de carga k3s", "teste de performance
  no k3s". File patterns: `/etc/rancher/k3s/config.yaml`,
  `/etc/rancher/k3s/config.yaml.d/*.yaml`, `/etc/rancher/k3s/registries.yaml`,
  `/var/lib/rancher/k3s/server/manifests/*.yaml`, any manifest with `kind:
  HelmChart`, `kind: HelmChartConfig` or `kind: Plan`. Ships six companion
  agents, a read-only toolkit (`k3s-preflight.sh`, `k3s-doctor.sh`,
  `k3s_guard.py`, `k3s-selftest.sh`) and a read-only MCP server
  (`k3s-guard`).
license: BSD-3-Clause
compatibility: opencode
metadata:
  domain: platform-engineering
  pattern: lightweight-kubernetes-operations
  platform: k3s
  tools: k3s, kubectl, crictl, ctr, helm, system-upgrade-controller, k6-operator, k3s-guard
  k3s_version: "v1.37.3+k3s1"
  k6_operator_version: "1.8.0"
  k6_operator_chart_version: "4.8.0"
  last_verified: "2026-12-13"
---

# K3s: install, operate, upgrade, secure and load-test

K3s is a single-binary, CNCF-conformant Kubernetes distribution. A **server** (`k3s server`) runs the API server, scheduler, controller-manager, cloud-controller-manager and the datastore, plus the agent components. An **agent** (`k3s agent`) runs containerd, flannel, the kube-router NetworkPolicy controller, kubelet and kube-proxy. This skill covers the whole lifecycle as six phases, each owned by an agent: **install and join → HA datastore and backups → networking and add-ons → upgrades and security → load-test platform (k6-operator) → troubleshooting**. Every command, flag, path, port, default and version comes from the K3s docs (docs.k3s.io), the K3s source and channel server, or the Grafana k6-operator docs and releases listed in [References](#references). Where two doc pages disagree, the conflict is stated next to the command.

Neighbours: k6 scripting, thresholds, TestRun depth, results and CI → `engineering/load-tests`; generic cluster Day-2 (workloads, autoscaling, storage) → `operations/kubernetes-operations`; RBAC, admission, supply chain, zero-trust policy → `security/kubernetes-security`; Calico as a replacement CNI → `networking/kubernetes-networking`; chart packaging → `platform-engineering/helm-chart-packages`; letting an AI agent touch the cluster (MCP tool-belt, blast radius) → `operations/agentic-k8s-ops`.

***

## CORE PRINCIPLES (non-negotiable)

1. **Inspect freely; mutate only with approval.** Reading (`kubectl get`, `k3s check-config`, `k3s certificate check`, `k3s etcd-snapshot ls`, `journalctl`, the toolkit in `tools/`) is always fine. Every install, config write, service restart, upgrade, restore, `--cluster-reset`, token or CA rotation, uninstall and `kubectl apply` is a **gated, human-approved action**: state what changes, on which nodes, in which order, and the rollback, then wait for a "yes".
2. **`config.yaml` is the source of truth, not installer arguments.** Re-running the install script without the original env vars and arguments drops them. Put durable settings in `/etc/rancher/k3s/config.yaml` (and `config.yaml.d/*.yaml`), lint them with `k3s_guard.py lint-config`, and keep them in Git.
3. **Pin the version.** Install and upgrade with `INSTALL_K3S_VERSION=v1.37.3+k3s1` (or a deliberate `INSTALL_K3S_CHANNEL`), and pin `version:` in system-upgrade-controller Plans. Agents must never run a newer K3s than the servers; never skip a minor version.
4. **The server token is the cluster.** `/var/lib/rancher/k3s/server/token` is cluster-admin equivalent and the passphrase that decrypts the bootstrap data (CA keys) in every snapshot. Back it up with every snapshot, store both like secrets, and never paste it into chat, tickets or Git.
5. **HA means an odd number of embedded-etcd servers (3, 5) behind a fixed registration address**, or 2+ servers on an external SQL datastore. Servers must agree on the must-match flags (§B.3); check with `k3s_guard.py diff-server-flags` before any server joins.
6. **No backup, no change.** Take `k3s etcd-snapshot save` (or a datastore dump) before upgrades, restores, CA or encryption-key rotation. A minor-version rollback is impossible without restoring the datastore.
7. **Customise packaged components, never edit them.** K3s rewrites `/var/lib/rancher/k3s/server/manifests/traefik.yaml` and the other packaged manifests at startup. Use a `HelmChartConfig`, or `--disable` the component and bring your own.
8. **Load tests use k6-operator, and runners stay off the servers.** k6-operator is this cluster's chosen standard (not a K3s recommendation). Runner pods are CPU-heavy: keep them on agents with affinity or a nodeSelector, or the load generator competes with the control plane and skews both the test and the cluster. Every TestRun starts real load and needs approval for target, peak, duration and window.
9. **Default-allow is the K3s network default.** The embedded NetworkPolicy controller enforces any policy you create, but there are none out of the box. If you add default-deny, you must also allow DNS, metrics-server, Traefik and the k6-operator → runner :6565 path.
10. **Read-only MCP by default.** The `k3s-guard` MCP server never touches the cluster. Generic Kubernetes MCP servers run in their read-only mode unless a human widens the blast radius on purpose.

***

## Scope and version gate (do this before any phase)

```bash
k3s --version                                  # expect v1.37.3+k3s1 (stable channel on 2026-12-13)
kubectl version                                # server version must be >= every agent's kubelet
kubectl get nodes -o wide                      # roles, versions, internal/external IPs
kubectl get helmcharts,helmchartconfigs -A     # helm.cattle.io/v1 objects
kubectl get etcdsnapshotfile                   # embedded etcd only; empty on SQLite / external DB
kubectl get crd testruns.k6.io                 # k6-operator installed?
bash platform-engineering/k3s/tools/k3s-doctor.sh   # full read-only health check (exit codes in §Tools)
```

| Component | Pinned / default | Source |
|---|---|---|
| K3s | **v1.37.3+k3s1** (stable = latest on 2026-12-13) | update.k3s.io channels |
| Channels | `stable` (default), `latest`, `testing`, per-minor e.g. `v1.36` | docs: env variables, manual upgrades |
| Datastore | SQLite (single server), embedded etcd (`--cluster-init`), or Kine: etcd 3.5.21, MySQL 8.0 / 8.4, MariaDB 10.11 / 11.4, PostgreSQL 15.12 / 16.7 / 17.3 | docs: datastore |
| k6-operator | **v1.8.0**, chart `grafana/k6-operator` **4.8.0** | k6-operator release, Grafana Helm index |
| k6 runner image | `grafana/k6:2.4.0` (same pin as `engineering/load-tests`) | load-tests skill |
| Data dir | `/var/lib/rancher/k3s` (non-root `${HOME}/.rancher/k3s`) | docs: cli/server |
| Config | `/etc/rancher/k3s/config.yaml` + `config.yaml.d/*.yaml` | docs: configuration |
| Kubeconfig | `/etc/rancher/k3s/k3s.yaml`, mode 600, points at `https://127.0.0.1:6443` | docs: cli/server |
| Pod / Service CIDR | `10.42.0.0/16` / `10.43.0.0/16`; cluster DNS `10.43.0.10`; domain `cluster.local` | docs: cli/server |
| NodePort range | `30000-32767` | docs: cli/server |

What this skill does **not** cover: k6 script authoring, thresholds and results (→ `engineering/load-tests`); Calico design (→ `networking/kubernetes-networking`); workload-level troubleshooting (→ `operations/kubernetes-operations`); RKE2 or Rancher-provisioned clusters (Rancher manages SUC and Plans itself on imported clusters).

***

## Capability map

| Phase | Question it answers | Owner agent | Tools |
|---|---|---|---|
| A. Install and join | Is the host ready, and how does a node join safely? | `k3s-installer` | `k3s-preflight.sh`, `k3s_guard.py lint-config` / `lint-registries` / `ports` |
| B. HA datastore and backups | Which datastore, how many servers, how do we back up and restore? | `k3s-ha-datastore-operator` | `k3s_guard.py diff-server-flags`, `k3s etcd-snapshot` |
| C. Networking and add-ons | Which CNI, CIDRs, ingress, LB, storage and Helm charts? | `k3s-networking-engineer` | `k3s_guard.py ports`, HelmChart / HelmChartConfig |
| D. Upgrades and security | How do we upgrade, roll back, rotate and harden? | `k3s-upgrade-security-operator` | `k3s_guard.py render-upgrade-plans`, `k3s certificate`, `k3s secrets-encrypt` |
| E. Load-test platform | How does k6-operator run on this cluster without hurting it? | `k3s-loadtest-platform` | `k3s_guard.py render-k6-helmchart`, templates, metrics-server |
| F. Troubleshooting | Why is a node, component or add-on unhealthy? | `k3s-troubleshooter` | `k3s-doctor.sh`, `journalctl`, `k3s check-config`, `crictl` |

***

## Phase A — Install and join (`k3s-installer`)

### A.1 Host requirements

| Item | Requirement | Source |
|---|---|---|
| Architecture | x86_64, armhf, arm64 | requirements |
| Server minimum | 2 CPU, 2 GB RAM | requirements |
| Agent minimum | 1 CPU, 512 MB RAM | requirements |
| Disk | SSD recommended; etcd is write-intensive (avoid SD / eMMC on Raspberry Pi) | requirements |
| Hostnames | Unique per node; otherwise `--with-node-id` or `--node-name` / `K3S_NODE_NAME` | quick-start, architecture |

Server sizing for embedded etcd (requirements page): 2 CPU / 4 GB → 0–350 agents; 4 / 8 → 351–900; 8 / 16 → 901–1800; 16+ / 32 → 1800+. Join agents in batches of 50 or fewer. Large clusters may need a larger `--cluster-cidr`.

OS preparation the docs call out:

```bash
# firewalld: either disable it ...
systemctl disable firewalld --now
# ... or open the API port and trust the pod / service networks
firewall-cmd --permanent --add-port=6443/tcp
firewall-cmd --permanent --zone=trusted --add-source=10.42.0.0/16
firewall-cmd --permanent --zone=trusted --add-source=10.43.0.0/16
firewall-cmd --reload

# ufw: either disable it ...
ufw disable
# ... or
ufw allow 6443/tcp
ufw allow from 10.42.0.0/16 to any
ufw allow from 10.43.0.0/16 to any

# RHEL 10
sudo dnf install -y kernel-modules-extra
# RHEL < 8.4 with nm-cloud-setup enabled: disable it, then reboot
systemctl disable nm-cloud-setup.service nm-cloud-setup.timer
```

Raspberry Pi OS: append `cgroup_memory=1 cgroup_enable=memory` to `/boot/firmware/cmdline.txt` and reboot. On SELinux hosts the installer adds the `k3s-selinux` RPM (`INSTALL_K3S_SKIP_SELINUX_RPM=true` skips it, `INSTALL_K3S_SELINUX_WARN=true` warns instead of failing). Run the read-only preflight on every host first:

```bash
sudo bash platform-engineering/k3s/tools/k3s-preflight.sh   # OS, arch, CPU/RAM, ports, swap, cgroups,
                                                           # firewalld/ufw, nm-cloud-setup, SELinux, iptables version
```

### A.2 Ports

| Protocol | Port | Source → Destination | Purpose |
|---|---|---|---|
| TCP | 2379–2380 | servers ↔ servers | embedded etcd (HA only) |
| TCP | 6443 | agents → servers | supervisor and Kubernetes API |
| UDP | 8472 | all ↔ all | flannel VXLAN |
| TCP | 10250 | all ↔ all | kubelet metrics (metrics-server) |
| UDP | 51820 / 51821 | all ↔ all | flannel `wireguard-native` IPv4 / IPv6 |
| TCP | 5001 | all ↔ all | Spegel embedded registry (also needs 6443) |

Local-only ports (bound to loopback or used locally; don't put other workloads on them, and don't expose them): 2381, 2382, 6444, 10010, 10248, 10249, 10256, 10257, 10258, 10259. **Never expose UDP 8472 publicly**; keep it between node IPs only. Render the exact list per node role:

```bash
python3 platform-engineering/k3s/tools/k3s_guard.py ports --role server --ha etcd --flannel vxlan
python3 platform-engineering/k3s/tools/k3s_guard.py ports --role agent --flannel wireguard-native
```

### A.3 Install script, channels and versions

```bash
# quick start (single server, SQLite) — the stable channel
curl -sfL https://get.k3s.io | sh -

# pinned (recommended)
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION=v1.37.3+k3s1 sh -

# channel instead of version
curl -sfL https://get.k3s.io | INSTALL_K3S_CHANNEL=latest sh -
```

The installer puts `kubectl`, `crictl`, `ctr`, `k3s-killall.sh` and `k3s-uninstall.sh` (or `k3s-agent-uninstall.sh`) in `/usr/local/bin`, and writes the systemd unit (or openrc script). Useful installer variables (env-variables reference):

| Variable | Effect |
|---|---|
| `INSTALL_K3S_VERSION` | Exact version, e.g. `v1.37.3+k3s1` |
| `INSTALL_K3S_CHANNEL` | `stable` (default), `latest`, `testing`, or a minor such as `v1.36` |
| `INSTALL_K3S_CHANNEL_URL` | Default `https://update.k3s.io/v1-release/channels` |
| `INSTALL_K3S_EXEC` | `server` (default) or `agent` (default when `K3S_URL` is set), plus flags |
| `INSTALL_K3S_SKIP_DOWNLOAD` | Use a pre-placed binary (air-gap) |
| `INSTALL_K3S_SKIP_ENABLE` / `INSTALL_K3S_SKIP_START` | Do not enable / start the service |
| `INSTALL_K3S_SYMLINK` | `skip` or `force` the kubectl / crictl / ctr symlinks |
| `INSTALL_K3S_BIN_DIR` / `INSTALL_K3S_BIN_DIR_READ_ONLY` | Binary directory (default `/usr/local/bin`) |
| `INSTALL_K3S_SYSTEMD_DIR` | Unit directory (default `/etc/systemd/system`) |
| `INSTALL_K3S_NAME` / `INSTALL_K3S_TYPE` | Service name (prefixed `k3s-`) / systemd service type |
| `INSTALL_K3S_SELINUX_WARN` / `INSTALL_K3S_SKIP_SELINUX_RPM` | SELinux RPM behaviour |

`K3S_*` variables (`K3S_URL`, `K3S_TOKEN`, `K3S_AGENT_TOKEN`, `K3S_NODE_NAME`, `K3S_KUBECONFIG_MODE`, `K3S_CONFIG_FILE`, `K3S_DATASTORE_ENDPOINT`) are persisted into the service env file (`/etc/systemd/system/k3s.service.env`; `/etc/default/k3s` or `/etc/sysconfig/k3s` are also read). That file holds secrets: keep it root-only.

### A.4 `config.yaml`

Every `k3s server` / `k3s agent` flag is a key in `/etc/rancher/k3s/config.yaml` (drop the `--`). Rules from the configuration page:

- Files in `/etc/rancher/k3s/config.yaml.d/*.yaml` are loaded alphabetically after `config.yaml`; the last value wins.
- CLI flags override the file; repeatable flags (lists) are appended.
- A key ending in `+` (e.g. `node-label+:`) appends to the earlier value instead of replacing it.
- `K3S_CONFIG_FILE` / `--config` points somewhere else.

```yaml
# /etc/rancher/k3s/config.yaml (minimal single server)
write-kubeconfig-group: k3s-admins   # instead of world-readable mode 644
tls-san:
  - k3s-api.example.internal
node-label:
  - "foo=bar"
```

Lint before writing to the host, and before every restart:

```bash
python3 platform-engineering/k3s/tools/k3s_guard.py lint-config /etc/rancher/k3s/config.yaml /etc/rancher/k3s/config.yaml.d/*.yaml
```

Kubelet drop-ins (v1.32+) go in `/var/lib/rancher/k3s/agent/etc/kubelet.conf.d/`. To use the kubeconfig remotely, copy `/etc/rancher/k3s/k3s.yaml` and rewrite its `server:` field from `https://127.0.0.1:6443` to the fixed registration address (which must be in `tls-san`).

### A.5 Tokens

| Token | Flag / env | File | Use |
|---|---|---|---|
| Server | `--token` / `K3S_TOKEN` (or `--token-file`) | `/var/lib/rancher/k3s/server/token` | Joins servers and agents; cluster-admin equivalent; PBKDF2 passphrase for bootstrap data |
| Agent | `--agent-token` / `K3S_AGENT_TOKEN` (or `--agent-token-file`) | `/var/lib/rancher/k3s/server/agent-token` | Joins agents only; a symlink to the server token when unset; set identically on all servers |
| Bootstrap | `k3s token create` | datastore | kubeadm-style, expiring (`--ttl` default 24h) |

The docs name two paths for "the token": the token and backup pages use `/var/lib/rancher/k3s/server/token`; the quick-start tells agents to read `/var/lib/rancher/k3s/server/node-token`. Use `token` for backups and restores, `node-token` where the quick-start does. Prefer the **secure format** `K10<CA hash>::server:<password>`: the joining node checks the CA hash before trusting the server. The short (password-only) format skips that check and is open to MITM. The first server can only use a short token unless you supply custom CA certificates.

```bash
k3s token list                                   # bootstrap tokens
k3s token create --ttl 2h --description "join batch 3"   # printed once; save it now
k3s token delete <id>
k3s token rotate --new-token "${NEW_K3S_TOKEN}"   # server token; then restart every server and agent
                                                  # that joined with the old one, using the new value
```

Snapshots taken before a rotation still need the **old** token to restore.

### A.6 Joining nodes

```bash
# agent (quick-start form)
curl -sfL https://get.k3s.io | K3S_URL=https://myserver:6443 K3S_TOKEN=mynodetoken sh -

# agent, pinned, token from a secret store, config.yaml from templates/config-agent.yaml
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION=v1.37.3+k3s1 \
  K3S_URL=https://<fixed-registration-address>:6443 K3S_TOKEN="${K3S_TOKEN}" sh -s - agent
```

Agents register through the `--server` URL. The agent process then runs a client-side load balancer on a local port and learns every API server address from the `kubernetes` Service endpoints (`--apiserver-lb-policy` `first` by default, or `weighted-random`). Each agent stores a node password in `/etc/rancher/node/password`; its hash lives in Secret `kube-system/<node-name>.node-password.k3s`. Re-joining under an existing name with a new password fails, so run `kubectl delete node <name>` first, or use `--with-node-id`.

Node labels and taints: `--node-label` is applied at registration and at every start and is never removed automatically; `--node-taint` is applied only at registration. A node cannot self-assign `kubernetes.io` / `k8s.io` labels (including `kubernetes.io/role`): K3s fails to start. Set those with kubectl.

### A.7 Server roles (split etcd / control plane)

```bash
# etcd-only server
curl -fL https://get.k3s.io | sh -s - server --cluster-init \
  --disable-apiserver --disable-controller-manager --disable-scheduler

# control-plane-only server pointing at it
curl -fL https://get.k3s.io | sh -s - server --token <token> --disable-etcd \
  --server https://<etcd-only-node>:6443
```

Agentless servers (`--disable-agent`) are experimental: no kubelet, CNI or Node object, and the etcd controller and SUC cannot manage them. Set `--egress-selector-mode=pod` or `cluster` for webhooks.

### A.8 Private registries and Spegel

`/etc/rancher/k3s/registries.yaml` configures containerd mirrors and credentials. It must be present **on every node**, and each node's K3s service must be restarted after a change. See `templates/registries.yaml`.

- `mirrors.<registry>.endpoint` is tried in order; the default endpoint is tried last unless `--disable-default-registry-endpoint` is set. `rewrite` maps image paths.
- `configs.<host>.auth` (`username` / `password` or `auth`), `configs.<host>.tls` (`ca_file`, `cert_file`, `key_file`, `insecure_skip_verify`).
- The wildcard mirror `"*"` must be quoted; it inherits only TLS settings, never auth.
- Pull failures show up in `/var/lib/rancher/k3s/agent/containerd/containerd.log`.

```bash
python3 platform-engineering/k3s/tools/k3s_guard.py lint-registries /etc/rancher/k3s/registries.yaml
```

**Spegel** (embedded peer-to-peer registry mirror) is off by default. Enable it with `--embedded-registry` on all servers, list the registries to share under `mirrors:` (entries without an endpoint are fine), and open TCP 5001 plus 6443 between nodes. `:latest` tags are not shared, and every node is equally trusted.

### A.9 Air-gap

1. Download `k3s-airgap-images-<arch>.tar.zst` and the `k3s` binary for the pinned release.
2. Place the image tarball in `/var/lib/rancher/k3s/agent/images/` on every node, and the binary in `/usr/local/bin/k3s`.
3. Run `INSTALL_K3S_SKIP_DOWNLOAD=true ./install.sh` (with the usual `INSTALL_K3S_EXEC` / `K3S_URL` / `K3S_TOKEN`).
4. The host needs a default route even without internet.
5. For automated upgrades, mirror `rancher/k3s-upgrade`, `rancher/system-upgrade-controller` and `rancher/kubectl`.

### A.10 Uninstall

```bash
/usr/local/bin/k3s-uninstall.sh         # servers
/usr/local/bin/k3s-agent-uninstall.sh   # agents
kubectl delete node <name>              # before the host rejoins under the same name
```

Uninstall deletes local cluster data. It does not clean up an external datastore or PersistentVolumes on external storage. With Cilium, delete its interfaces and iptables rules before `k3s-killall.sh` / uninstall (§C.1), or the host can lose connectivity.

***

## Phase B — HA datastore and backups (`k3s-ha-datastore-operator`)

### B.1 Choosing a datastore

| Option | Servers | When | Notes |
|---|---|---|---|
| SQLite (default) | 1 | Single server, edge, dev | Cannot do multi-server; migrate to etcd by restarting with `--cluster-init` |
| Embedded etcd | **odd, 3+** | Default HA choice | All servers need private-network reachability (no embedded etcd across WANs); SSDs |
| External via Kine | **2+** | You already run a managed SQL DB | etcd 3.5.21, MySQL 8.0 / 8.4, MariaDB 10.11 / 11.4, PostgreSQL 15.12 / 16.7 / 17.3; no Galera with `auto_increment` > 1 |

External DSN formats (pass credentials as env vars, e.g. `K3S_DATASTORE_ENDPOINT`, not on the command line):

```text
postgres://username:password@hostname:port/database-name
mysql://username:password@tcp(hostname:3306)/database-name
```

External DB sizing (datastore page): Small (≤ 10 nodes) 1 vCPU / 2 GB, up to XXL (500+ nodes) 16 vCPU / 64 GB.

### B.2 HA with embedded etcd

```bash
# first server
curl -sfL https://get.k3s.io | K3S_TOKEN=SECRET sh -s - server \
  --cluster-init --tls-san=<FIXED_IP>

# second and third servers
curl -sfL https://get.k3s.io | K3S_TOKEN=SECRET sh -s - server \
  --server https://<ip or hostname of server1>:6443 --tls-san=<FIXED_IP>
```

Replace `SECRET` with a generated value from your secret store (`K3S_TOKEN="${K3S_TOKEN}"`). The durable form of the same thing is `templates/config-server-init.yaml` and `templates/config-server-join.yaml`.

### B.3 Must-match server flags

A server whose critical flags differ from the cluster fails to join with:

```text
failed to validate server configuration: critical configuration value mismatch.
```

The cli/server page lists: `--agent-token`, `--cluster-cidr`, `--cluster-dns`, `--cluster-domain`, `--disable-cloud-controller`, `--disable-helm-controller`, `--disable-network-policy`, `--disable=servicelb`, `--egress-selector-mode`, `--embedded-registry`, `--flannel-backend`, `--flannel-external-ip`, `--flannel-ipv6-masq`, `--secrets-encryption`, `--secrets-encryption-provider`, `--service-cidr`. The ha-embedded page also lists `--disable-kube-proxy` and says **any** `--disable` must match. Keep the whole `disable:` list identical on every server and you satisfy both pages.

```bash
python3 platform-engineering/k3s/tools/k3s_guard.py diff-server-flags \
  server-1/config.yaml server-2/config.yaml server-3/config.yaml
```

### B.4 HA with an external datastore

```bash
curl -sfL https://get.k3s.io | sh -s - server \
  --token=SECRET \
  --datastore-endpoint="mysql://username:password@tcp(hostname:3306)/database-name"
```

Two servers are enough; the database provides quorum. To keep workloads off the control plane, add `--node-taint CriticalAddonsOnly=true:NoExecute` to the servers. Agents join through the fixed registration address: `K3S_TOKEN=SECRET k3s agent --server https://server-or-fixed-registration-address:6443`.

**Kine MAX INT revision.** External SQL datastores created before May 2024 become read-only at revision 2147483647 unless migrated. Check `kubectl get --raw /api/v1/namespaces?labelSelector=none` (look at `metadata.resourceVersion`). Fix: set `KINE_SCHEMA_MIGRATION=1` in the service env file (e.g. `/etc/systemd/system/k3s.service.env`) on **all** servers and restart them.

### B.5 Fixed registration address and load balancer

Agents and external clients should use one stable address (a DNS name, a VIP or an external TCP load balancer on 6443). This is not ServiceLB, which serves `LoadBalancer` Services. Put that address in `tls-san` **before** first start. If you add it later:

```bash
systemctl stop k3s
k3s certificate rotate
systemctl start k3s
kubectl --server=https://10.10.10.100:6443 get nodes
```

Options from the cluster-loadbalancer page (VIP `10.10.10.100`, servers `10.10.10.50–52` in the docs' example):

- **HAProxy + Keepalived** on two LB hosts: HAProxy `mode tcp` frontend `bind *:6443` with `option tcp-check` health checks against each server's 6443; Keepalived VRRP on the VIP (`MASTER` priority 200 on lb-1, `BACKUP` 100 on lb-2), tracking `killall -0 haproxy`.
- **nginx** `stream` upstream of the three servers on 6443: one LB host, so a single point of failure.
- **kube-vip** DaemonSet (ARP / L2 mode) on control-plane nodes: RBAC manifest `https://kube-vip.io/manifests/rbac.yaml` can go into `/var/lib/rancher/k3s/server/manifests/`; set `vip_interface` and `address` for your network; verify with `kubectl -n kube-system get pods -l app.kubernetes.io/name=kube-vip-ds` and `ip neigh show | grep 10.10.10.100`.

Then join agents through the VIP: `curl -sfL https://get.k3s.io | K3S_TOKEN="${K3S_TOKEN}" sh -s - agent --server https://10.10.10.100:6443`.

### B.6 etcd snapshots

| Setting | Default | Flag |
|---|---|---|
| Schedule | 00:00 and 12:00 | `--etcd-snapshot-schedule-cron "0 */12 * * *"` |
| Retention | 5 per server | `--etcd-snapshot-retention` |
| Directory | `/var/lib/rancher/k3s/server/db/snapshots` | `--etcd-snapshot-dir` |
| Disable | off | `--etcd-disable-snapshots` |
| Compression | off | `--etcd-snapshot-compress` |

```bash
k3s etcd-snapshot save --name pre-upgrade        # on-demand; NOT covered by retention
k3s etcd-snapshot ls                              # what this node sees
kubectl get etcdsnapshotfile                      # every snapshot on every member and in S3
k3s etcd-snapshot delete <name>
k3s etcd-snapshot prune --snapshot-retention 3    # on-demand snapshots
k3s etcd-snapshot prune --name etcd-snapshot --etcd-snapshot-retention 5   # scheduled ones
```

**S3** flags: `--etcd-s3`, `--etcd-s3-endpoint` (CLI default `s3.amazonaws.com`; the docs page gives no default), `--etcd-s3-endpoint-ca`, `--etcd-s3-skip-ssl-verify`, `--etcd-s3-access-key` (`AWS_ACCESS_KEY_ID`), `--etcd-s3-secret-key` (`AWS_SECRET_ACCESS_KEY`), `--etcd-s3-session-token`, `--etcd-s3-bucket`, `--etcd-s3-bucket-lookup-type auto|dns|path`, `--etcd-s3-region` (default `us-east-1`), `--etcd-s3-folder`, `--etcd-s3-retention` (default 5), `--etcd-s3-proxy`, `--etcd-s3-insecure`, `--etcd-s3-timeout` (default `5m0s`). S3 retention is cluster-wide per bucket and folder, while local retention is per node: size it as etcd nodes × cycles to keep.

The S3 settings can also come from a Secret of type `etcd.k3s.cattle.io/s3-config-secret` in `kube-system` (`--etcd-s3 --etcd-s3-config-secret=<name>` and no other S3 flag, or the Secret is ignored). That Secret cannot be used during a restore, because the API server is down; restores need the CLI S3 flags.

Since v1.37.2+k3s1, `--etcd-snapshot-restrictions` (`all`, `snapshot-dir`, `s3-endpoint`, `s3-bucket`, `s3-folder`, `s3-proxy`) stops CLI callers from writing snapshots to arbitrary paths or endpoints. Without it, anyone who can run `k3s etcd-snapshot` on a server can save or delete snapshots anywhere.

**Snapshot security.** A snapshot contains the full datastore, including CA private keys and secrets-encryption keys, encrypted with a key derived from the server token. Snapshot plus token equals the cluster. Store snapshots in an access-controlled bucket with server-side encryption, keep the token separately, and never restore a snapshot from a source you do not trust.

SQLite clusters: back up `/var/lib/rancher/k3s/server/db/` (plus the token). External datastores: use the database's own backup tooling.

### B.7 Restore and cluster reset

Before any restore, stop off-cluster watchers (Rancher, CI, kubectl loops): they hold stale resourceVersions.

```bash
# 1. every server and agent
/usr/local/bin/k3s-killall.sh

# 2. first server (the one holding the snapshot)
k3s server --cluster-reset --cluster-reset-restore-path=<PATH-TO-SNAPSHOT>
#    wait for: "Managed etcd cluster membership has been reset, restart without --cluster-reset flag now."
systemctl start k3s

# 3. other servers
rm -rf /var/lib/rancher/k3s/server/db/
systemctl start k3s

# 4. agents
systemctl start k3s-agent
```

**Restoring onto new hosts** needs the token that was in use when the snapshot was taken, because it decrypts the bootstrap data:

```bash
k3s server \
  --cluster-reset \
  --cluster-reset-restore-path=<PATH-TO-SNAPSHOT> \
  --token=<BACKED-UP-TOKEN-VALUE>
```

The backup-restore page prints this command without the `\` line continuation before `--token`, so pasted as-is the shell runs `--token=...` as a separate command and the restore starts without the token. The version above is the corrected one. Afterwards delete stale Node objects. If `token:` is also set in `config.yaml`, it must match the backed-up value, or K3s will not start.

Other rules from the etcd-snapshot page:

- `--cluster-reset` **without** a restore path resets etcd to a single member: the recovery path after losing quorum.
- With S3 configured in `config.yaml`, pass only the snapshot file name; to restore a local file instead add `--etcd-s3=false` and the full path.
- The current database is moved to `/var/lib/rancher/k3s/server/db/etcd-old-<timestamp>/`.
- `/var/lib/rancher/k3s/server/db/reset-flag` blocks a repeated reset and is removed on the next normal start.
- Restore only onto the same or a newer patch / minor version that you could upgrade to directly from the snapshot's version.

***

## Phase C — Networking and add-ons (`k3s-networking-engineer`)

### C.1 Flannel and CNI choices

Flannel options are **server-only** and must be **identical on all servers**.

| `--flannel-backend` | Use | Notes |
|---|---|---|
| `vxlan` (default) | General purpose | UDP 8472; Raspberry Pi on recent Ubuntu needs `linux-modules-extra-raspi` |
| `host-gw` | Nodes share one L2 segment | Routes pod subnets via node IPs |
| `wireguard-native` | Encrypted pod traffic, multi-site | WireGuard kernel module on **every** node before switching; UDP 51820 / 51821 |
| `none` | Bring your own CNI (Calico, Cilium, Canal) | Also set `--disable-network-policy` (recommended) |

The current basic-network-options page lists only `vxlan`, `host-gw`, `wireguard-native` and `none`; the older `ipsec` / `wireguard` backends are no longer documented, so use `wireguard-native` for encryption. Per-agent options: `--flannel-iface`, `--flannel-conf`, `--flannel-cni-conf`. `--flannel-ipv6-masq` masquerades IPv6 (dual-stack / IPv6-only). `--flannel-external-ip` uses node external IPs and only applies with `--node-external-ip`.

**Custom CNI.** Start every server with `flannel-backend: none` and `disable-network-policy: true`, then install the CNI. For Calico or Canal, set `"container_settings": { "allow_ip_forwarding": true }` in the CNI config and check `/etc/cni/net.d/10-calico.conflist` (or `10-canal.conflist`). Calico design and policy work → `networking/kubernetes-networking` (agents `calico-architect`, `calico-policy-author`, `calico-troubleshooter`). With **Cilium**, remove its interfaces and rules before `k3s-killall.sh` or uninstall, or the host loses connectivity:

```bash
ip link delete cilium_host; ip link delete cilium_net; ip link delete cilium_vxlan
iptables-save | grep -iv cilium | iptables-restore
ip6tables-save | grep -iv cilium | ip6tables-restore
```

Extra CNI binaries (Multus and friends) go in `/var/lib/rancher/k3s/data/cni`; CNI config lives in `/var/lib/rancher/k3s/agent/etc/cni/net.d`. Multus installs via HelmChart from `https://rke2-charts.rancher.io` (charts `rke2-multus-crd` and `rke2-multus`, same version) with `confDir`, `binDir` and `kubeconfig` pointed at those K3s paths.

### C.2 CIDRs, dual-stack and IPv6

Defaults: pods `10.42.0.0/16`, services `10.43.0.0/16`, cluster DNS `10.43.0.10`. These are must-match flags and are effectively fixed after creation.

```yaml
# dual-stack — only at cluster creation; an IPv4-only cluster cannot be converted
cluster-cidr: 10.42.0.0/16,2001:db8:42::/56
service-cidr: 10.43.0.0/16,2001:db8:43::/112
```

- Largest service CIDR: /12 IPv4, /112 IPv6. If you change the cluster CIDR mask, adjust `node-cidr-mask-size-ipv4` / `-ipv6`.
- ULA IPv6 ranges need `flannel-ipv6-masq: true`.
- IPv6-primary needs an explicit node IP with IPv6 first; `--kubelet-arg="node-ip=::"` prefers IPv6, `node-ip=0.0.0.0` IPv4.
- Single-stack IPv6 with a default route learned via RA: `sysctl net.ipv6.conf.all.accept_ra=2`.

**Egress selector** (`--egress-selector-mode`): `agent` (default), `pod`, `cluster`, `disabled`. Use `pod` or `cluster` for agentless servers. `pod` does not work with CNIs that ignore the node PodCIDR; use `cluster` there.

### C.3 Multi-site and VPN

Embedded etcd does **not** work across networks: all servers must reach each other on private IPs. Agents may be remote.

```bash
# WireGuard mesh: servers
k3s server --node-external-ip=<SERVER_EXTERNAL_IP> --flannel-backend=wireguard-native --flannel-external-ip
# agents (K3S_URL must use the server's external IP)
k3s agent --node-external-ip=<AGENT_EXTERNAL_IP>

# Tailscale integration (experimental)
k3s server --token <token> --vpn-auth="name=tailscale,joinKey=<joinKey>" --node-external-ip=<TailscaleIPOfServerNode>
k3s agent --token <token> --vpn-auth="name=tailscale,joinKey=<joinKey>" \
  --server https://<TailscaleIPOfServerNode>:6443 --node-external-ip=<TailscaleIPOfAgentNode>
```

Tailscale needs ACL `autoApprovers.routes` for the pod CIDR, distinct pod CIDRs per cluster on a shared tailnet, and `--vpn-auth-file` keeps the join key off the process list. For headscale append `,controlServerURL=<URL>`.

### C.4 Packaged components

| Component | Disable with | Customise with |
|---|---|---|
| CoreDNS | `--disable=coredns` (bring your own DNS) | ConfigMap `coredns-custom` in `kube-system`: `*.override` keys go into the `.:53` block, `*.server` keys add server blocks |
| Traefik | `--disable=traefik` | `HelmChartConfig` named `traefik` |
| ServiceLB (klipper-lb) | `--disable=servicelb` (must match on all servers; required for MetalLB) | Node labels |
| local-path-provisioner | `--disable=local-storage` | `--default-local-storage-path` |
| metrics-server | `--disable=metrics-server` | none needed |
| Embedded NetworkPolicy controller | `--disable-network-policy` | NetworkPolicy objects |
| Helm controller | `--disable-helm-controller` (must match) | `--helm-controller-arg` |

Rules from the packaged-components page:

- Everything in `/var/lib/rancher/k3s/server/manifests/` is applied automatically, tracked as an `AddOn` object (`kubectl describe addon <name> -n kube-system`).
- **Deleting a file there does not delete what it created.** Delete the objects with kubectl as well.
- Packaged files are rewritten at startup; never edit them. Create a `.skip` file next to one (e.g. `traefik.yaml.skip`) to stop K3s from applying it.
- Manifest names must be RFC 1123 (no underscores).
- With several servers, keeping that directory consistent across servers is **your** job.
- `--disable` on an existing cluster deletes the already-deployed component.

### C.5 Traefik

Traefik is exposed as a `LoadBalancer` Service on 80 / 443, served by ServiceLB on **every** node by default, so no other hostPort or NodePort can use 80 / 443 there. Per https://docs.k3s.io/upgrades, K3s v1.31 and earlier install Traefik v2 and v1.32 and later install Traefik v3 (the release-notes table shows v3 landing in v1.32.2+k3s1) (follow Traefik's migration guide on upgrade). Customise with one `HelmChartConfig` per chart (`templates/traefik-helmchartconfig.yaml`):

```yaml
apiVersion: helm.cattle.io/v1
kind: HelmChartConfig
metadata:
  name: traefik
  namespace: kube-system
spec:
  valuesContent: |-
    service:
      spec:
        type: ClusterIP
```

**Chart v40 key change.** The June 2026 releases (v1.33.13, v1.34.9, v1.35.6, v1.36.2) ship Traefik chart v40, which moved `service.type` to `service.spec.type`. The old key is silently ignored and the Service stays `LoadBalancer`. Gateway API: K3s v1.37+ bundles chart `gateway-api-crd` with the stable CRDs (`disable: gateway-api-crd` to skip; experimental channel via a `HelmChartConfig` named `gateway-api-crd` with `experimental.enabled: true`). If `helm-install-gateway-api-crd` stays Pending, the Helm Job cannot tolerate the node taints (§C.7).

### C.6 ServiceLB (klipper-lb)

For each `LoadBalancer` Service, ServiceLB creates a DaemonSet in `kube-system` (pods prefixed `svc-`) that binds the Service ports with hostPort. A node where the port is taken gets no pod; if no node can take it, the Service stays Pending. The node's external IP (or internal IP) becomes `status.loadBalancer.ingress`.

- Restrict to some nodes: label them `svccontroller.k3s.cattle.io/enablelb=true`. Once any node carries the label, unlabelled nodes are excluded.
- Pools: label nodes **and** the Service with `svccontroller.k3s.cattle.io/lbpool=<pool>`.
- NAT'd external traffic with `externalTrafficPolicy: Local`: do not set `node-external-ip` on any node.
- MetalLB or another LB controller: `--disable=servicelb` on all servers. Existing `LoadBalancer` Services then stay Pending, but NodePorts are still allocated.

### C.7 Helm controller (HelmChart / HelmChartConfig)

The embedded Helm controller turns `helm.cattle.io/v1` `HelmChart` objects into install / upgrade / uninstall Jobs (image `rancher/klipper-helm`). Combined with the manifests directory, one file on disk installs a chart. Plain `helm` also works against K3s with the normal kubeconfig.

| HelmChart field | Default | Meaning |
|---|---|---|
| `spec.chart` | | Chart name, or HTTPS URL of a `.tgz` |
| `spec.repo` / `spec.version` | | Repository URL / chart version (pin it) |
| `spec.targetNamespace` | `default` | Release namespace |
| `spec.createNamespace` | `false` | Create the target namespace |
| `spec.valuesContent` | | Inline values (YAML string) |
| `spec.valuesSecrets` | | `[{name, keys[], ignoreUpdates}]`; Secret in the HelmChart's namespace |
| `spec.set` | | Highest-precedence overrides |
| `spec.chartContent` | | Base64 `.tgz`; overrides `chart` |
| `spec.repoCA` / `spec.repoCAConfigMap` | | Private repo CA |
| `spec.plainHTTP` / `spec.insecureSkipTLSVerify` | `false` / `false` | Repo transport |
| `spec.authSecret` / `spec.authPassCredentials` | | `kubernetes.io/basic-auth` repo credentials |
| `spec.dockerRegistrySecret` | | `kubernetes.io/dockerconfigjson` for OCI charts |
| `spec.bootstrap` | `false` | For CCM-like charts that must run before the cluster is ready |
| `spec.jobImage`, `spec.podSecurityContext`, `spec.securityContext` | | Helm Job pod settings |
| `spec.backOffLimit` | `1000` | Job retries |
| `spec.timeout` | `300s` | Helm operation timeout |
| `spec.failurePolicy` | `reinstall` | Or `abort` |

Value precedence, lowest to highest: chart defaults < HelmChart `valuesContent` < HelmChart `valuesSecrets` < HelmChartConfig `valuesContent` < HelmChartConfig `valuesSecrets` < HelmChart `spec.set`. A `HelmChartConfig` must have the same name and namespace as the `HelmChart` it overrides.

If the Helm Job pods stay Pending on tainted nodes, give them resources and tolerations with `helm-controller-arg` (available since the July 2026 releases v1.36.3, v1.35.7, v1.34.10, v1.33.13+k3s2) on every server, then restart the servers:

```yaml
# /etc/rancher/k3s/config.yaml
helm-controller-arg:
  - 'job-resources={"requests": {"cpu": "0.2", "memory": "64M"}, "limits": {"cpu": "1", "memory": "256M"}}'
  - 'job-tolerations=[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]'
```

```bash
kubectl get helmcharts -A
kubectl -n kube-system get jobs | grep helm-install
kubectl -n kube-system logs job/helm-install-<chart-name>
```

### C.8 Storage

- **local-path-provisioner** is bundled as StorageClass `local-path`. Volumes live in `/var/lib/rancher/k3s/storage` (change with `default-local-storage-path`). The class binds on first consumer, and a pod using a local-path volume is pinned to that node for good. Volumes are `ReadWriteOnce`, node-local and not replicated.
- **Longhorn** for replicated block storage (not on ARM32; meet its host requirements such as open-iscsi on every node): `kubectl apply -f https://raw.githubusercontent.com/longhorn/longhorn/v1.13.0/deploy/longhorn.yaml` → namespace `longhorn-system`, StorageClass `longhorn`.

### C.9 Embedded NetworkPolicy controller

K3s enforces NetworkPolicy with the kube-router library, **enabled** unless servers run `--disable-network-policy`. There are no policies by default, so everything is allowed. Policies can live in `/var/lib/rancher/k3s/server/manifests/` so they are re-applied automatically. When you add default-deny (the hardening guide's approach), also allow:

- DNS: ingress to `k8s-app: kube-dns` on 53 TCP / UDP
- metrics-server: `k8s-app: metrics-server`
- Traefik and its ServiceLB pods: `app.kubernetes.io/name: traefik`, `svccontroller.k3s.cattle.io/svcname: traefik`
- k6-operator controller → runner pods on TCP 6565 (`templates/k6-runner-networkpolicy.yaml`)

Disabling the controller later does **not** remove its rules. Clean every node with `iptables-save | grep -v KUBE-ROUTER | iptables-restore` (and `ip6tables`), or run `k3s-killall.sh`. Dropped packets can be logged through NFLOG group 100 (`tcpdump -ni nflog:100`), rate-limited by the `kube-router.io/netpol-nflog-limit` annotations.

### C.10 Embedded cloud controller, proxies and runtimes

- The embedded CCM hosts ServiceLB, removes the `node.cloudprovider.kubernetes.io/uninitialized` taint and sets node addresses from `--node-ip` / `--node-external-ip` / `--node-internal-dns` / `--node-external-dns`. For an external CCM, start all servers with `--disable-cloud-controller` and `--kubelet-arg=cloud-provider=external`; without a working CCM, nodes stay tainted.
- HTTP proxy: the installer copies `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY` and the `CONTAINERD_*` variants into the service env file. K3s adds the pod / service CIDRs and cluster domain to `NO_PROXY`; add node IPs yourself. Agent → server through the proxy only with `K3S_AGENT_HTTP_PROXY_ALLOWED=true`.
- containerd config `/var/lib/rancher/k3s/agent/etc/containerd/config.toml` is regenerated: extend it with `config-v3.toml.tmpl` (containerd 2.0, starting `{{ template "base" . }}`), never edit the rendered file.
- Alternative runtimes found on `PATH` (crun, nvidia, wasm shims and others) get RuntimeClasses automatically; `--default-runtime` changes the node default. GPU pods need `runtimeClassName: nvidia`.

***

## Phase D — Upgrades and security (`k3s-upgrade-security-operator`)

### D.1 Upgrade rules

- **Servers first, one at a time, then agents.** Agents never newer than servers.
- Do not skip minor versions; the Kubernetes skew policy applies and nothing enforces it for you.
- Take a snapshot (`k3s etcd-snapshot save --name pre-upgrade-<version>`) or a datastore dump first.
- Traefik v2 → v3 happens in the K3s v1.32 line (see https://docs.k3s.io/upgrades); read the Traefik migration notes before crossing it.
- HA on external SQL with servers started without `--token`: the token is now required to add servers. Save `cat /var/lib/rancher/k3s/server/token` before upgrading.

### D.2 Manual upgrade

```bash
# re-pass ALL original env vars and arguments, or they are lost (config.yaml is untouched)
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION=v1.37.3+k3s1 <EXISTING_K3S_ENV> sh -s - <EXISTING_K3S_ARGS>
# or by channel
curl -sfL https://get.k3s.io | INSTALL_K3S_CHANNEL=latest <EXISTING_K3S_ENV> sh -s - <EXISTING_K3S_ARGS>
```

The script downloads the binary, rewrites the unit and restarts the service. It does **not** cordon or drain; pods keep running while K3s restarts. Drain first if the workloads cannot tolerate an API outage. Binary-only upgrade: replace `/usr/local/bin/k3s` and restart `k3s` / `k3s-agent`.

### D.3 Automated upgrade with system-upgrade-controller

```bash
kubectl apply -f https://github.com/rancher/system-upgrade-controller/releases/latest/download/crd.yaml \
  -f https://github.com/rancher/system-upgrade-controller/releases/latest/download/system-upgrade-controller.yaml
```

This installs the CRD, the controller Deployment, ServiceAccount, ClusterRoleBinding and a ConfigMap in namespace `system-upgrade` (delete the controller pod after editing the ConfigMap). On Rancher-managed clusters let Rancher drive upgrades instead.

Two Plans: one for servers, one for agents that waits for the server plan. Render them pinned and review before applying:

```bash
python3 platform-engineering/k3s/tools/k3s_guard.py render-upgrade-plans --version v1.37.3+k3s1 > plans.yaml
kubectl apply --dry-run=server -f plans.yaml
```

The server Plan from the docs, pinned (`templates/system-upgrade-plans.yaml` holds both):

```yaml
apiVersion: upgrade.cattle.io/v1
kind: Plan
metadata:
  name: server-plan
  namespace: system-upgrade
spec:
  concurrency: 1
  cordon: true
  nodeSelector:
    matchExpressions:
      - key: node-role.kubernetes.io/control-plane
        operator: In
        values: ["true"]
  serviceAccountName: system-upgrade
  upgrade:
    image: rancher/k3s-upgrade
  version: v1.37.3+k3s1        # or: channel: https://update.k3s.io/v1-release/channels/stable
```

The agent Plan selects `node-role.kubernetes.io/control-plane` `DoesNotExist` and adds `prepare: {args: [prepare, server-plan], image: rancher/k3s-upgrade}` so it waits for the servers. Optional `spec.window` (`days`, `startTime`, `endTime`, `timeZone`) limits when upgrade Jobs start.

```bash
kubectl -n system-upgrade get plans -o wide
kubectl -n system-upgrade get jobs
```

The upgrade Job is privileged (host IPC / NET / PID, `CAP_SYS_BOOT`, host root mounted read-write at `/host`). **Downgrades are refused**: the `apply-k3s-server-on-<node>-with-<hash>` pods go to Error and nodes stay `SchedulingDisabled`. Fix by setting the version or channel to at least the current version, or `kubectl delete plan -n system-upgrade <PLAN_NAME>` and `kubectl uncordon <NODE_NAME>`.

### D.4 Stop, killall and rollback

```bash
sudo systemctl stop k3s          # servers   (openrc: sudo rc-service k3s stop)
sudo systemctl stop k3s-agent    # agents    (openrc: sudo rc-service k3s-agent stop)
/usr/local/bin/k3s-killall.sh    # stops containers, resets containerd state, removes K3s networking and
                                 # iptables chains; cluster data is kept
```

Stopping the service leaves containers running; `k3s-killall.sh` does not. **Rollback** of a minor version needs the pre-upgrade backup:

1. `kubectl drain --ignore-daemonsets --delete-emptydir-data <nodes...>`
2. `k3s-killall.sh` on every node.
3. Reinstall the old binary without starting: `curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION=<previous-version> INSTALL_K3S_EXEC="server" INSTALL_K3S_SKIP_START="true" sh -` (agents: `INSTALL_K3S_EXEC="agent"`).
4. Restore the snapshot on the first server (§B.7), start it, wipe `/var/lib/rancher/k3s/server/db` on the other servers, start them, then start agents.
5. SQLite: replace `/var/lib/rancher/k3s/server/db/state.db` with the backup. External DB: restore the dump (e.g. `pg_restore -U <DB-USER> -d <DB-NAME> <BACKUP-FILE>`) and reinstall the old binary.
6. Verify: `systemctl status k3s`, `k3s --version`, `kubectl get nodes`.

### D.5 Secrets encryption at rest

Enable at first start with `secrets-encryption: true` (key and config in `/var/lib/rancher/k3s/server/cred/encryption-config.json`). Provider `aescbc` (default) or `secretbox` (`--secrets-encryption-provider`). **A wrong rotation procedure can permanently corrupt the cluster**, so snapshot first and follow the steps exactly.

```bash
k3s secrets-encrypt status
# expect: Encryption Status: Enabled / Current Rotation Stage: reencrypt_finished / All hashes match

# key rotation (v1.30+), single server
k3s secrets-encrypt rotate-keys       # then wait for reencrypt_finished
# HA: rotate-keys on server 1, wait for reencrypt_finished, restart server 1, then servers 2 and 3
```

Enabling on an existing cluster (v1.33.10 / v1.34.6 / v1.35.3 and later): `k3s secrets-encrypt enable` → add `secrets-encryption: true` and restart all servers → `k3s secrets-encrypt rotate-keys` → restart all servers → status shows `Enabled` / `reencrypt_finished`. If status reports hashes that do not match between servers, restart the servers before the next stage.

### D.6 Certificates

```bash
k3s certificate check --output table     # FILENAME SUBJECT USAGES EXPIRES RESIDUAL TIME STATUS

systemctl stop k3s
k3s certificate rotate                   # all leaf certs; or --service api-server,kubelet,...
systemctl start k3s
```

Leaf certificates are valid 365 days and auto-renew at startup when expired or within 120 days of expiry (a `CertificateExpirationWarning` event appears on the Node). The advanced page still says 90 days; the certificate CLI page (120 days, since the May 2025 releases) is the current one. Restart K3s at least every few months so renewal happens.

CA certificates are self-signed, valid 10 years and **not** auto-renewed. They are stored, encrypted with the server token, in the datastore and written to `/var/lib/rancher/k3s/server/tls` at startup. Kubernetes has no CRL, so revoking a leaked admin kubeconfig means replacing the CA:

```bash
k3s certificate rotate-ca --path=<staging-dir>/server   # never point it at the live /var/lib/rancher/k3s/server/tls
```

Same-root custom CA rotation is non-disruptive. A new root, or rotating the self-signed default CA (`rotate-default-ca-certs.sh` from the K3s repo, then `rotate-ca --path=/var/lib/rancher/k3s/server/rotate-ca`), is disruptive: tokens change on every node and pods need restarting. Custom CAs must be in place in `/var/lib/rancher/k3s/server/tls` **before** the first start (`generate-custom-ca-certs.sh`). Do not share root or intermediate CAs across clusters.

### D.7 CIS hardening

K3s does not change the host OS, and NetworkPolicy and Pod Security controls are opt-in. The hardening guide (validate v1.34–v1.37, including the v1.37.3 pin, with the CIS 2.0 self-assessment; CIS 1.11 covers v1.29–v1.32) adds:

```bash
# /etc/sysctl.d/90-kubelet.conf, then: sysctl -p /etc/sysctl.d/90-kubelet.conf
vm.panic_on_oom=0
vm.overcommit_memory=1
kernel.panic=10
kernel.panic_on_oops=1
```

```yaml
# /etc/rancher/k3s/config.yaml (v1.29+)
protect-kernel-defaults: true
secrets-encryption: true
kube-apiserver-arg:
  - "enable-admission-plugins=NodeRestriction,EventRateLimit"
  - "admission-control-config-file=/var/lib/rancher/k3s/server/psa.yaml"
  - "audit-log-path=/var/lib/rancher/k3s/server/logs/audit.log"
  - "audit-policy-file=/var/lib/rancher/k3s/server/audit.yaml"
  - "audit-log-maxage=30"
  - "audit-log-maxbackup=10"
  - "audit-log-maxsize=100"
  - "service-account-extend-token-expiration=false"
kube-controller-manager-arg:
  - "terminated-pod-gc-threshold=100"   # v1.29+ value (v1.28 and older: 10)
kubelet-arg:
  - "streaming-connection-idle-timeout=5m"
  - "tls-cipher-suites=TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305,TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305"
```

- `psa.yaml` is an `AdmissionConfiguration` whose `PodSecurity` plugin defaults to `enforce` / `audit` / `warn` `restricted` (`latest`), exempting `kube-system`. EventRateLimit config goes into the same file. Flannel's bridge allows ARP spoofing via `NET_RAW`, which is one reason the docs recommend the `restricted` profile.
- `audit.yaml` minimal policy: `apiVersion: audit.k8s.io/v1`, `kind: Policy`, `rules: [{level: Metadata}]`; create the log dir with `sudo mkdir -p -m 700 /var/lib/rancher/k3s/server/logs`.
- Manual controls: `chmod -R 600 /var/lib/rancher/k3s/server/tls/*.crt`; `pod-max-pids` kubelet arg; disable `automountServiceAccountToken` on the `default` ServiceAccount in `default`, `kube-node-lease` and `kube-public`.
- Restart: `sudo systemctl daemon-reload && sudo systemctl restart k3s.service`. Validate with the CIS self-assessment guides (their audit commands read `journalctl -m -u k3s`).

RBAC, admission policy engines, image signing and zero-trust network design go to `security/kubernetes-security`.

***

## Phase E — Load-test platform with k6-operator (`k3s-loadtest-platform`)

**Positioning.** The K3s docs do not mention k6 or the k6-operator, and K3s does not recommend a load-testing tool. Running performance tests through Grafana **k6-operator** (`TestRun` CRD, `k6.io/v1alpha1`) is **this cluster's chosen standard**. That works because K3s is a conformant distribution; as a K3s maintainer put it in discussion #10482: "Any tool that works on other Kubernetes distros should also work on K3s." This phase owns the K3s-specific platform work. Everything about k6 itself (scripts, thresholds, executors, TestRun depth, results, CI) belongs to `engineering/load-tests`.

### E.1 Install k6-operator

**Option 1: K3s Helm controller (K3s-native, GitOps-friendly).** Drop `templates/k6-operator-helmchart.yaml` into `/var/lib/rancher/k3s/server/manifests/k6-operator.yaml` on a server (with several servers, keep that directory in sync, or apply the object once and track it in Git):

```bash
python3 platform-engineering/k3s/tools/k3s_guard.py render-k6-helmchart --chart-version 4.8.0 > k6-operator.yaml
kubectl apply --dry-run=server -f k6-operator.yaml
# after approval, on a server node:
sudo cp k6-operator.yaml /var/lib/rancher/k3s/server/manifests/k6-operator.yaml
kubectl -n kube-system get helmchart k6-operator
kubectl -n kube-system logs job/helm-install-k6-operator
kubectl get crd testruns.k6.io
```

The object (`helm.cattle.io/v1` `HelmChart` in `kube-system`): `repo: https://grafana.github.io/helm-charts`, `chart: k6-operator`, `version: 4.8.0`, `targetNamespace: k6-operator-system`, `createNamespace: true`. Change values by editing `valuesContent` on the HelmChart. To remove it, delete the HelmChart object (`kubectl delete helmchart -n kube-system k6-operator`); deleting the file alone leaves the release in place.

**Option 2: plain Helm** (same chart and version):

```bash
helm repo add grafana https://grafana.github.io/helm-charts && helm repo update
helm upgrade --install k6-operator grafana/k6-operator \
  --namespace k6-operator-system --create-namespace --version 4.8.0
kubectl get crd testruns.k6.io
```

Pick one per cluster. Do not manage the same release with both the Helm controller and the `helm` CLI. The controller image for chart 4.8.0 is `ghcr.io/grafana/k6-operator:controller-v1.8.0`. Operator upgrades, PrivateLoadZones and troubleshooting depth → `k6-operator-engineer` (engineering/load-tests).

### E.2 Keep runners off the servers

Runner pods are CPU-heavy, and K3s servers also host the API server and datastore. A runner on a server skews results and can starve etcd.

1. Once agents exist, taint servers at registration: uncomment `node-taint: [CriticalAddonsOnly=true:NoExecute]` in the server `config.yaml` (the docs' pattern for dedicated control-plane nodes). Taints apply only at registration; on an existing node use `kubectl taint`.
2. Give TestRun runners an affinity that excludes control-plane nodes, or a nodeSelector for dedicated load-generator agents:

```yaml
spec:
  runner:
    image: grafana/k6:2.4.0
    affinity:
      nodeAffinity:
        requiredDuringSchedulingIgnoredDuringExecution:
          nodeSelectorTerms:
            - matchExpressions:
                - key: node-role.kubernetes.io/control-plane
                  operator: DoesNotExist
    # or dedicated agents labelled in config-agent.yaml:
    # nodeSelector: { workload: load-generators }
    # tolerations: [{ key: workload, operator: Equal, value: load-generators, effect: NoSchedule }]
```

`spec.separate: true` (one runner per node) overwrites `runner.affinity`; if you need both, use a nodeSelector for placement instead. Dedicated load-generator agents (`templates/config-agent.yaml` labels them `workload=load-generators`) also keep the system under test and the load generator from sharing CPU.

### E.3 Sizing on K3s

- `parallelism` splits the load across runners; it does not multiply it. Size total VUs or rate in the script.
- Give runners explicit `resources.requests` / `limits` and keep runner CPU under about 80 % (`kubectl top pods`); beyond that, latency belongs to the load generator.
- Agent minimum is 1 CPU / 512 MB; a load-generator agent needs well above that. Image pulls are CPU- and I/O-bound on small nodes, so pre-pull `grafana/k6:2.4.0` (or mirror it via `registries.yaml` / Spegel).
- metrics-server is a packaged component, so `kubectl top nodes` and `kubectl top pods -n <test-ns>` work out of the box (TCP 10250 between nodes must be open). The K3s resource-profiling page uses the same `kubectl top node` data.

### E.4 Script delivery and the local-path option

Default: script or `k6 archive` output in a ConfigMap (under 1 MiB), referenced by `spec.script.configMap`. For bigger bundles or result files, a PVC on the bundled `local-path` StorageClass works with caveats: local-path volumes are **ReadWriteOnce and pinned to one node**. With `parallelism: 2` runners on different nodes, a shared script PVC cannot be mounted by both. Use local-path only with `parallelism: 1`, or with runners forced onto the same node, or switch to Longhorn / an RWX class. The ConfigMap or a custom runner image stays the default.

### E.5 NetworkPolicy and port 6565

The k6-operator controller (namespace `k6-operator-system`) calls each runner's k6 REST API on **TCP 6565** to start and stop the test. K3s's embedded NetworkPolicy controller is on by default but K3s is not default-deny. **If you apply a default-deny policy to the test namespace, you must allow k6-operator controller → runner pods on TCP 6565** (`templates/k6-runner-networkpolicy.yaml`), or TestRuns hang at stage `created`. Runners also need egress to the target, DNS and the metrics backend.

### E.6 Smoke run and hand-off

```bash
kubectl apply --dry-run=server -f platform-engineering/k3s/templates/k6-testrun-smoke.yaml
# after approval of target, load, duration and window:
kubectl apply -f k6-testrun-smoke.yaml
kubectl -n <test-ns> get testrun k6-smoke -o jsonpath='{.status.stage}{"\n"}'   # ... started → finished | error
kubectl -n <test-ns> get pods -l k6_cr=k6-smoke -o wide                          # runners on agents only?
kubectl top nodes
```

`templates/k6-testrun-smoke.yaml` bundles a ConfigMap and a `TestRun` with `parallelism: 2`, runner image `grafana/k6:2.4.0`, `cleanup: post` (interactive smoke only; in CI leave it off so exit codes and logs survive) and the control-plane anti-affinity. A breached threshold makes a runner exit **99**, and the TestRun still reaches `finished`, so gate on runner exit codes.

Hand-offs to `engineering/load-tests`:

| Need | Agent |
|---|---|
| Test plan, SLOs, test type, approval request | `k6-test-strategist` |
| Script authoring, data, secrets | `k6-script-author` |
| TestRun / PrivateLoadZone depth, operator upgrades, runner images | `k6-operator-engineer` |
| Outputs, dashboards, verdicts, bottleneck triage | `k6-results-analyst` |
| CI gates, scheduled TestRuns | `k6-pipeline-integrator` |

***

## Phase F — Troubleshooting (`k3s-troubleshooter`)

### F.1 First moves

```bash
bash platform-engineering/k3s/tools/k3s-doctor.sh      # read-only; exit code names the failing layer
journalctl -u k3s -f                                   # servers (systemd)
journalctl -u k3s-agent -f                             # agents
tail -f /var/log/k3s.log                               # openrc hosts
tail -f /var/lib/rancher/k3s/agent/containerd/containerd.log
ls /var/log/pods                                       # pod logs on disk
k3s check-config                                       # kernel config and cgroups
k3s crictl ps -a; k3s crictl images                    # containers without the API server
```

Turn on `debug: true` in `config.yaml` (or `--debug`) and restart for more detail. klog is process-wide in K3s, so per-component `-v` / `--vmodule` arguments will likely not have the desired effect.

### F.2 Symptom table

| Symptom | Likely cause | Check / fix |
|---|---|---|
| Server fails to join: `critical configuration value mismatch` | Must-match flags differ | `k3s_guard.py diff-server-flags`; align `config.yaml` (§B.3) |
| Agent cannot join | Token wrong / rotated, 6443 blocked, duplicate hostname / node password | Token from `/var/lib/rancher/k3s/server/token` (or `node-token`); `k3s_guard.py ports`; `kubectl delete node <name>` or `--with-node-id` |
| Duplicate iptables rules pile up | OS iptables 1.8.0–1.8.4 | `--prefer-bundled-bin` (K3s bundles iptables 1.8.8) or remove the OS iptables / nftables packages |
| Old iptables in nftables mode misbehaves | iptables ≤ 1.6.1 | `update-alternatives --set iptables /usr/sbin/iptables-legacy` (and `ip6tables`) |
| Pod networking broken on RHEL / CentOS | firewalld, or nm-cloud-setup on RHEL < 8.4 | Disable firewalld or trust 10.42/10.43 (§A.1); disable nm-cloud-setup and reboot |
| K3s will not start on a Pi | Memory cgroup off | `cgroup_memory=1 cgroup_enable=memory` in `cmdline.txt` |
| Node `NotReady` after start | CNI not running, kubelet errors | `journalctl -u k3s-agent`; `k3s crictl ps -a` |
| `--docker` runtime issues | Docker snap package | Use the OS-native Docker packages |
| Lost etcd quorum | Majority of servers gone | `k3s server --cluster-reset` on one surviving server, then rejoin the others (§B.7) |
| External SQL datastore read-only | Kine revision hit 2147483647 | `KINE_SCHEMA_MIGRATION=1` on all servers (§B.4) |
| `helm-install-*` Job Pending | Helm Job cannot tolerate taints | `helm-controller-arg` `job-tolerations` (§C.7) |
| HelmChart change ignored | Edited a packaged manifest, or `service.type` with Traefik chart v40 | Use `HelmChartConfig`; `service.spec.type` |
| `LoadBalancer` Service Pending | ServiceLB port taken on every node, ServiceLB disabled, or `enablelb` labels exclude nodes | `kubectl -n kube-system get ds,pods | grep svc-` |
| TestRun stuck at `created` | Default-deny without the :6565 rule | Apply `templates/k6-runner-networkpolicy.yaml` |
| Runner pods on servers | No affinity / taint | §E.2 |
| Cert errors via the LB address | Address missing from `tls-san` | Add it, `k3s certificate rotate` with K3s stopped (§B.5) |
| Images fail to pull from a mirror | `registries.yaml` missing on that node, not restarted, or wildcard auth | `containerd.log`; `k3s_guard.py lint-registries` |
| Rules left after `--disable-network-policy` | kube-router rules are not removed | `iptables-save | grep -v KUBE-ROUTER | iptables-restore` |

Pod-level problems (CrashLoopBackOff, OOMKilled, probes, scheduling of ordinary workloads) go to `k8s-workload-troubleshooter` (`operations/kubernetes-operations`).

### F.3 etcd directly

`etcdctl` is not bundled. With a separately installed one:

```bash
sudo etcdctl version \
  --cacert=/var/lib/rancher/k3s/server/tls/etcd/server-ca.crt \
  --cert=/var/lib/rancher/k3s/server/tls/etcd/client.crt \
  --key=/var/lib/rancher/k3s/server/tls/etcd/client.key
```

### F.4 Help flow (FAQ)

Known-issues page → OS preparation and a clean `k3s check-config` → search k3s-io/k3s issues and discussions → Rancher Slack `#k3s` → open an issue with logs and versions.

***

## Templates

All templates live in `platform-engineering/k3s/templates/`. They use placeholders (`<REPLACE_ME>`, `<FIXED_REGISTRATION_ADDRESS>`) and never contain real secrets. Copy, fill in and lint before use.

| File | Kind | Purpose | Phase |
|---|---|---|---|
| `config-server-init.yaml` | Host file `/etc/rancher/k3s/config.yaml` | First embedded-etcd server: `cluster-init`, `tls-san`, CIDRs, snapshots, optional (commented) `node-taint` | A, B |
| `config-server-join.yaml` | Host file | Joining servers; the must-match flags are called out in comments | B |
| `config-agent.yaml` | Host file | Agent join with `server`, `token-file`, node labels / taints for load-generator nodes | A, E |
| `registries.yaml` | Host file `/etc/rancher/k3s/registries.yaml` | Mirror with endpoint and rewrite, plus registry auth and TLS (placeholders only) | A |
| `traefik-helmchartconfig.yaml` | `HelmChartConfig` | Override packaged Traefik values (`service.spec.type` for chart v40+) | C |
| `k6-operator-helmchart.yaml` | `HelmChart` (`helm.cattle.io/v1`) | k6-operator chart 4.8.0 through the K3s Helm controller | E |
| `k6-runner-networkpolicy.yaml` | `NetworkPolicy` | Allow k6-operator controller → runner pods on TCP 6565 under default-deny | E |
| `k6-testrun-smoke.yaml` | `ConfigMap` + `TestRun` (`k6.io/v1alpha1`) | Two-runner smoke test kept off control-plane nodes | E |
| `system-upgrade-plans.yaml` | Two `Plan` objects (`upgrade.cattle.io/v1`) | Server plan + agent plan pinned to `v1.37.3+k3s1` | D |

Host files are not Kubernetes objects, so `kubectl --dry-run` rejects them. Lint them with the guard instead:

```bash
cd platform-engineering/k3s
python3 tools/k3s_guard.py lint-config templates/config-server-init.yaml
python3 tools/k3s_guard.py lint-config templates/config-server-join.yaml templates/config-agent.yaml
python3 tools/k3s_guard.py lint-registries templates/registries.yaml
python3 tools/k3s_guard.py diff-server-flags templates/config-server-init.yaml templates/config-server-join.yaml
```

After replacing the `<REPLACE_ME_…>` placeholders, the five Kubernetes manifests validate against the live API server (server-side dry-run needs the CRDs installed: `HelmChart` / `HelmChartConfig` ship with K3s; `TestRun` needs k6-operator; `Plan` needs system-upgrade-controller):

```bash
kubectl apply --dry-run=server -f templates/traefik-helmchartconfig.yaml
kubectl apply --dry-run=server -f templates/k6-operator-helmchart.yaml
kubectl apply --dry-run=server -f templates/k6-runner-networkpolicy.yaml
kubectl apply --dry-run=server -f templates/k6-testrun-smoke.yaml
kubectl apply --dry-run=server -f templates/system-upgrade-plans.yaml
```

***

## MCP surface

The skill ships a read-only stdio MCP server, `k3s-guard` (`tools/k3s_mcp_server.py`). It wraps the same pure functions as `k3s_guard.py`. It reads the files you pass and renders text; it never calls the Kubernetes API, never touches a host and never runs `k3s`.

| Tool | Wraps | Returns |
|---|---|---|
| `k3s_lint_config` | `k3s_guard.py lint-config` | Findings for `config.yaml` / `config.yaml.d` files |
| `k3s_lint_registries` | `k3s_guard.py lint-registries` | Findings for `registries.yaml` |
| `k3s_diff_server_flags` | `k3s_guard.py diff-server-flags` | Must-match flags that differ between server configs |
| `k3s_render_k6_helmchart` | `k3s_guard.py render-k6-helmchart` | The k6-operator `HelmChart` manifest (default chart 4.8.0) |
| `k3s_render_upgrade_plans` | `k3s_guard.py render-upgrade-plans` | Server + agent `Plan` manifests pinned to a version |
| `k3s_ports` | `k3s_guard.py ports` | Inbound port table for a role / HA mode / flannel backend |

Register it once per user:

```bash
claude mcp add --scope user k3s-guard -- python3 /abs/path/platform-engineering/k3s/tools/k3s_mcp_server.py
```

**Generic Kubernetes MCP servers.** For live cluster reads (pods, events, logs) an agent may use a general Kubernetes MCP server. Follow the doctrine in `operations/agentic-k8s-ops` rather than restating it here: run it read-only by default (e.g. `--read-only` / `--disable-destructive` modes), scope its kubeconfig to the narrowest RBAC that answers the question, and treat any write-capable tool as a deliberately budgeted blast radius that a human approves. `k3s-guard` itself needs no cluster credentials.

***

## Tools

All tools are read-only. None installs, restarts, writes to `/etc/rancher` or `/var/lib/rancher`, or calls `kubectl apply`.

| Tool | Usage | What it does |
|---|---|---|
| `tools/k3s-preflight.sh` | `bash tools/k3s-preflight.sh` (on the target host) | OS, architecture, CPU / RAM against the minimums, port availability, swap, cgroups, firewalld / ufw, nm-cloud-setup, SELinux, iptables version (1.8.0–1.8.4 warning) |
| `tools/k3s-doctor.sh` | `bash tools/k3s-doctor.sh` (with a kubeconfig) | API reachability, nodes Ready, agent ≤ server version skew, kube-system components, HelmChart Jobs, `ETCDSnapshotFile` objects, k6-operator presence |
| `tools/k3s_guard.py` | `python3 tools/k3s_guard.py <subcommand>` | `lint-config FILE…`, `lint-registries FILE`, `diff-server-flags FILE FILE…`, `render-k6-helmchart [--chart-version] [--namespace]`, `render-upgrade-plans --version [--concurrency] [--namespace]`, `ports --role server|agent [--ha etcd|external|none] [--flannel none|vxlan|host-gw|wireguard-native] [--embedded-registry]`; `--json` for machine output |
| `tools/k3s_mcp_server.py` | MCP stdio server `k3s-guard` | The six MCP tools above |
| `tools/k3s-selftest.sh` | `bash tools/k3s-selftest.sh` | `bash -n` on the shell tools, `py_compile`, guard smoke tests, MCP `initialize` + `tools/list` |

`k3s-doctor.sh` exit codes:

| Code | Meaning |
|---|---|
| 0 | All checks passed |
| 2 | `kubectl` not found |
| 3 | API server unreachable |
| 4 | One or more nodes NotReady |
| 5 | A component is unhealthy (kube-system pod, HelmChart Job, version skew) |
| 6 | Incomplete: no problem found, but some checks could not run (Forbidden, timeout); they print `UNKNOWN (check failed: ...)` |
| 64 | Usage error |

***

## Anti-patterns

| Anti-pattern | Why it hurts | Do instead |
|---|---|---|
| Re-running the installer without the original env vars / args | The options are dropped from the unit | Keep everything in `config.yaml`; re-pass `<EXISTING_K3S_ENV>` / `<EXISTING_K3S_ARGS>` |
| Two etcd servers (or any even count) | No extra failure tolerance, more ways to lose quorum | 1, 3 or 5 servers |
| Agents and servers joined via a server's own IP | Losing that server breaks joins and kubeconfigs | Fixed registration address (LB / VIP / DNS) in `tls-san` |
| Different must-match flags on servers | `critical configuration value mismatch` | `diff-server-flags` before every join |
| Token pasted into `config.yaml` committed to Git | The server token is cluster-admin | `token-file:` with a root-only file, or a secret manager |
| No backup of the server token | Snapshots cannot be restored on new hosts | Store the token beside the snapshots |
| Editing packaged manifests in `server/manifests/` | Overwritten at next start | `HelmChartConfig`, `--disable`, or `.skip` files |
| Deleting a manifest file to uninstall | The resources stay | Delete the objects with kubectl |
| Traefik chart v40 values using `service.type` | Silently ignored | `service.spec.type` |
| Exposing UDP 8472 to the internet | Anyone can talk to the pod network | Restrict VXLAN to node IPs, or `wireguard-native` |
| Embedded etcd across WAN / sites | etcd needs low-latency private links | Servers in one network; remote agents only |
| Skipping minor versions, or agents ahead of servers | Unsupported skew | One minor at a time, servers first |
| Upgrading without a snapshot | Rollback needs one | `k3s etcd-snapshot save` first |
| Same release managed by the Helm controller and `helm` CLI | Two owners fight | Choose one install path |
| k6 runners on server nodes | Skews results and starves etcd | Taint servers, control-plane anti-affinity, dedicated agents |
| `separate: true` plus a hand-written runner affinity | The operator overwrites the affinity | Use a nodeSelector for placement |
| Shared local-path PVC with `parallelism > 1` | ReadWriteOnce and node-pinned | ConfigMap / archive or an RWX class |
| Default-deny without the 6565 allow rule | TestRuns hang at `created` | `templates/k6-runner-networkpolicy.yaml` |
| Calling k6-operator "the K3s load-testing tool" | The K3s docs say nothing about k6 | It is this cluster's chosen standard |
| Rotating secrets-encryption keys out of order in HA | Can corrupt the cluster permanently | Snapshot, then follow §D.5 exactly |
| `rotate-ca --path` pointed at the live TLS dir | Breaks the running CA | Stage certs in a separate directory |
| Agent with write tools against production | Unbounded blast radius | Read-only MCP; gated, human-approved writes |

***

## Pre-done checklist

- [ ] `k3s-preflight.sh` passes on every host (or failures are accepted in writing).
- [ ] Version pinned (`INSTALL_K3S_VERSION` or SUC `version:`) and recorded; agents ≤ servers.
- [ ] Every node has a unique hostname or `--with-node-id`.
- [ ] `config.yaml` (+ `config.yaml.d`) passes `lint-config`; no inline tokens in Git.
- [ ] All servers pass `diff-server-flags` against the first server.
- [ ] Odd number of etcd servers (or ≥ 2 servers on external SQL); fixed registration address in `tls-san`.
- [ ] `registries.yaml` passes `lint-registries` and is on every node; nodes restarted.
- [ ] Required ports open between nodes only (`k3s_guard.py ports`); 8472 not public.
- [ ] Server token backed up off-host; snapshots scheduled (local and/or S3) and one test restore performed.
- [ ] Packaged components customised only via `HelmChartConfig` / `--disable` / `.skip`.
- [ ] If default-deny NetworkPolicies exist: DNS, metrics-server, Traefik and k6 6565 rules in place.
- [ ] k6-operator installed one way only; `kubectl get crd testruns.k6.io` succeeds.
- [ ] Smoke TestRun reaches `finished`, runners landed on agents only, `kubectl top nodes` shows headroom.
- [ ] Upgrade path: snapshot taken, servers before agents, one minor at a time; SUC Plans reviewed with `--dry-run=server`.
- [ ] `k3s-doctor.sh` exits 0.
- [ ] Every install / config write / restart / upgrade / restore / apply was human-approved.

***

## Subagent orchestration

Every agent below does read-only inspection on its own. Every install, config write, restart, upgrade, restore or apply is a gated, human-approved action.

| Agent | Phase | Owns | Hands off to |
|---|---|---|---|
| `k3s-installer` | A | Requirements, install script and `INSTALL_K3S_*`, channels, `config.yaml` / `config.yaml.d`, tokens, joins, `registries.yaml`, Spegel, air-gap, server roles, uninstall. Tools: `k3s-preflight.sh`, `lint-config`, `lint-registries`, `ports` | `k3s-ha-datastore-operator` for HA; `k3s-networking-engineer` for CNI choices |
| `k3s-ha-datastore-operator` | B | SQLite / embedded etcd / external Kine, quorum sizing, registration address and LB, must-match flags, snapshots (local + S3), cluster-reset and restore, `KINE_SCHEMA_MIGRATION`. Tool: `diff-server-flags` | `k3s-upgrade-security-operator` before upgrades |
| `k3s-networking-engineer` | C | CIDRs, flannel backends, dual-stack, multi-site, CoreDNS, Traefik, ServiceLB, embedded NetworkPolicy, Multus, storage, Helm controller | `calico-architect`, `calico-policy-author`, `calico-troubleshooter` (`networking/kubernetes-networking`) when flannel is replaced |
| `k3s-upgrade-security-operator` | D | Channels, manual and SUC upgrades, skew, rollback, killall, secrets encryption, token rotation, certificates, CIS hardening, PSA, audit. Tool: `render-upgrade-plans` | `k8s-cluster-hardener`, `k8s-rbac-iam-auditor` (`security/kubernetes-security`) |
| `k3s-loadtest-platform` | E | k6-operator install (HelmChart or Helm), runner placement, local-path option, 6565 NetworkPolicy, runner sizing, metrics-server. Tool: `render-k6-helmchart` | `k6-test-strategist`, `k6-script-author`, `k6-operator-engineer`, `k6-results-analyst`, `k6-pipeline-integrator` (`engineering/load-tests`) |
| `k3s-troubleshooter` | F | Service logs, containerd log, `k3s check-config`, iptables / firewalld / nm-cloud-setup issues, join failures, token mismatch, etcd quorum, HelmChart Job failures, `crictl` / `ctr`. Tool: `k3s-doctor.sh` | `k8s-workload-troubleshooter` (`operations/kubernetes-operations`) for pod-level issues |

Typical flow for a new load-test cluster: `k3s-installer` → `k3s-ha-datastore-operator` → `k3s-networking-engineer` → `k3s-loadtest-platform` → `engineering/load-tests` agents, with `k3s-troubleshooter` on call and `k3s-upgrade-security-operator` owning the lifecycle afterwards.

***

## References

K3s documentation:

- https://docs.k3s.io/
- https://docs.k3s.io/quick-start
- https://docs.k3s.io/installation
- https://docs.k3s.io/installation/requirements
- https://docs.k3s.io/installation/configuration
- https://docs.k3s.io/reference/env-variables
- https://docs.k3s.io/installation/private-registry
- https://docs.k3s.io/installation/registry-mirror
- https://docs.k3s.io/installation/airgap
- https://docs.k3s.io/installation/uninstall
- https://docs.k3s.io/installation/packaged-components
- https://docs.k3s.io/installation/server-roles
- https://docs.k3s.io/cli/token
- https://docs.k3s.io/datastore
- https://docs.k3s.io/datastore/ha-embedded
- https://docs.k3s.io/datastore/ha
- https://docs.k3s.io/datastore/cluster-loadbalancer
- https://docs.k3s.io/datastore/backup-restore
- https://docs.k3s.io/cli/etcd-snapshot
- https://docs.k3s.io/networking/basic-network-options
- https://docs.k3s.io/networking/distributed-multicloud
- https://docs.k3s.io/networking/networking-services
- https://docs.k3s.io/networking/multus-ipams
- https://docs.k3s.io/add-ons/helm
- https://docs.k3s.io/add-ons/storage
- https://docs.k3s.io/upgrades
- https://docs.k3s.io/upgrades/manual
- https://docs.k3s.io/upgrades/automated
- https://docs.k3s.io/upgrades/killall
- https://docs.k3s.io/upgrades/roll-back
- https://docs.k3s.io/security
- https://docs.k3s.io/security/hardening-guide
- https://docs.k3s.io/security/secrets-encryption
- https://docs.k3s.io/security/self-assessment-2.0
- https://docs.k3s.io/advanced
- https://docs.k3s.io/architecture
- https://docs.k3s.io/cli
- https://docs.k3s.io/cli/server
- https://docs.k3s.io/cli/agent
- https://docs.k3s.io/cli/certificate
- https://docs.k3s.io/cli/secrets-encrypt
- https://docs.k3s.io/faq
- https://docs.k3s.io/known-issues
- https://docs.k3s.io/related-projects
- https://docs.k3s.io/reference/resource-profiling

K3s project and release data:

- https://github.com/k3s-io/k3s
- https://github.com/k3s-io/docs
- https://update.k3s.io/v1-release/channels
- https://github.com/rancher/system-upgrade-controller
- https://github.com/k3s-io/k3s/discussions/10482 (tooling on K3s: "Any tool that works on other Kubernetes distros should also work on K3s.")

k6 and k6-operator:

- https://github.com/grafana/k6-operator
- https://github.com/grafana/k6-operator/releases
- https://grafana.com/docs/k6/latest/set-up/set-up-distributed-k6/
- https://grafana.com/docs/k6/latest/testing-guides/running-distributed-tests/
- https://grafana.github.io/helm-charts/index.yaml

Structure consulted (layout only, no facts taken):

- https://github.com/avbel/ai-skills
