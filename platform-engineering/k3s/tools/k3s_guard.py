#!/usr/bin/env python3
"""k3s_guard.py — READ-ONLY linter / renderer for K3s configuration files.

Library + CLI used by the `k3s` skill and by the `k3s-guard` MCP server. It reads local
files and prints findings or manifests. It never runs `k3s`, `kubectl`, `helm`, `systemctl`
or any other binary, never writes files, and never prints secret values (tokens, passwords).

Subcommands (global `--json` switches every subcommand to one JSON object on stdout):
  lint-config FILE...            /etc/rancher/k3s/config.yaml (+ config.yaml.d/*.yaml drop-ins)
  lint-registries FILE           /etc/rancher/k3s/registries.yaml
  diff-server-flags FILE FILE... server config files that must agree on critical flags
  render-k6-helmchart            helm.cattle.io/v1 HelmChart for grafana/k6-operator (stdout)
  render-upgrade-plans           upgrade.cattle.io/v1 server + agent Plans (stdout)
  ports                          required inbound ports for a node role / HA / flannel backend

Exit codes: 0 clean · 1 ERROR-level findings (or must-match mismatch) · 2 bad input
(missing / unparsable file, invalid value) · 64 usage.

YAML: PyYAML (`yaml.safe_load`) is used when importable. Otherwise a minimal built-in
parser handles the subset K3s config and registries files use: block mappings, block
lists, flow lists `[a, b]`, quoted / plain scalars, `|` block scalars and comments. Anchors,
tags, multi-document streams and nested flow collections are NOT supported by the fallback.
Set K3S_GUARD_NO_PYYAML=1 to force the fallback (used by the self-test).

Sources (fact base: https://docs.k3s.io):
  config file rules      https://docs.k3s.io/installation/configuration
  server flags           https://docs.k3s.io/cli/server
  must-match flags       https://docs.k3s.io/cli/server + https://docs.k3s.io/datastore/ha-embedded
  registries.yaml        https://docs.k3s.io/installation/private-registry
  packaged components    https://docs.k3s.io/installation/packaged-components
  inbound ports          https://docs.k3s.io/installation/requirements
  upgrade Plans          https://docs.k3s.io/upgrades/automated
  HelmChart CRD          https://docs.k3s.io/add-ons/helm
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

try:  # optional dependency
    if os.environ.get("K3S_GUARD_NO_PYYAML") == "1":
        raise ImportError
    import yaml as _yaml  # type: ignore
except ImportError:  # pragma: no cover - exercised by the self-test
    _yaml = None

EXIT_OK, EXIT_FINDINGS, EXIT_INPUT, EXIT_USAGE = 0, 1, 2, 64


class InputError(Exception):
    """Bad input: missing / unreadable / unparsable file or invalid argument value."""


# --------------------------------------------------------------------------- facts
# Server + agent flags (config-file keys) from https://docs.k3s.io/cli/server and /cli/agent.
KNOWN_KEYS = frozenset("""
config debug v vmodule log alsologtostderr
bind-address advertise-address advertise-port https-listen-port tls-san tls-san-security
data-dir write-kubeconfig write-kubeconfig-mode write-kubeconfig-group
token token-file agent-token agent-token-file server cluster-init cluster-reset
cluster-reset-restore-path
datastore-endpoint datastore-cafile datastore-certfile datastore-keyfile
etcd-disable-snapshots etcd-expose-metrics etcd-arg
disable disable-scheduler disable-cloud-controller disable-kube-proxy disable-network-policy
disable-helm-controller helm-controller-arg disable-apiserver disable-controller-manager
disable-etcd disable-agent
kube-apiserver-arg kube-scheduler-arg kube-controller-manager-arg
kube-cloud-controller-manager-arg kubelet-arg kube-proxy-arg
cluster-cidr service-cidr cluster-dns cluster-domain service-node-port-range
flannel-backend flannel-ipv6-masq flannel-external-ip flannel-iface flannel-conf
flannel-cni-conf egress-selector-mode servicelb-namespace default-local-storage-path
secrets-encryption secrets-encryption-provider embedded-registry supervisor-metrics
rootless enable-pprof docker prefer-bundled-bin vpn-auth vpn-auth-file
node-name with-node-id node-label node-taint image-credential-provider-bin-dir
image-credential-provider-config container-runtime-endpoint default-runtime
image-service-endpoint disable-default-registry-endpoint nonroot-devices pause-image
snapshotter private-registry system-default-registry node-ip node-external-ip
node-internal-dns node-external-dns resolv-conf apiserver-lb-policy
protect-kernel-defaults selinux lb-server-port
""".split())
KNOWN_PREFIXES = ("etcd-snapshot-", "etcd-s3")

DEPRECATED_KEYS = {
    "no-flannel": "use `flannel-backend: none`",
    "no-deploy": "use `disable:`",
    "cluster-secret": "use `token-file:` (or `token:`)",
}

# Valid `--disable` items (https://docs.k3s.io/cli/server) + gateway-api-crd (K3s v1.37+).
PACKAGED_COMPONENTS = ("coredns", "servicelb", "traefik", "local-storage",
                       "metrics-server", "runtimes", "gateway-api-crd")
DISABLE_HINTS = {"local-path": "local-storage", "local-path-provisioner": "local-storage",
                 "klipper-lb": "servicelb", "svclb": "servicelb", "metrics": "metrics-server",
                 "dns": "coredns", "kube-dns": "coredns"}

FLANNEL_BACKENDS = ("none", "vxlan", "host-gw", "wireguard-native")
FLANNEL_REMOVED = {"wireguard": "wireguard-native", "ipsec": "wireguard-native"}

# Flags that must be identical on every server. Union of the two docs lists:
#   https://docs.k3s.io/cli/server ("must be identical on all servers")
#   https://docs.k3s.io/datastore/ha-embedded ("must match on all servers": adds
#   --disable-kube-proxy and "any --disable component").
# Defaults let "absent" compare equal to "explicitly set to the default".
MUST_MATCH = {
    "agent-token": None,
    "token": None,
    "cluster-cidr": "10.42.0.0/16",
    "cluster-dns": "10.43.0.10",
    "cluster-domain": "cluster.local",
    "disable-cloud-controller": False,
    "disable-helm-controller": False,
    "disable-kube-proxy": False,
    "disable-network-policy": False,
    "egress-selector-mode": "agent",
    "embedded-registry": False,
    "flannel-backend": "vxlan",
    "flannel-external-ip": False,
    "flannel-ipv6-masq": False,
    "secrets-encryption": False,
    "secrets-encryption-provider": None,
    "service-cidr": "10.43.0.0/16",
}
SECRET_KEYS = frozenset({"token", "agent-token", "etcd-s3-secret-key", "etcd-s3-session-token",
                         "vpn-auth", "password", "auth", "identitytoken"})

VERSION_RE = re.compile(r"^v\d+\.\d+\.\d+\+k3s\d+$")
CHART_VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")
DNS_LABEL_RE = re.compile(r"^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$")


# --------------------------------------------------------------------------- YAML
def _strip_comment(line: str) -> str:
    out, quote = [], None
    for i, ch in enumerate(line):
        if quote:
            if ch == quote:
                quote = None
        elif ch in "'\"":
            quote = ch
        elif ch == "#" and (i == 0 or line[i - 1] in " \t"):
            break
        out.append(ch)
    return "".join(out).rstrip()


def _scalar(tok: str) -> Any:
    tok = tok.strip()
    if not tok:
        return None
    if len(tok) >= 2 and tok[0] == tok[-1] and tok[0] in "'\"":
        return tok[1:-1]
    if tok.startswith("[") and tok.endswith("]"):
        inner = tok[1:-1].strip()
        return [_scalar(p) for p in inner.split(",")] if inner else []
    if tok == "{}":
        return {}
    low = tok.lower()
    if low in ("true", "yes", "on"):
        return True
    if low in ("false", "no", "off"):
        return False
    if low in ("null", "~"):
        return None
    if re.fullmatch(r"-?[1-9]\d*|0", tok):
        return int(tok)
    return tok


def _split_key(content: str) -> tuple[str, str] | None:
    if content[0] in "'\"":
        end = content.find(content[0], 1)
        if end > 0 and content[end + 1:end + 2] == ":":
            return content[1:end], content[end + 2:].strip()
        return None
    m = re.match(r"^([^:]+?):(\s+(.*)|)$", content)
    return (m.group(1).strip(), (m.group(3) or "").strip()) if m else None


class _YamlError(ValueError):
    """Fallback-parser error that carries a position only - never line text,
    which may hold a secret."""

    def __init__(self, line: int, column: int) -> None:
        super().__init__(f"line {line}, column {column}")
        self.line, self.column = line, column


def _check_scalar(tok: str, ln: tuple) -> None:
    # Reject what PyYAML rejects: unterminated quotes and `a: b: c` plain scalars.
    tok = tok.strip()
    if not tok or tok[0] in "[{":
        return
    if tok[0] in "'\"":
        if len(tok) < 2 or tok[-1] != tok[0]:
            raise _YamlError(ln[2], ln[0] + 1)
    elif ": " in tok or tok.endswith(":"):
        raise _YamlError(ln[2], ln[0] + 1)


def _mini_yaml(text: str) -> Any:
    raw = text.splitlines()
    lines: list[tuple[int, str, int]] = []  # (indent, content, 1-based line number)
    for n, ln in enumerate(raw, 1):
        if ln.strip() in ("---", "...") and not ln.startswith(" "):
            continue
        body = _strip_comment(ln)
        if body.strip():
            if "\t" in body[: len(body) - len(body.lstrip())]:
                raise _YamlError(n, 1)
            lines.append((len(body) - len(body.lstrip(" ")), body.strip(), n))

    def block(i: int, ind: int) -> tuple[Any, int]:
        if lines[i][1] == "-" or lines[i][1].startswith("- "):
            return seq(i, ind)
        return mapping(i, ind)

    def child(i: int, ind: int, allow_same_list: bool) -> tuple[Any, int]:
        if i < len(lines):
            nind, ncont = lines[i][:2]
            if nind > ind:
                return block(i, nind)
            if allow_same_list and nind == ind and (ncont == "-" or ncont.startswith("- ")):
                return seq(i, ind)
        return None, i

    def literal(i: int, ind: int, style: str) -> tuple[str, int]:
        # Re-read raw text so blank lines / indentation inside block scalars survive.
        parts: list[tuple[int, str]] = []
        while i < len(lines) and lines[i][0] > ind:
            parts.append(lines[i])
            i += 1
        base = min((p[0] for p in parts), default=0)
        val = "\n".join(" " * (p[0] - base) + p[1] for p in parts)
        return (val if style.endswith("-") else val + "\n"), i

    def mapping(i: int, ind: int) -> tuple[dict, int]:
        out: dict[str, Any] = {}
        while i < len(lines) and lines[i][0] == ind:
            cont = lines[i][1]
            if cont == "-" or cont.startswith("- "):
                break
            kv = _split_key(cont)
            if kv is None:
                raise _YamlError(lines[i][2], ind + 1)
            key, val = kv
            if val in ("|", "|-", ">", ">-"):
                out[key], i = literal(i + 1, ind, val)
            elif val == "":
                out[key], i = child(i + 1, ind, True)
            else:
                _check_scalar(val, lines[i])
                out[key] = _scalar(val)
                i += 1
        if i < len(lines) and lines[i][0] > ind:
            raise _YamlError(lines[i][2], lines[i][0] + 1)
        return out, i

    def seq(i: int, ind: int) -> tuple[list, int]:
        out: list[Any] = []
        while i < len(lines) and lines[i][0] == ind and (
                lines[i][1] == "-" or lines[i][1].startswith("- ")):
            rest = lines[i][1][1:].strip()
            if not rest:
                item, i = child(i + 1, ind, False)
            elif _split_key(rest) and not rest.startswith(("[", "'", '"')) or (
                    rest[0] in "'\"" and _split_key(rest)):
                lines[i] = (ind + 2, rest, lines[i][2])  # "- key: v" → mapping at ind+2
                item, i = mapping(i, ind + 2)
            else:
                _check_scalar(rest, lines[i])
                item = _scalar(rest)
                i += 1
            out.append(item)
        return out, i

    if not lines:
        return None
    val, end = block(0, lines[0][0])
    if end != len(lines):
        raise _YamlError(lines[end][2], lines[end][0] + 1)
    return val


def load_yaml(path: str | Path) -> Any:
    p = Path(path)
    try:
        text = p.read_text(encoding="utf-8")
    except FileNotFoundError:
        raise InputError(f"{p}: file not found") from None
    except (OSError, UnicodeDecodeError) as exc:
        raise InputError(f"{p}: cannot read ({exc})") from None
    try:
        if _yaml is not None:
            return _yaml.safe_load(text)
        return _mini_yaml(text)
    except Exception as exc:  # noqa: BLE001 - any parser error is bad input
        # Never echo parser messages: they quote the offending line, which may be a secret.
        if isinstance(exc, _YamlError):
            line, col = exc.line, exc.column
        else:
            mark = getattr(exc, "problem_mark", None) or getattr(exc, "context_mark", None)
            line, col = (mark.line + 1, mark.column + 1) if mark is not None else (None, None)
        where = f" at line {line}, column {col}" if line is not None else ""
        raise InputError(f"{p}: YAML parse error{where}") from None


def yaml_backend() -> str:
    return "pyyaml" if _yaml is not None else "builtin-subset"


# --------------------------------------------------------------------------- helpers
def _finding(level: str, key: str, message: str) -> dict:
    return {"level": level, "key": key, "message": message}


def _summary(findings: list[dict]) -> dict:
    return {lvl.lower() + "s": sum(1 for f in findings if f["level"] == lvl)
            for lvl in ("ERROR", "WARN", "INFO")}


def _as_list(val: Any) -> list[str]:
    if val is None:
        return []
    if isinstance(val, list):
        items = val
    else:
        items = [val]
    out: list[str] = []
    for it in items:
        out.extend(p.strip() for p in str(it).split(",") if p.strip())
    return out


def _truthy(val: Any) -> bool:
    if isinstance(val, bool):
        return val
    return str(val).strip().lower() in ("true", "1", "yes", "on")


def _mode_digits(val: Any) -> str:
    """Normalise write-kubeconfig-mode. PyYAML (YAML 1.1) reads unquoted 0644 as octal 420."""
    if isinstance(val, int) and not isinstance(val, bool):
        if val in (0o600, 0o640, 0o644, 0o664, 0o666, 0o755, 0o777):
            return format(val, "o")
        return str(val)
    return str(val).strip().strip("'\"")


# --------------------------------------------------------------------------- lint-config
def _lint_config_doc(data: Any) -> list[dict]:
    f: list[dict] = []
    if data is None:
        return [_finding("WARN", "", "file is empty")]
    if not isinstance(data, dict):
        return [_finding("ERROR", "", "top level must be a mapping of flag-name: value")]
    base = {str(k).rstrip("+"): v for k, v in data.items()}
    for key in data:
        key = str(key)
        name = key.rstrip("+")
        if key.startswith("-"):
            f.append(_finding("WARN", key, "write the flag name without leading dashes "
                                           "(config key `cluster-init`, not `--cluster-init`)"))
        if key.endswith("+"):
            f.append(_finding("INFO", key, f"`{key}:` appends to `{name}` from earlier files; "
                                           "later drop-ins must also use `+` or they overwrite"))
        if name in DEPRECATED_KEYS:
            f.append(_finding("WARN", key, f"deprecated flag: {DEPRECATED_KEYS[name]}"))
        elif name not in KNOWN_KEYS and not name.lstrip("-").startswith(KNOWN_PREFIXES):
            f.append(_finding("WARN", key, "unknown-looking key (not in the k3s server/agent "
                                           "flag allowlist); check spelling against "
                                           "https://docs.k3s.io/cli/server"))

    for key in ("token", "agent-token"):
        if base.get(key) not in (None, ""):
            f.append(_finding("WARN", key, f"literal `{key}` in a config file; prefer "
                                           f"`{key}-file:` pointing at a 0600 file (value not shown)"))
    if base.get("etcd-s3-secret-key") not in (None, ""):
        f.append(_finding("WARN", "etcd-s3-secret-key", "literal S3 secret key in config; prefer "
                                                        "`etcd-s3-config-secret` (value not shown)"))
    dse = base.get("datastore-endpoint")
    if isinstance(dse, str) and re.search(r"://[^/@\s]+:[^/@\s]+@", dse):
        f.append(_finding("WARN", "datastore-endpoint", "datastore-endpoint embeds credentials; "
                                                        "docs recommend K3S_DATASTORE_ENDPOINT "
                                                        "env var in the service env file "
                                                        "(value not shown)"))

    if _truthy(base.get("cluster-init", False)) and base.get("server") not in (None, ""):
        f.append(_finding("ERROR", "cluster-init", "`cluster-init` (initialise a new embedded-etcd "
                                                   "cluster) and `server` (join an existing one) are "
                                                   "both set; first server uses cluster-init, the "
                                                   "others use server"))

    if "write-kubeconfig-mode" in base:
        mode = _mode_digits(base["write-kubeconfig-mode"])
        if not re.fullmatch(r"0?[0-7]{3}", mode):
            f.append(_finding("ERROR", "write-kubeconfig-mode", f"invalid octal mode {mode!r}"))
        elif int(mode[-1]) & 4:
            f.append(_finding("WARN", "write-kubeconfig-mode",
                              f"mode {mode} makes /etc/rancher/k3s/k3s.yaml (cluster-admin "
                              "credentials) world-readable; prefer the 0600 default plus "
                              "`write-kubeconfig-group`"))

    for key in ("disable", "disable+"):
        if key not in data:
            continue
        for item in _as_list(data[key]):
            if item not in PACKAGED_COMPONENTS:
                hint = DISABLE_HINTS.get(item)
                extra = f" (did you mean `{hint}`?)" if hint else ""
                f.append(_finding("ERROR", key, f"`{item}` is not a packaged component{extra}; "
                                                f"valid: {', '.join(PACKAGED_COMPONENTS)}"))

    fb = base.get("flannel-backend")
    if fb is not None:
        fb = str(fb)
        if fb in FLANNEL_REMOVED:
            f.append(_finding("ERROR", "flannel-backend", f"`{fb}` was removed; use "
                                                          f"`{FLANNEL_REMOVED[fb]}`"))
        elif fb not in FLANNEL_BACKENDS:
            f.append(_finding("ERROR", "flannel-backend", f"invalid backend `{fb}`; valid: "
                                                          f"{', '.join(FLANNEL_BACKENDS)}"))
        elif fb == "none" and not _truthy(base.get("disable-network-policy", False)):
            f.append(_finding("INFO", "flannel-backend", "custom CNI: docs recommend also setting "
                                                         "`disable-network-policy: true`"))
    return f


def lint_config(paths: list[str | Path]) -> dict:
    if not paths:
        raise InputError("lint-config needs at least one file")
    files = []
    for p in paths:
        findings = _lint_config_doc(load_yaml(p))
        files.append({"path": str(p), "findings": findings, "summary": _summary(findings)})
    allf = [x for fl in files for x in fl["findings"]]
    s = _summary(allf)
    return {"tool": "lint-config", "yaml": yaml_backend(), "files": files, "summary": s,
            "ok": s["errors"] == 0}


# --------------------------------------------------------------------------- lint-registries
def lint_registries(path: str | Path) -> dict:
    data = load_yaml(path)
    f: list[dict] = []
    if data is None:
        f.append(_finding("WARN", "", "file is empty"))
        data = {}
    if not isinstance(data, dict):
        f.append(_finding("ERROR", "", "top level must be a mapping with `mirrors` / `configs`"))
        data = {}
    for k in data:
        if k not in ("mirrors", "configs"):
            f.append(_finding("WARN", str(k), "unknown top-level key; expected `mirrors` and/or "
                                              "`configs`"))

    mirrors = data.get("mirrors") or {}
    if not isinstance(mirrors, dict):
        f.append(_finding("ERROR", "mirrors", "`mirrors` must be a mapping keyed by registry"))
        mirrors = {}
    for reg, spec in mirrors.items():
        loc = f"mirrors.{reg}"
        if not isinstance(spec, dict):
            f.append(_finding("ERROR", loc, "mirror entry must be a mapping with `endpoint`"))
            continue
        for k in spec:
            if k not in ("endpoint", "rewrite"):
                f.append(_finding("WARN", f"{loc}.{k}", "unknown mirror key; expected "
                                                        "`endpoint` / `rewrite`"))
        eps = spec.get("endpoint")
        if not isinstance(eps, list) or not eps:
            f.append(_finding("ERROR", f"{loc}.endpoint", "`endpoint` must be a non-empty list of "
                                                          "URLs"))
            eps = []
        for ep in eps:
            u = urlparse(str(ep))
            # Never print userinfo: show scheme://host[:port]/path only.
            safe = f"{u.scheme}://{u.netloc.rpartition('@')[2]}{u.path}"
            if "@" in u.netloc:
                f.append(_finding("WARN", f"{loc}.endpoint",
                                  f"`{safe}`: endpoint embeds credentials (value not shown); "
                                  "use configs.<host>.auth instead"))
            if u.scheme not in ("http", "https") or not u.netloc:
                f.append(_finding("ERROR", f"{loc}.endpoint", f"`{safe}` is not an http(s) URL"))
            elif u.scheme == "http":
                f.append(_finding("INFO", f"{loc}.endpoint", f"`{safe}` is plain HTTP (no TLS)"))
        rw = spec.get("rewrite")
        if rw is not None and not (isinstance(rw, dict)
                                   and all(isinstance(v, str) for v in rw.values())):
            f.append(_finding("ERROR", f"{loc}.rewrite", "`rewrite` must map regex → replacement"))
        elif isinstance(rw, dict):
            for pat in rw:
                try:
                    re.compile(str(pat))
                except re.error as exc:
                    f.append(_finding("ERROR", f"{loc}.rewrite", f"invalid regex `{pat}`: {exc}"))

    configs = data.get("configs") or {}
    if not isinstance(configs, dict):
        f.append(_finding("ERROR", "configs", "`configs` must be a mapping keyed by registry host"))
        configs = {}
    for reg, spec in configs.items():
        loc = f"configs.{reg}"
        if spec is None:
            continue  # allowed: an empty entry stops "*" defaults applying (docs example)
        if not isinstance(spec, dict):
            f.append(_finding("ERROR", loc, "config entry must be a mapping with `auth` / `tls`"))
            continue
        for k in spec:
            if k not in ("auth", "tls"):
                f.append(_finding("WARN", f"{loc}.{k}", "unknown config key; expected "
                                                        "`auth` / `tls`"))
        auth = spec.get("auth")
        if auth is not None:
            if not isinstance(auth, dict):
                f.append(_finding("ERROR", f"{loc}.auth", "`auth` must be a mapping"))
            else:
                if reg == "*":
                    f.append(_finding("WARN", f"{loc}.auth", "`auth` under \"*\" is never "
                                                             "inherited; only `tls` is"))
                for k in auth:
                    if k not in ("username", "password", "auth", "identitytoken"):
                        f.append(_finding("WARN", f"{loc}.auth.{k}", "unknown auth key"))
                if auth.get("password") not in (None, ""):
                    f.append(_finding("WARN", f"{loc}.auth.password",
                                      "plaintext registry password on every node's disk; restrict "
                                      "file mode to 0600 / prefer a pull-only token "
                                      "(value not shown)"))
                if auth.get("auth") not in (None, ""):
                    f.append(_finding("WARN", f"{loc}.auth.auth", "base64 `auth` is encoding, not "
                                                                  "encryption (value not shown)"))
        tls = spec.get("tls")
        if tls is not None:
            if not isinstance(tls, dict):
                f.append(_finding("ERROR", f"{loc}.tls", "`tls` must be a mapping"))
            else:
                for k in tls:
                    if k not in ("ca_file", "cert_file", "key_file", "insecure_skip_verify"):
                        f.append(_finding("WARN", f"{loc}.tls.{k}", "unknown tls key"))
                if _truthy(tls.get("insecure_skip_verify", False)):
                    f.append(_finding("WARN", f"{loc}.tls.insecure_skip_verify",
                                      "TLS verification disabled; ship the registry CA via "
                                      "`ca_file` instead"))
                if bool(tls.get("cert_file")) != bool(tls.get("key_file")):
                    f.append(_finding("WARN", f"{loc}.tls", "`cert_file` and `key_file` should be "
                                                            "set together"))
    s = _summary(f)
    return {"tool": "lint-registries", "yaml": yaml_backend(), "path": str(path),
            "findings": f, "summary": s, "ok": s["errors"] == 0}


# --------------------------------------------------------------------------- diff-server-flags
def _norm(key: str, val: Any) -> Any:
    if val is None:
        val = MUST_MATCH.get(key)
    if isinstance(MUST_MATCH.get(key), bool) or isinstance(val, bool):
        return _truthy(val) if val is not None else False
    if isinstance(val, list):
        return ",".join(sorted(str(v) for v in val))
    return None if val is None else str(val).strip()


def diff_server_flags(paths: list[str | Path]) -> dict:
    if len(paths) < 2:
        raise InputError("diff-server-flags needs at least two server config files")
    docs: dict[str, dict] = {}
    for p in paths:
        d = load_yaml(p)
        if d is None:
            d = {}
        if not isinstance(d, dict):
            raise InputError(f"{p}: top level must be a mapping")
        merged: dict[str, Any] = {}
        for k, v in d.items():
            name = str(k).rstrip("+")
            if str(k).endswith("+") and name in merged:
                merged[name] = _as_list(merged[name]) + _as_list(v)
            else:
                merged[name] = v
        docs[str(p)] = merged

    mismatches = []
    for key in MUST_MATCH:
        if key in ("token", "agent-token") and any(d.get(f"{key}-file") for d in docs.values()):
            shown = {p: ("<file reference>" if d.get(f"{key}-file") else
                         "<redacted>" if d.get(key) is not None else "<unset>")
                     for p, d in docs.items()}
            mismatches.append({"key": key, "level": "INFO", "values": shown,
                               "message": f"cannot compare (file reference via {key}-file); "
                                          "verify the file contents match on every server"})
            continue
        vals = {p: _norm(key, d.get(key)) for p, d in docs.items()}
        if len(set(map(json.dumps, vals.values()))) > 1:
            shown = ({p: "<redacted>" if v is not None else "<unset>" for p, v in vals.items()}
                     if key in SECRET_KEYS else vals)
            mismatches.append({"key": key, "level": "ERROR", "values": shown,
                               "message": "must be identical on all servers"})

    sets = {p: sorted(set(_as_list(d.get("disable")))) for p, d in docs.items()}
    slb = {p: "servicelb" in s for p, s in sets.items()}
    if len(set(slb.values())) > 1:
        mismatches.append({"key": "disable=servicelb", "level": "ERROR", "values": slb,
                           "message": "servicelb must be disabled on all servers or none"})
    others = {p: [c for c in s if c != "servicelb"] for p, s in sets.items()}
    if len(set(map(tuple, others.values()))) > 1:
        mismatches.append({"key": "disable", "level": "WARN", "values": others,
                           "message": "disabled components differ; ha-embedded docs say any "
                                      "--disable component must match (cli/server says only "
                                      "servicelb is critical) - align them"})
    errors = sum(1 for m in mismatches if m["level"] == "ERROR")
    warns = sum(1 for m in mismatches if m["level"] == "WARN")
    return {"tool": "diff-server-flags", "yaml": yaml_backend(), "files": list(docs),
            "compared": list(MUST_MATCH) + ["disable"], "mismatches": mismatches,
            "summary": {"errors": errors, "warns": warns,
                        "infos": len(mismatches) - errors - warns},
            "ok": errors == 0,
            "source": ["https://docs.k3s.io/cli/server",
                       "https://docs.k3s.io/datastore/ha-embedded"]}


# --------------------------------------------------------------------------- renderers
def render_k6_helmchart(chart_version: str = "4.8.0",
                        namespace: str = "k6-operator-system") -> dict:
    if not CHART_VERSION_RE.match(chart_version or ""):
        raise InputError(f"chart version {chart_version!r} must look like 4.8.0")
    if not DNS_LABEL_RE.match(namespace or ""):
        raise InputError(f"namespace {namespace!r} is not a valid DNS-1123 label")
    text = (
        "# Auto-deploy: copy to /var/lib/rancher/k3s/server/manifests/k6-operator.yaml on ONE\n"
        "# server node (human step). Deleting the file uninstalls the chart.\n"
        "apiVersion: helm.cattle.io/v1\n"
        "kind: HelmChart\n"
        "metadata:\n"
        "  name: k6-operator\n"
        "  namespace: kube-system\n"
        "spec:\n"
        "  repo: https://grafana.github.io/helm-charts\n"
        "  chart: k6-operator\n"
        f"  version: {chart_version}\n"
        f"  targetNamespace: {namespace}\n"
        "  createNamespace: true\n"
        "  valuesContent: |-\n"
        "    # chart values here\n"
    )
    return {"tool": "render-k6-helmchart", "kind": "HelmChart", "chart_version": chart_version,
            "namespace": namespace, "yaml": text}


def render_upgrade_plans(version: str, concurrency: int = 1,
                         namespace: str = "system-upgrade") -> dict:
    if not VERSION_RE.match(version or ""):
        raise InputError(f"version {version!r} must look like v1.37.3+k3s1 (vX.Y.Z+k3sN)")
    if not isinstance(concurrency, int) or isinstance(concurrency, bool) or not 1 <= concurrency <= 50:
        raise InputError("concurrency must be an integer between 1 and 50")
    if not DNS_LABEL_RE.match(namespace or ""):
        raise InputError(f"namespace {namespace!r} is not a valid DNS-1123 label")
    common = (f"  serviceAccountName: system-upgrade\n"
              f"  upgrade:\n    image: rancher/k3s-upgrade\n"
              f"  version: {version}\n")
    text = (
        "# Requires system-upgrade-controller in namespace " + namespace + ".\n"
        "# Servers upgrade first; agent-plan's prepare step waits for server-plan.\n"
        "apiVersion: upgrade.cattle.io/v1\n"
        "kind: Plan\n"
        "metadata:\n  name: server-plan\n"
        f"  namespace: {namespace}\n"
        "spec:\n"
        f"  concurrency: {concurrency}\n"
        "  cordon: true\n"
        "  nodeSelector:\n    matchExpressions:\n"
        "    - key: node-role.kubernetes.io/control-plane\n      operator: In\n"
        "      values: [\"true\"]\n"
        + common +
        "---\n"
        "apiVersion: upgrade.cattle.io/v1\n"
        "kind: Plan\n"
        "metadata:\n  name: agent-plan\n"
        f"  namespace: {namespace}\n"
        "spec:\n"
        f"  concurrency: {concurrency}\n"
        "  cordon: true\n"
        "  nodeSelector:\n    matchExpressions:\n"
        "    - key: node-role.kubernetes.io/control-plane\n      operator: DoesNotExist\n"
        "  prepare:\n    args: [prepare, server-plan]\n    image: rancher/k3s-upgrade\n"
        + common
    )
    return {"tool": "render-upgrade-plans", "version": version, "concurrency": concurrency,
            "namespace": namespace, "yaml": text}


# --------------------------------------------------------------------------- ports
def ports(role: str, ha: str = "none", flannel: str = "vxlan",
          embedded_registry: bool = False) -> dict:
    if role not in ("server", "agent"):
        raise InputError("role must be server or agent")
    if ha not in ("etcd", "external", "none"):
        raise InputError("ha must be etcd, external or none")
    if flannel not in FLANNEL_BACKENDS:
        raise InputError(f"flannel must be one of {', '.join(FLANNEL_BACKENDS)}")
    rows = []
    if role == "server":
        rows.append({"protocol": "TCP", "port": "6443", "source": "agents + servers",
                     "description": "K3s supervisor and Kubernetes API server"})
        if ha == "etcd":
            rows.append({"protocol": "TCP", "port": "2379-2380", "source": "servers",
                         "description": "embedded etcd (HA only)"})
    rows.append({"protocol": "TCP", "port": "10250", "source": "all nodes",
                 "description": "kubelet metrics / API"})
    if flannel == "vxlan":
        rows.append({"protocol": "UDP", "port": "8472", "source": "all nodes",
                     "description": "Flannel VXLAN (never expose publicly)"})
    elif flannel == "wireguard-native":
        rows.append({"protocol": "UDP", "port": "51820", "source": "all nodes",
                     "description": "Flannel WireGuard IPv4"})
        rows.append({"protocol": "UDP", "port": "51821", "source": "all nodes",
                     "description": "Flannel WireGuard IPv6"})
    if embedded_registry:
        rows.append({"protocol": "TCP", "port": "5001", "source": "all nodes",
                     "description": "embedded distributed registry (Spegel) P2P"})
        if role == "agent":
            rows.append({"protocol": "TCP", "port": "6443", "source": "all nodes",
                         "description": "embedded distributed registry (Spegel)"})
    notes = ["Default pod CIDR 10.42.0.0/16 and service CIDR 10.43.0.0/16 must be trusted by "
             "host firewalls (firewalld/ufw).",
             "Loopback-only listeners (6444, 10248, 10249, 10256-10259, 2381, 2382, 10010) need "
             "no firewall rule."]
    if ha == "external":
        notes.append("External datastore: allow servers → DB port on the DB host (not a K3s "
                     "node port).")
    if flannel in ("host-gw", "none"):
        notes.append(f"flannel-backend={flannel}: no overlay port; host-gw needs direct L2, "
                     "none means your CNI's own ports apply.")
    return {"tool": "ports", "role": role, "ha": ha, "flannel": flannel,
            "embedded_registry": embedded_registry, "inbound": rows, "notes": notes,
            "source": "https://docs.k3s.io/installation/requirements"}


# --------------------------------------------------------------------------- CLI
def _print_findings(res: dict) -> None:
    groups = res["files"] if "files" in res and res.get("tool") == "lint-config" else [res]
    for g in groups:
        print(f"== {g['path']}")
        if not g["findings"]:
            print("  clean")
        for x in g["findings"]:
            key = f" [{x['key']}]" if x["key"] else ""
            print(f"  {x['level']:<5}{key} {x['message']}")
    s = res["summary"]
    print(f"summary: {s['errors']} error(s), {s['warns']} warning(s), {s['infos']} info "
          f"(yaml: {res['yaml']})")


def _exit_for(res: dict) -> int:
    return EXIT_OK if res.get("ok", True) else EXIT_FINDINGS


class _Parser(argparse.ArgumentParser):
    def error(self, message: str) -> None:  # usage errors exit 64, not argparse's 2
        self.print_usage(sys.stderr)
        print(f"{self.prog}: error: {message}", file=sys.stderr)
        sys.exit(EXIT_USAGE)


def build_parser() -> argparse.ArgumentParser:
    ap = _Parser(prog="k3s_guard.py", description=__doc__.split("\n\n")[0])
    ap.add_argument("--json", action="store_true", help="emit one JSON object")
    sub = ap.add_subparsers(dest="cmd", required=True, parser_class=_Parser)
    p = sub.add_parser("lint-config", help="lint config.yaml / drop-ins")
    p.add_argument("files", nargs="+")
    p = sub.add_parser("lint-registries", help="lint registries.yaml")
    p.add_argument("file")
    p = sub.add_parser("diff-server-flags", help="compare must-match server flags")
    p.add_argument("files", nargs="+")
    p = sub.add_parser("render-k6-helmchart", help="print k6-operator HelmChart")
    p.add_argument("--chart-version", default="4.8.0")
    p.add_argument("--namespace", default="k6-operator-system")
    p = sub.add_parser("render-upgrade-plans", help="print SUC server+agent Plans")
    p.add_argument("--version", required=True)
    p.add_argument("--concurrency", type=int, default=1)
    p.add_argument("--namespace", default="system-upgrade")
    p = sub.add_parser("ports", help="required inbound ports")
    p.add_argument("--role", required=True, choices=["server", "agent"])
    p.add_argument("--ha", default="none", choices=["etcd", "external", "none"])
    p.add_argument("--flannel", default="vxlan", choices=list(FLANNEL_BACKENDS))
    p.add_argument("--embedded-registry", action="store_true")
    return ap


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        if args.cmd == "lint-config":
            res = lint_config(args.files)
        elif args.cmd == "lint-registries":
            res = lint_registries(args.file)
        elif args.cmd == "diff-server-flags":
            res = diff_server_flags(args.files)
        elif args.cmd == "render-k6-helmchart":
            res = render_k6_helmchart(args.chart_version, args.namespace)
        elif args.cmd == "render-upgrade-plans":
            res = render_upgrade_plans(args.version, args.concurrency, args.namespace)
        else:
            res = ports(args.role, args.ha, args.flannel, args.embedded_registry)
    except InputError as exc:
        if args.json:
            print(json.dumps({"error": str(exc)}))
        else:
            print(f"error: {exc}", file=sys.stderr)
        return EXIT_INPUT

    if args.json:
        print(json.dumps(res, indent=2))
    elif args.cmd in ("render-k6-helmchart", "render-upgrade-plans"):
        sys.stdout.write(res["yaml"])
    elif args.cmd in ("lint-config", "lint-registries"):
        _print_findings(res)
    elif args.cmd == "diff-server-flags":
        print("files: " + ", ".join(res["files"]))
        for m in res["mismatches"]:
            print(f"  {m['level']:<5} {m['key']}: {m['message']}")
            for p, v in m["values"].items():
                print(f"        {p}: {v}")
        if not res["mismatches"]:
            print("  all must-match flags agree")
        print(f"summary: {res['summary']['errors']} error(s), {res['summary']['warns']} warning(s)")
    else:
        print(f"inbound ports for role={res['role']} ha={res['ha']} flannel={res['flannel']}")
        print(f"  {'PROTO':<6}{'PORT':<11}{'SOURCE':<18}DESCRIPTION")
        for r in res["inbound"]:
            print(f"  {r['protocol']:<6}{r['port']:<11}{r['source']:<18}{r['description']}")
        for n in res["notes"]:
            print(f"  note: {n}")
        print(f"  source: {res['source']}")
    return _exit_for(res)


if __name__ == "__main__":
    sys.exit(main())
