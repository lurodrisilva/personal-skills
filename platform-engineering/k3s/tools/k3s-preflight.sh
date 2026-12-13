#!/usr/bin/env bash
# k3s-preflight.sh — READ-ONLY host preflight for a K3s server or agent node.
#
# Checks this host against https://docs.k3s.io/installation/requirements and
# https://docs.k3s.io/known-issues:
#   OS / architecture, CPU + RAM vs role minimum (server 2 CPU / 2 GB, agent 1 CPU / 512 MB),
#   required inbound ports already bound (ss, lsof or netstat), swap, cgroup v2 / memory
#   controller, firewalld / ufw active, nm-cloud-setup enabled, SELinux mode, iptables
#   1.8.0-1.8.4 duplicate-rule bug, and an existing K3s install.
#
# It never uses sudo and never changes anything: it reads /proc, /sys and /etc and runs
# version / status queries only. Fixing a finding (disabling firewalld, editing cmdline.txt,
# uninstalling an old K3s) is a separate, human-approved step.
#
# Usage:
#   bash k3s-preflight.sh --role server [--ha etcd|external|none] [--flannel vxlan|wireguard-native|host-gw|none]
#   bash k3s-preflight.sh --role agent
# Output: one PASS / WARN / FAIL / INFO line per check.
# Exit: 0 no FAIL · 1 at least one FAIL (including "not a Linux host") · 64 usage
set -euo pipefail

ROLE="server"; HA="none"; FLANNEL="vxlan"
usage() { echo "usage: $0 --role server|agent [--ha etcd|external|none] [--flannel vxlan|wireguard-native|host-gw|none]" >&2; exit 64; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --role)    [[ "${2:-}" =~ ^(server|agent)$ ]] || usage; ROLE="$2"; shift 2 ;;
    --ha)      [[ "${2:-}" =~ ^(etcd|external|none)$ ]] || usage; HA="$2"; shift 2 ;;
    --flannel) [[ "${2:-}" =~ ^(vxlan|wireguard-native|host-gw|none)$ ]] || usage; FLANNEL="$2"; shift 2 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *)         echo "unknown argument: $1" >&2; usage ;;
  esac
done

fails=0; warns=0
pass() { printf 'PASS  %s\n' "$1"; }
warn() { warns=$((warns + 1)); printf 'WARN  %s\n' "$1"; }
fail() { fails=$((fails + 1)); printf 'FAIL  %s\n' "$1"; }
info() { printf 'INFO  %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
finish() {
  echo
  echo "summary: role=${ROLE} ha=${HA} flannel=${FLANNEL} · ${fails} FAIL · ${warns} WARN"
  if [[ $fails -eq 0 ]]; then exit 0; fi
  exit 1
}

echo "== K3s preflight (role=${ROLE}, ha=${HA}, flannel=${FLANNEL}) — read-only =="

# ---------------------------------------------------------------- OS / arch
os="$(uname -s)"; arch="$(uname -m)"
if [[ "$os" != "Linux" ]]; then
  fail "not a Linux host (uname -s: ${os}); K3s nodes must run Linux — run this on the target node"
  info "remaining host checks skipped"
  finish
fi
pass "Linux host ($(uname -r))"
case "$arch" in
  x86_64|aarch64|arm64|armv7l|armhf) pass "architecture ${arch} is supported (x86_64, armhf, arm64/aarch64)" ;;
  *) fail "architecture ${arch} is not in the supported list (x86_64, armhf, arm64/aarch64)" ;;
esac
if [[ -r /etc/os-release ]]; then
  # Parsed, never sourced: os-release is data, not a script to execute.
  distro="$(sed -nE 's/^PRETTY_NAME=["'\'']?([^"'\'']*)["'\'']?$/\1/p' /etc/os-release | head -n 1)"
  [[ -n "$distro" ]] || distro="$(sed -nE 's/^ID=["'\'']?([^"'\'']*)["'\'']?$/\1/p' /etc/os-release | head -n 1)"
  info "distribution: ${distro:-unknown}"
fi
info "hostname: ${HOSTNAME:-$(uname -n)} — must be unique in the cluster (else --with-node-id / --node-name)"

# ---------------------------------------------------------------- CPU / RAM
if [[ "$ROLE" == "server" ]]; then min_cpu=2; min_kb=$((2 * 1024 * 1024)); min_label="2 CPU / 2 GB"
else min_cpu=1; min_kb=$((512 * 1024)); min_label="1 CPU / 512 MB"; fi
cpus="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 0)"
[[ "$cpus" =~ ^[0-9]+$ ]] || cpus=0
mem_kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
if [[ "$cpus" -ge "$min_cpu" ]]; then pass "CPU: ${cpus} (minimum ${min_cpu} for ${ROLE})"
else fail "CPU: ${cpus} < minimum ${min_cpu} for ${ROLE}"; fi
mem_mb=$((mem_kb / 1024))
if [[ "$mem_kb" -ge "$min_kb" ]]; then pass "RAM: ${mem_mb} MB (minimum ${min_label})"
elif [[ "$mem_kb" -ge $((min_kb * 9 / 10)) ]]; then warn "RAM: ${mem_mb} MB is just under ${min_label} (kernel-reserved memory?)"
else fail "RAM: ${mem_mb} MB < minimum ${min_label}"; fi

# ---------------------------------------------------------------- existing install
existing=0
for p in /usr/local/bin/k3s /etc/rancher/k3s /var/lib/rancher/k3s; do
  if [[ -e "$p" ]]; then existing=1; warn "existing K3s artefact: ${p} (upgrade/uninstall is a human decision)"; fi
done
if have systemctl; then
  for svc in k3s k3s-agent; do
    if systemctl is-active --quiet "$svc" 2>/dev/null; then existing=1; warn "service ${svc} is active"; fi
  done
fi
if [[ $existing -eq 0 ]]; then pass "no existing K3s install found"; fi

# ---------------------------------------------------------------- ports
tcp_ports=(10250); udp_ports=()
if [[ "$ROLE" == "server" ]]; then
  tcp_ports+=(6443)
  if [[ "$HA" == "etcd" ]]; then tcp_ports+=(2379 2380); fi
fi
case "$FLANNEL" in
  vxlan) udp_ports+=(8472) ;;
  wireguard-native) udp_ports+=(51820 51821) ;;
esac
# listing t|u — full listener table from ss or netstat (both always print a header, so
# empty output means the tool failed). Returns 1 when neither produced a table.
listing() {
  local out=""
  if have ss && out="$(ss -ln"$1" 2>/dev/null)" && [[ -n "$out" ]]; then printf '%s\n' "$out"; return 0; fi
  if have netstat && out="$(netstat -ln"$1" 2>/dev/null)" && [[ -n "$out" ]]; then printf '%s\n' "$out"; return 0; fi
  return 1
}
listeners_tcp="$(listing t)" || listeners_tcp=""
listeners_udp="$(listing u)" || listeners_udp=""
in_use() { # listing port
  printf '%s\n' "$1" | awk -v p="$2" '{for (i = 1; i <= NF; i++) if ($i ~ ("[:.]" p "$")) {found = 1}} END {exit !found}'
}
# port_state TCP|UDP port — prints bound / free / unknown. Falls back to a per-port lsof
# query when ss/netstat gave nothing; any tool error means "unknown", never "free".
port_state() {
  local list out rc=0
  if [[ "$1" == TCP ]]; then list="$listeners_tcp"; else list="$listeners_udp"; fi
  if [[ -n "$list" ]]; then
    if in_use "$list" "$2"; then echo bound; else echo free; fi
    return 0
  fi
  if ! have lsof; then echo unknown; return 0; fi
  if [[ "$1" == TCP ]]; then out="$(lsof -nP -t -iTCP:"$2" -sTCP:LISTEN 2>&1)" || rc=$?
  else out="$(lsof -nP -t -iUDP:"$2" 2>&1)" || rc=$?; fi
  if [[ $rc -eq 0 && "$out" =~ ^[0-9[:space:]]+$ ]]; then echo bound
  elif [[ $rc -eq 1 && -z "$out" ]]; then echo free
  else echo unknown; fi
}
check_port() { # TCP|UDP port
  case "$(port_state "$1" "$2")" in
    bound) if [[ $existing -eq 1 ]]; then warn "$1 ${2} already bound (likely the existing K3s)"
           else fail "$1 ${2} already bound by another process"; fi ;;
    free)  pass "$1 ${2} free" ;;
    *)     warn "$1 ${2}: cannot check (ss / netstat / lsof unavailable or failed)" ;;
  esac
}
for p in "${tcp_ports[@]}"; do check_port TCP "$p"; done
for p in "${udp_ports[@]+"${udp_ports[@]}"}"; do check_port UDP "$p"; done
info "inbound rules needed: TCP ${tcp_ports[*]}${udp_ports[*]+ · UDP ${udp_ports[*]}} (python3 k3s_guard.py ports --role ${ROLE} --ha ${HA} --flannel ${FLANNEL})"

# ---------------------------------------------------------------- swap
if [[ -r /proc/swaps ]] && [[ "$(awk 'NR > 1' /proc/swaps | wc -l | tr -d ' ')" -gt 0 ]]; then
  warn "swap is enabled ($(awk 'NR > 1 {print $1}' /proc/swaps | paste -sd, -)) — check kubelet swap behaviour for your workloads"
else
  pass "no active swap"
fi

# ---------------------------------------------------------------- cgroups
fstype="$(stat -fc %T /sys/fs/cgroup 2>/dev/null || echo unknown)"
if [[ "$fstype" == "cgroup2fs" ]]; then
  pass "cgroup v2 (unified hierarchy)"
  if grep -qw memory /sys/fs/cgroup/cgroup.controllers 2>/dev/null; then pass "memory cgroup controller available"
  else fail "memory cgroup controller missing — Raspberry Pi: append 'cgroup_memory=1 cgroup_enable=memory' to /boot/firmware/cmdline.txt and reboot"; fi
else
  warn "cgroup v1 or unknown (${fstype}); cgroup v2 is preferred"
  if awk '$1 == "memory" && $4 == 1 {found = 1} END {exit !found}' /proc/cgroups 2>/dev/null; then pass "memory cgroup enabled"
  else fail "memory cgroup not enabled — add 'cgroup_memory=1 cgroup_enable=memory' to the kernel cmdline"; fi
fi

# ---------------------------------------------------------------- firewall / NetworkManager
if have systemctl; then
  if systemctl is-active --quiet firewalld 2>/dev/null; then
    warn "firewalld is active — docs recommend disabling it, or allow 6443/tcp and trust 10.42.0.0/16 + 10.43.0.0/16"
  else pass "firewalld not active"; fi
  if systemctl is-active --quiet ufw 2>/dev/null; then
    warn "ufw is active — docs recommend 'ufw disable', or allow 6443/tcp and 10.42.0.0/16 + 10.43.0.0/16"
  else pass "ufw not active"; fi
  if systemctl is-enabled --quiet nm-cloud-setup.service 2>/dev/null || systemctl is-enabled --quiet nm-cloud-setup.timer 2>/dev/null; then
    fail "nm-cloud-setup is enabled — disable nm-cloud-setup.service and nm-cloud-setup.timer, then reboot"
  else pass "nm-cloud-setup not enabled"; fi
else
  info "systemctl not found (openrc?) — firewalld / ufw / nm-cloud-setup checks skipped"
fi

# ---------------------------------------------------------------- SELinux
if have getenforce; then
  mode="$(getenforce 2>/dev/null || echo unknown)"
  case "$mode" in
    Enforcing)
      if have rpm && rpm -q k3s-selinux >/dev/null 2>&1; then pass "SELinux Enforcing with k3s-selinux installed"
      else warn "SELinux Enforcing — the installer adds the k3s-selinux RPM; enable --selinux / selinux: true"; fi ;;
    *) info "SELinux mode: ${mode}" ;;
  esac
else
  info "SELinux tooling not present"
fi

# ---------------------------------------------------------------- iptables
if have iptables; then
  iv="$(iptables --version 2>/dev/null | head -1 || true)"
  ver="$(printf '%s' "$iv" | sed -nE 's/.*v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p')"
  case "$ver" in
    1.8.[0-4]) warn "iptables ${ver} has the duplicate-rule bug (k3s-io/k3s#3117) — run K3s with --prefer-bundled-bin" ;;
    1.[0-6].*) warn "iptables ${ver} — old versions in nftables mode are problematic; consider --prefer-bundled-bin" ;;
    "") info "iptables version unknown (${iv:-no output})" ;;
    *) pass "iptables ${ver} (${iv})" ;;
  esac
else
  pass "no host iptables binary (K3s uses its bundled one)"
fi

finish
