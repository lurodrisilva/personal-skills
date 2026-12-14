#!/usr/bin/env python3
"""hostinger_guard.py — READ-ONLY safety guard for the Hostinger CLI, API tokens and DNS zones.

Library + CLI used by the `hostinger` skill and by the `hostinger-guard` MCP server. It never
runs `hostinger`, never calls the Hostinger API, never writes files, and never prints a token
value (not even a prefix or suffix).

Subcommands (global `--json` switches every subcommand to one JSON object on stdout):
  classify -- <hostinger args...>   risk class of a CLI invocation (no request is sent)
  scan-config [PATH...]             find plaintext Hostinger API tokens in config files
  dns-diff --current F --desired F  offline diff of two DNS zone JSON files
  mcp-allowlist [--format claude|json]  read-only allow-list for the official Hostinger MCP

Exit codes
  classify      0 read-only · 10 mutating · 11 destructive · 12 spends-money
                · 13 returns-secret · 64 usage (no command given)
  scan-config   0 no plaintext token found · 1 plaintext token(s) found · 2 bad input
  dns-diff      0 zones equivalent · 1 differences found · 2 bad input
  mcp-allowlist 0 · 64 bad --server (must match ^[A-Za-z0-9_-]{1,64}$)
  any           64 usage error

classify reads the command path up to `--`: values of the global value flags (--config, --domain,
-o/--format, --jq, --order-id, --username, and `--flag=value` forms) are skipped; a flag of unknown
arity is read both ways and the worse class wins. Exact rules are checked first; help counts only as
the first command word or a -h/--help flag; a generic command is read-only only when its final
command word is a read verb; destructive verbs match inside hyphenated words (bulk-delete-rules).
Only the matched command words are ever displayed — argument values (tokens, passwords) never are.
Unknown commands classify as `mutating` (fail-safe). `--dry-run` is noted ("dry-run: no
request sent") but the underlying class is still reported, because the same command without
`--dry-run` is what a human would approve next.

Sources (fact base, see ../SKILL.md References):
  CLI command tree + flags   https://github.com/hostinger/api-cli/tree/main/docs
  CLI auth / config          https://docs.hostinger.com/api-reference/cli.md
  DNS zone payload           https://developers.hostinger.com/openapi/openapi.json (DNS zone)
  MCP tools / allow-list     https://docs.hostinger.com/getting-started/hostinger-mcp-server.md
"""
from __future__ import annotations

import argparse
import json
import os
import re
import stat
import sys
from pathlib import Path

EXIT_OK = 0
EXIT_FOUND = 1
EXIT_INPUT = 2
EXIT_USAGE = 64

CLASS_EXIT = {
    "read-only": 0,
    "mutating": 10,
    "destructive": 11,
    "spends-money": 12,
    "returns-secret": 13,
}
SEVERITY = ["read-only", "mutating", "returns-secret", "destructive", "spends-money"]


class InputError(Exception):
    """Bad user input (missing / unparsable file, invalid value). Message never holds file content."""


# --------------------------------------------------------------------------- classify

# Exact command paths (tuples of leading words) → (class, reason). Checked first, longest match.
EXACT: dict[tuple[str, ...], tuple[str, str]] = {
    # local commands — no API request
    ("version",): ("read-only", "local: prints the CLI version"),
    ("completion",): ("read-only", "local: prints a shell completion script"),
    ("help",): ("read-only", "local: prints help"),
    ("auth", "status"): ("read-only", "local: shows which credential source is used (masked)"),
    ("auth", "login"): ("mutating", "writes OAuth tokens to ~/.config/hostinger/api-cli/credentials.json"),
    ("auth", "logout"): ("mutating", "removes stored OAuth tokens"),
    ("config", "list"): ("read-only", "local: prints config keys"),
    ("config", "get"): ("read-only", "local: prints one config key"),
    ("config", "path"): ("read-only", "local: prints the config file path"),
    ("config", "set"): ("mutating", "writes ~/.hostinger.yaml"),
    ("config", "unset"): ("mutating", "writes ~/.hostinger.yaml"),
    ("link",): ("mutating", "writes the local project link file"),
    ("unlink",): ("mutating", "removes the local project link file"),
    ("preview",): ("mutating", "creates a preview deployment"),
    ("up",): ("destructive", "deploys and can overwrite live site content"),
    ("deploy",): ("destructive", "deploys and can overwrite live site content"),
    # money
    ("billing", "orders", "create-purchase"): ("spends-money", "places a paid order (no --yes gate)"),
    ("billing", "subscriptions", "renew"): ("spends-money", "renews a subscription and charges the payment method (no --yes gate)"),
    ("billing", "subscriptions", "enable-auto-renewal"): ("spends-money", "enables future automatic charges"),
    ("domains", "portfolio", "purchase"): ("spends-money", "purchases a domain"),
    ("vps", "virtual-machines", "purchase"): ("spends-money", "purchases a VPS"),
    ("domains", "transfer", "start"): ("spends-money", "starts a paid domain transfer"),
    ("domains", "transfer", "claim-free"): ("mutating", "claims a free domain transfer (no charge)"),
    ("domains", "portfolio", "claim-free"): ("mutating", "claims a free domain (no charge)"),
    ("vps", "recovery", "start"): ("mutating", "reboots the VM into recovery mode (--root-password lands in argv / shell history)"),
    ("vps", "recovery", "stop"): ("mutating", "reboots the VM out of recovery mode"),
    ("vps", "ssh-keys", "add-virtual-machine"): ("mutating", "attaches SSH public keys to the VM (grants login access)"),
    ("hosting", "websites", "start-setup"): ("mutating", "alias of `hosting websites create`"),
    # destructive
    ("dns", "records", "update"): ("destructive", "--overwrite defaults to true: replaces every record set whose name+type is in the payload"),
    ("dns", "records", "reset"): ("destructive", "resets the DNS zone to defaults"),
    ("dns", "records", "delete"): ("destructive", "deletes DNS records"),
    ("dns", "records", "add"): ("mutating", "adds DNS records to the zone"),
    ("dns", "snapshots", "restore"): ("destructive", "replaces the whole zone with a snapshot"),
    ("vps", "virtual-machines", "recreate"): ("destructive", "reinstalls the VM and wipes its disk"),
    ("vps", "virtual-machines", "set-root-password"): ("destructive", "changes root password with no --yes gate (can lock out access)"),
    ("vps", "virtual-machines", "set-panel-password"): ("destructive", "changes panel password with no --yes gate"),
    ("vps", "firewall", "replace-all-rules-in-group"): ("destructive", "replaces every rule in the firewall group (no --yes gate)"),
    ("vps", "firewall", "sync"): ("destructive", "pushes firewall rules to the VM, replacing live rules"),
    ("vps", "firewall", "sync-to-all-assigned-v-ms"): ("destructive", "pushes firewall rules to every assigned VM"),
    ("vps", "snapshots", "restore"): ("destructive", "restores a snapshot over the VM disk"),
    ("vps", "backups", "restore"): ("destructive", "restores a backup over the VM disk"),
    ("hosting", "websites", "deploy-static-site-archive"): ("destructive", "overwrites site content"),
    ("hosting", "git", "deploy-website-repository"): ("destructive", "deploys a Git repository over site content"),
    ("managed-apps", "virtual-machines", "set-root-password"): ("destructive", "changes root password with no --yes gate"),
    ("hosting", "nodejs", "replace-environment-variables"): ("destructive", "replaces all environment variables"),
    ("wordpress", "litespeed-cache", "purge-lite-speed"): ("destructive", "purges cache with no confirmation"),
    ("reach", "campaigns", "send"): ("destructive", "sends an email campaign — cannot be undone"),
    ("ecommerce", "orders", "cancel"): ("destructive", "cancels an order (no --yes gate)"),
    # secret-returning
    ("domains", "portfolio", "authorization-code"): ("returns-secret", "prints the domain EPP/transfer authorization code"),
    ("wordpress", "installations", "jwt-token"): ("returns-secret", "prints a WordPress installation JWT"),
    ("gpu", "instances", "credentials"): ("returns-secret", "prints GPU instance credentials"),
    ("ai-router", "api-keys", "reveal"): ("returns-secret", "prints an AI Router API key"),
    ("ai-router", "api-keys", "create"): ("returns-secret", "creates and prints a new API key"),
    ("ai-router", "api-keys", "rotate"): ("returns-secret", "rotates and prints an API key"),
    ("mail", "api-tokens", "create"): ("returns-secret", "creates and prints a mail API token"),
    ("hosting", "databases", "phpmyadmin-link"): ("returns-secret", "prints an authenticated phpMyAdmin link"),
    ("hosting", "files", "website-content"): ("returns-secret", "prints site files (may include wp-config.php / .env secrets)"),
    # effectively read-only POSTs
    ("dns", "records", "validate"): ("read-only", "validates a zone payload; changes nothing"),
    ("domains", "availability"): ("read-only", "availability lookup; changes nothing"),
}

READ_VERBS = {"list", "get", "show", "info", "view", "status", "search", "check", "validate", "describe"}
READ_PREFIXES = ("list-", "get-", "show-", "suggest")
DESTRUCTIVE_WORDS = ("deploy", "delete", "remove", "destroy", "uninstall", "purge", "clear", "reset",
                     "restore", "recreate", "replace", "wipe", "cancel", "disable", "revoke", "deactivate")
SECRET_WORDS = ("credentials", "authorization-code", "auth-code", "reveal", "jwt", "rotate-secret",
                "regenerate-secret", "regenerate", "phpmyadmin-link")
MONEY_WORDS = ("purchase", "renew", "buy", "order-create")
WORD = re.compile(r"^[a-z][a-z0-9-]*$")
MAX_DEPTH = 3  # the deepest v9.5.1 command path is `group subgroup verb`

# Global flags that take a value (`hostinger --help`, v9.5.1). Their value is never a command word.
GLOBAL_VALUE_FLAGS = {"--config", "--domain", "-o", "--format", "--jq", "--order-id", "--username"}
# Flags known to be boolean (`--flag[=true|false]`): they never consume the next argument.
BOOL_FLAGS = {"--dry-run", "--no-input", "--verbose", "--yes", "-y", "--wait", "--all", "-h", "--help",
              "-v", "--version", "--overwrite", "--show"}
# Per-command flags known to take a value (documented in ../SKILL.md / the CLI docs).
CMD_VALUE_FLAGS = {"--zone", "--wait-timeout", "--page", "--per-page", "--period", "--keys", "--source",
                   "--source-detail", "--port", "--protocol", "--template", "--template-id", "--name",
                   "--item-id", "--items", "--data", "--root-password", "--password", "--panel-password",
                   "--hostname", "--payment-method-id", "--archive", "--repository"}
# Keys / flags whose value is a secret: the value is consumed (never a command word) and never shown.
SECRET_KEY = re.compile(r"(token|password|passwd|secret|api[-_]?key|credential)", re.IGNORECASE)
# Cobra aliases (v9.5.1): normalised before lookup so an alias cannot dodge an exact rule.
ALIASES = {("vps", "vm"): ("vps", "virtual-machines")}


def _bool_flag(flags: list[str], name: str) -> bool | None:
    """Cobra bool flag: `--x` / `--x=true` → True, `--x=false` → False; a separate word is NOT its value."""
    val = None
    for f in flags:
        if f == name:
            val = True
        elif f.startswith(name + "="):
            val = f.split("=", 1)[1].strip().lower() not in ("false", "0", "f")
    return val


def _takes_value(flag: str) -> bool | None:
    """True / False when known, None when unknown (both readings are then classified)."""
    if "=" in flag or (flag.startswith("-") and not flag.startswith("--") and len(flag) > 2):
        return False  # `--flag=value` or `-ojson`: value is attached
    if flag in GLOBAL_VALUE_FLAGS or flag in CMD_VALUE_FLAGS:
        return True
    if flag in BOOL_FLAGS:
        return False  # checked before SECRET_KEY: a boolean like `--show-password` must not swallow a command word
    if SECRET_KEY.search(flag):
        return True   # unknown secret-like flag: assume it carries a value so the value is never read as a command
    return None


def _command_path(args: list[str], unknown_takes_value: bool) -> tuple[list[str], list[str]]:
    """(command words, flags) read up to `--`. Stops at the first word that is not a command word."""
    path: list[str] = []
    flags: list[str] = []
    done = False
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--":
            break
        if a.startswith("-") and len(a) > 1:
            flags.append(a)
            tv = _takes_value(a)
            if tv or (tv is None and unknown_takes_value):
                i += 1  # skip the value, whatever it looks like (pflag consumes it even if it starts with -)
        elif not done:
            if WORD.match(a) and len(path) < MAX_DEPTH:
                path.append(a)
                if path[:2] == ["config", "set"] and len(path) == 3 and SECRET_KEY.search(a):
                    done = True  # `config set api_token VALUE`: the value after a secret key is never a command
                    i += 1       # and it is consumed so it can never be shown
            else:
                done = True
        i += 1
    path = [w[:-len("-deprecated")] if w.endswith("-deprecated") else w for w in path]
    for alias, real in ALIASES.items():
        if tuple(path[:len(alias)]) == alias:
            path = list(real) + path[len(alias):]
    return path, flags


def _is_help(path: list[str], flags: list[str]) -> bool:
    if path[:1] == ["help"]:
        return True
    return _bool_flag(flags, "--help") is True or "-h" in flags


def _classify_path(path: list[str], flags: list[str], notes: list[str]) -> tuple[str, str, str, str]:
    """→ (class, reason, rule, displayed command). Only matched command words are ever displayed."""
    if path[:1] == ["link"] and _bool_flag(flags, "--show"):
        return "read-only", "local: shows the current project link", "exact:link --show", "link"
    for n in (3, 2, 1):
        key = tuple(path[:n])
        if len(key) == n and key in EXACT:
            cls, reason = EXACT[key]
            shown = " ".join(key)
            if key == ("dns", "records", "update"):
                if _bool_flag(flags, "--overwrite") is False:
                    return ("mutating", "--overwrite=false appends/updates records without dropping existing ones",
                            "exact:dns records update --overwrite=false", shown)
                notes.append("snapshot first (dns snapshots list) and preview with `hostinger_guard.py dns-diff`")
            if _is_help(path, flags) and cls != "read-only":
                notes.append("--help is present (the CLI would only print help); the class shown is for the "
                             "command itself")
            return cls, reason, "exact:" + shown, shown
    shown = " ".join(path)
    if _is_help(path, flags):
        return "read-only", "local: prints help, sends no request", "help", shown
    tail = path[1:]
    found: list[tuple[str, str]] = []
    for w in tail:
        parts = w.split("-")
        if any(m in w for m in MONEY_WORDS):
            found.append(("spends-money", f"verb `{w}` buys or renews"))
        elif w.startswith("transfer") or (path[:1] == ["domains"] and "transfer" in w):
            found.append(("spends-money", f"`{w}`: domain transfers are paid"))
        elif any(d in parts for d in DESTRUCTIVE_WORDS):
            found.append(("destructive", f"verb `{w}` deletes, replaces or restores state"))
        elif any(s in w for s in SECRET_WORDS) or (w == "login" and path[:1] in (["wordpress"], ["hosting"])):
            found.append(("returns-secret", f"`{w}` returns a credential or a secret-bearing value"))
    if path[:1] == ["domains"] and len(path) > 1 and path[1].startswith("transfer") and tail \
            and (tail[-1] in READ_VERBS or tail[-1].startswith(READ_PREFIXES)):
        found = [f for f in found if f[0] != "spends-money"]
    if found:
        cls, reason = max(found, key=lambda f: SEVERITY.index(f[0]))
        return cls, reason, "generic-verb", shown
    leaf = path[-1] if path else ""
    if len(path) >= 2 and (leaf in READ_VERBS or leaf.startswith(READ_PREFIXES)):
        return "read-only", f"final verb `{leaf}` is a GET/read", "generic-read", shown
    return "mutating", "unknown command — treated as mutating (fail-safe)", "fail-safe", shown


def classify(argv: list[str]) -> dict:
    args = list(argv)
    if args and args[0] == "--":
        args = args[1:]
    if args and os.path.basename(args[0]) in ("hostinger", "hapi"):
        args = args[1:]
    if not args:
        raise InputError("classify needs a hostinger command after `--`")
    notes: list[str] = []
    # Flags whose arity is unknown are read both ways; the worst class wins (fail-safe).
    readings = [_command_path(args, False), _command_path(args, True)]
    flags = readings[0][1]
    dry = _bool_flag(flags, "--dry-run") is True
    if dry:
        notes.append("dry-run: no request sent (class shown is for the same command without --dry-run)")

    def out(cls: str, reason: str, rule: str, shown: str) -> dict:
        return {"command": shown, "class": cls, "reason": reason, "rule": rule,
                "dry_run": bool(dry), "notes": notes, "exit_code": CLASS_EXIT[cls]}

    if not any(p for p, _ in readings):
        if _is_help([], flags):
            return out("read-only", "local: prints help, sends no request", "help", "")
        if "-v" in flags or _bool_flag(flags, "--version"):
            return out("read-only", "local: prints the CLI version", "version", "")
        # A bare word that cannot be a flag's value (no `-x`/`--flag` without `=` right before it)
        # is an unrecognised command word: fail safe instead of reporting "no command".
        if any(not a.startswith("-") and (i == 0 or not args[i - 1].startswith("-") or "=" in args[i - 1])
               for i, a in enumerate(args) if a != "--"):
            return out("mutating", "unrecognised command word — treated as mutating (fail-safe)", "fail-safe", "")
        raise InputError("classify needs a hostinger command after `--`")
    results = []
    for path, fl in readings:
        if not path:  # every word was a flag value in this reading: nothing to run → fail-safe
            results.append(("mutating", "unknown command — treated as mutating (fail-safe)", "fail-safe", ""))
            continue
        rnotes: list[str] = []
        results.append(_classify_path(path, fl, rnotes) + (rnotes,))
    best = max(results, key=lambda r: SEVERITY.index(r[0]))
    if len(best) > 4:
        notes.extend(best[4])
    if len({r[0] for r in results}) > 1:
        notes.append("a flag of unknown arity was read both ways; the worse class is reported")
    return out(best[0], best[1], best[2], best[3])


# --------------------------------------------------------------------------- scan-config

TOKEN_KEYS = ("HOSTINGER_API_TOKEN", "HAPI_API_TOKEN", "HOSTINGER_TOKEN", "HAPI_TOKEN", "API_TOKEN")
_TOKEN_KEYS_LOW = {k.lower() for k in TOKEN_KEYS}  # keys match case-insensitively (api_token, Api_Token, ...)
GENERIC_KEYS = {"api_token"}  # generic name: high confidence only inside a Hostinger file / config block
PLACEHOLDER = re.compile(
    r"^(\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*|\{env:[^}]*\}|op://.*|<[^>]*>|~|null|none|true|false)$",
    re.IGNORECASE)
PLACEHOLDER_WORDS = ("your", "xxx", "changeme", "change-me", "placeholder", "example", "redacted",
                     "dummy", "replace", "token_here", "todo", "tbd", "fixme", "...", "****")
MAX_READ_BYTES = 8 << 20  # per-file read cap (the MCP server lowers it to 1 MiB)
CONFINE_ROOT: Path | None = None  # set by the MCP server: every file read must stay inside it


def _is_placeholder(value: str) -> bool:
    """Empty / very short values, ${VAR}-style references and obvious filler words are placeholders.
    Anything else of 4+ characters counts as a possible real token (fail-safe: report it)."""
    v = value.strip().strip("'\"").strip()
    if len(v) < 4 or PLACEHOLDER.match(v):
        return True
    low = v.lower()
    if any(w in low for w in PLACEHOLDER_WORDS):
        return True
    return len(set(v)) <= 2


def default_scan_paths() -> list[Path]:
    home = Path.home()
    return [
        home / ".hostinger.yaml",
        home / ".hapi.yaml",
        home / ".claude.json",
        Path.cwd() / ".mcp.json",
        home / "Library" / "Application Support" / "Claude" / "claude_desktop_config.json",
        home / ".config" / "Claude" / "claude_desktop_config.json",
        home / ".cursor" / "mcp.json",
        Path.cwd() / ".env",
    ]


def _mode_info(st_mode: int) -> tuple[str, bool]:
    m = stat.S_IMODE(st_mode)
    return oct(m), bool(m & (stat.S_IRWXG | stat.S_IRWXO))


def _read_capped(p: Path, label: str) -> tuple[bytes, int]:
    """Open once (symlinks resolved first, then O_NOFOLLOW so the final component cannot be swapped),
    check the open descriptor (regular file, size cap, inside CONFINE_ROOT, same inode as the
    resolved path) and read at most MAX_READ_BYTES. → (content, st_mode). Raises InputError/OSError."""
    real = os.path.realpath(p)
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    fd = os.open(real, flags)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise InputError(f"{label}: not a regular file")
        if CONFINE_ROOT is not None:
            root = str(CONFINE_ROOT)
            again = os.path.realpath(p)
            if not (again == root or again.startswith(root.rstrip(os.sep) + os.sep)):
                raise InputError(f"{label}: outside HOSTINGER_GUARD_ROOT")
            st2 = os.stat(again)
            if (st2.st_dev, st2.st_ino) != (st.st_dev, st.st_ino):
                raise InputError(f"{label}: file changed while being opened")
        if st.st_size > MAX_READ_BYTES:
            raise InputError(f"{label}: file larger than {MAX_READ_BYTES} bytes")
        chunks, left = [], MAX_READ_BYTES + 1
        while left > 0:
            b = os.read(fd, min(left, 1 << 16))
            if not b:
                break
            chunks.append(b)
            left -= len(b)
        data = b"".join(chunks)
        if len(data) > MAX_READ_BYTES:
            raise InputError(f"{label}: file larger than {MAX_READ_BYTES} bytes")
        return data, st.st_mode
    finally:
        os.close(fd)


def _walk_json(node, path: str, hits: list[dict], ctx_hostinger: bool) -> None:
    if isinstance(node, dict):
        blob = json.dumps(node)[:4096].lower() if not ctx_hostinger else ""
        here = ctx_hostinger or "hostinger" in path.lower() or "hostinger" in blob
        for k, v in node.items():
            sub = f"{path}.{k}" if path else str(k)
            kl = str(k).lower()
            if isinstance(v, str) and kl in _TOKEN_KEYS_LOW and not _is_placeholder(v):
                hits.append({"key": k, "location": "$." + sub,
                             "confidence": "low" if (kl in GENERIC_KEYS and not here) else "high"})
            elif isinstance(v, str) and k.lower() == "authorization" and here \
                    and v.lower().startswith("bearer ") and not _is_placeholder(v[7:]):
                hits.append({"key": k, "location": "$." + sub, "confidence": "high"})
            else:
                _walk_json(v, sub, hits, here)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            _walk_json(v, f"{path}[{i}]", hits, ctx_hostinger)


# `KEY=v`, `export KEY=v`, `key: v` (any case, any YAML indentation), dotted `hostinger.api_token: v`.
LINE_RE = re.compile(
    r"""^\s*(?:export\s+)?["']?(?:[A-Za-z0-9_-]+\.)*(?P<key>""" + "|".join(TOKEN_KEYS) +
    r""")["']?\s*[:=]\s*(?P<val>.*)$""", re.IGNORECASE)


def _scan_lines(text: str, hits: list[dict], hostinger_file: bool) -> None:
    for n, line in enumerate(text.splitlines(), 1):
        m = LINE_RE.match(line)
        if not m:
            continue
        val = m.group("val").strip().rstrip(",")
        if val[:1] in ("'", '"'):
            q = val[0]
            val = val[1:].split(q, 1)[0]
        else:
            val = val.split(" #", 1)[0].strip()
        if not val or _is_placeholder(val):
            continue
        k = m.group("key")
        ctx = hostinger_file or "hostinger" in line.lower()
        hits.append({"key": k, "location": f"line {n}",
                     "confidence": "low" if (k.lower() in GENERIC_KEYS and not ctx) else "high"})


def scan_file(p: Path, explicit: bool) -> dict | None:
    if not p.exists():
        if explicit:
            raise InputError(f"{p}: file not found")
        return None
    try:
        raw, st_mode = _read_capped(p, str(p))
    except InputError as exc:
        if explicit:
            raise
        return {"file": str(p), "error": str(exc).split(": ", 1)[-1], "findings": []}
    except OSError as exc:
        return {"file": str(p), "error": f"cannot read ({exc.strerror})", "findings": []}
    mode, loose = _mode_info(st_mode)
    text = raw.decode("utf-8", errors="replace")
    hits: list[dict] = []
    notes: list[str] = []
    hostinger_file = "hostinger" in p.name.lower() or "hapi" in p.name.lower()
    if p.suffix == ".json":
        try:
            _walk_json(json.loads(text), "", hits, hostinger_file)
        except json.JSONDecodeError as exc:  # message carries line/col only, never content
            notes.append(f"JSON parse error at line {exc.lineno} column {exc.colno}; fell back to line scan")
            _scan_lines(text, hits, hostinger_file)
    else:
        _scan_lines(text, hits, hostinger_file)
    res = {"file": str(p), "mode": mode, "group_or_other_access": loose, "findings": hits, "notes": notes}
    if loose and hits:
        notes.append("file is readable by group/other — chmod 600 and move the token to a secret manager")
    return res


def scan_config(paths: list[str] | None) -> dict:
    explicit = bool(paths)
    targets = [Path(x).expanduser() for x in paths] if paths else default_scan_paths()
    files, skipped = [], []
    for t in targets:
        r = scan_file(t, explicit)
        if r is None:
            skipped.append(str(t))
        else:
            files.append(r)
    total = sum(len(f["findings"]) for f in files)
    return {"files": files, "absent": skipped, "summary": {"plaintext_tokens": total},
            "advice": ("Move tokens to the environment via a secret manager (e.g. `op run`), "
                       "reference them as ${HOSTINGER_API_TOKEN} in MCP configs, then rotate "
                       "the exposed token in hPanel." if total else "no plaintext Hostinger token found"),
            "exit_code": EXIT_FOUND if total else EXIT_OK}


# --------------------------------------------------------------------------- dns-diff

def _load_zone(path: str) -> dict[tuple[str, str], dict]:
    p = Path(path).expanduser()
    try:
        data = json.loads(_read_capped(p, path)[0].decode("utf-8"))
    except FileNotFoundError:
        raise InputError(f"{path}: file not found") from None
    except UnicodeDecodeError:
        raise InputError(f"{path}: not UTF-8 text") from None
    except json.JSONDecodeError as exc:
        raise InputError(f"{path}: JSON parse error at line {exc.lineno} column {exc.colno}") from None
    except OSError as exc:
        raise InputError(f"{path}: cannot read ({exc.strerror})") from None
    if isinstance(data, dict):
        for k in ("zone", "data", "records"):
            if isinstance(data.get(k), list):
                data = data[k]
                break
    if not isinstance(data, list):
        raise InputError(f"{path}: expected a list of record sets [{{name,type,ttl,records:[{{content}}]}}] "
                         "or an object with a `zone` list")
    zone: dict[tuple[str, str], dict] = {}
    for i, rs in enumerate(data):
        if not isinstance(rs, dict) or "type" not in rs or "name" not in rs:
            raise InputError(f"{path}: entry {i} needs `name` and `type`")
        name = str(rs["name"]).strip().rstrip(".").lower() or "@"
        rtype = str(rs["type"]).strip().upper()
        recs = rs.get("records", [])
        if not isinstance(recs, list):
            raise InputError(f"{path}: entry {i} `records` must be a list")
        contents, disabled = set(), set()
        for r in recs:
            c = r.get("content") if isinstance(r, dict) else r
            if c is None:
                raise InputError(f"{path}: entry {i} has a record without `content`")
            # disabled records are kept (flagged): an overwrite deletes them too
            (disabled if isinstance(r, dict) and r.get("is_disabled") else contents).add(str(c).strip())
        ttl = rs.get("ttl")
        key = (name, rtype)
        if key in zone:
            zone[key]["contents"] |= contents
            zone[key]["disabled"] |= disabled
        else:
            zone[key] = {"ttl": ttl, "contents": contents, "disabled": disabled}
    return zone


def dns_diff(current: str, desired: str) -> dict:
    cur, des = _load_zone(current), _load_zone(desired)
    adds, changes, removals = [], [], []
    def flat(z: dict) -> list[str]:  # enabled contents, then disabled ones flagged ` [disabled]`
        return sorted(z["contents"]) + [c + " [disabled]" for c in sorted(z["disabled"])]

    for key in sorted(set(des) - set(cur)):
        adds.append({"name": key[0], "type": key[1], "ttl": des[key]["ttl"], "contents": flat(des[key])})
    for key in sorted(set(cur) - set(des)):
        removals.append({"name": key[0], "type": key[1], "ttl": cur[key]["ttl"], "contents": flat(cur[key])})
    disabled_dropped = 0
    for key in sorted(set(cur) & set(des)):
        c, d = cur[key], des[key]
        if c["contents"] != d["contents"] or c["disabled"] != d["disabled"] or \
                (d["ttl"] is not None and c["ttl"] != d["ttl"]):
            want = d["contents"] | d["disabled"]
            dis_drop = sorted(c["disabled"] - want)
            disabled_dropped += len(dis_drop)
            changes.append({"name": key[0], "type": key[1], "ttl": {"current": c["ttl"], "desired": d["ttl"]},
                            "add": sorted(d["contents"] - c["contents"]) +
                                   [x + " [disabled]" for x in sorted(d["disabled"] - c["disabled"])],
                            "drop": sorted(c["contents"] - want) + [x + " [disabled]" for x in dis_drop]})
    warnings = []
    if any(ch["drop"] for ch in changes):
        warnings.append("`dns records update` with the default --overwrite=true replaces each record set whose "
                        "name+type is in the payload: contents listed under `drop` WILL be deleted. "
                        "With --overwrite=false they are kept (append/update only).")
    if disabled_dropped:
        warnings.append(f"{disabled_dropped} disabled record(s) (`is_disabled: true`, flagged [disabled]) are "
                        "not in the desired payload: an overwrite deletes them as well.")
    if removals:
        warnings.append("record sets under `removals` are not in the desired payload: `update` leaves them "
                        "untouched; deleting them needs `dns records delete` (destructive).")
    if adds or changes or removals:
        warnings.append("take a snapshot first (`hostinger dns snapshots list <domain>`); rollback is "
                        "`hostinger dns snapshots restore <domain> <id> --yes`.")
    differ = bool(adds or changes or removals)
    return {"current": current, "desired": desired, "adds": adds, "changes": changes, "removals": removals,
            "warnings": warnings,
            "summary": {"adds": len(adds), "changes": len(changes), "removals": len(removals)},
            "exit_code": EXIT_FOUND if differ else EXIT_OK}


# --------------------------------------------------------------------------- mcp-allowlist

MCP_READ_TOOLS = ["search", "execute-read", "multi-execute-read"]
MCP_WRITE_TOOLS = ["execute-write", "execute-destructive", "multi-execute-write", "multi-execute-destructive"]


SERVER_NAME = re.compile(r"^[A-Za-z0-9_-]{1,64}$")


def mcp_allowlist(fmt: str, server: str = "hostinger") -> dict:
    if not SERVER_NAME.match(server or ""):
        raise InputError("--server must match ^[A-Za-z0-9_-]{1,64}$")
    allow = [f"mcp__{server}__{t}" for t in MCP_READ_TOOLS]
    ask = [f"mcp__{server}__{t}" for t in MCP_WRITE_TOOLS]
    snippet = {"permissions": {"allow": allow, "ask": ask}}
    return {"server": server, "format": fmt, "read_only_tools": MCP_READ_TOOLS, "gated_tools": MCP_WRITE_TOOLS,
            "claude_settings": snippet,
            "note": ("Official MCP `@hostinger/mcp`: only search / execute-read / multi-execute-read are "
                     "read-only. Keep write/destructive tools under `ask` (or `deny`) and never auto-approve them. "
                     "Pass the token via env ${HOSTINGER_API_TOKEN}, not a literal."),
            "exit_code": EXIT_OK}


# --------------------------------------------------------------------------- CLI

class _Parser(argparse.ArgumentParser):
    def error(self, message: str) -> None:  # usage errors exit 64, not argparse's 2
        self.print_usage(sys.stderr)
        print(f"{self.prog}: error: {message}", file=sys.stderr)
        sys.exit(EXIT_USAGE)


def build_parser() -> argparse.ArgumentParser:
    ap = _Parser(prog="hostinger_guard.py", description=__doc__.split("\n", 1)[0],
                 formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__.split("\n", 2)[2])
    ap.add_argument("--json", action="store_true", help="emit one JSON object")
    sub = ap.add_subparsers(dest="cmd", parser_class=_Parser)
    sub.required = True
    p = sub.add_parser("classify", help="classify a hostinger CLI command (pass it after --)")
    p.add_argument("--json", action="store_true", dest="json_sub", help=argparse.SUPPRESS)
    p.add_argument("cmdargs", nargs=argparse.REMAINDER)
    p = sub.add_parser("scan-config", help="find plaintext Hostinger tokens (names/locations only)")
    p.add_argument("--json", action="store_true", dest="json_sub", help=argparse.SUPPRESS)
    p.add_argument("paths", nargs="*")
    p = sub.add_parser("dns-diff", help="offline diff of two DNS zone JSON files")
    p.add_argument("--json", action="store_true", dest="json_sub", help=argparse.SUPPRESS)
    p.add_argument("--current", required=True)
    p.add_argument("--desired", required=True)
    p = sub.add_parser("mcp-allowlist", help="read-only allow-list for the Hostinger MCP")
    p.add_argument("--json", action="store_true", dest="json_sub", help=argparse.SUPPRESS)
    p.add_argument("--format", choices=["claude", "json"], default="claude")
    p.add_argument("--server", default="hostinger", help="MCP server name in your config (default hostinger)")
    return ap


def _print_text(cmd: str, res: dict) -> None:
    if cmd == "classify":
        print(f"{res['class']}: {res['command']}")
        print(f"  reason: {res['reason']}")
        for n in res["notes"]:
            print(f"  note: {n}")
    elif cmd == "scan-config":
        for f in res["files"]:
            if f.get("error"):
                print(f"{f['file']}: {f['error']}")
                continue
            tag = " (group/other readable)" if f["group_or_other_access"] else ""
            print(f"{f['file']}  mode {f['mode']}{tag}")
            for h in f["findings"]:
                print(f"  PLAINTEXT TOKEN  key={h['key']}  at {h['location']}  confidence={h['confidence']}")
            for n in f["notes"]:
                print(f"  note: {n}")
            if not f["findings"]:
                print("  ok: no plaintext token")
        for a in res["absent"]:
            print(f"{a}: absent")
        print(f"summary: {res['summary']['plaintext_tokens']} plaintext token(s). {res['advice']}")
    elif cmd == "dns-diff":
        for a in res["adds"]:
            print(f"+ ADD     {a['name']} {a['type']} ttl={a['ttl']} {a['contents']}")
        for c in res["changes"]:
            print(f"~ CHANGE  {c['name']} {c['type']} ttl {c['ttl']['current']}->{c['ttl']['desired']}"
                  f" add={c['add']} drop={c['drop']}")
        for r in res["removals"]:
            print(f"- REMOVE  {r['name']} {r['type']} ttl={r['ttl']} {r['contents']}")
        for w in res["warnings"]:
            print(f"WARNING: {w}")
        s = res["summary"]
        print(f"summary: {s['adds']} add(s), {s['changes']} change(s), {s['removals']} removal(s)")
    else:
        if res["format"] == "json":
            print(json.dumps({"allow": res["claude_settings"]["permissions"]["allow"],
                              "ask": res["claude_settings"]["permissions"]["ask"]}, indent=2))
        else:
            print(json.dumps(res["claude_settings"], indent=2))
        print(f"# {res['note']}", file=sys.stderr)


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    as_json = args.json or getattr(args, "json_sub", False)
    try:
        if args.cmd == "classify":
            res = classify(args.cmdargs)
        elif args.cmd == "scan-config":
            res = scan_config(args.paths)
        elif args.cmd == "dns-diff":
            res = dns_diff(args.current, args.desired)
        else:
            res = mcp_allowlist(args.format, args.server)
    except InputError as exc:
        code = EXIT_USAGE if args.cmd in ("classify", "mcp-allowlist") else EXIT_INPUT
        if as_json:
            print(json.dumps({"error": str(exc), "exit_code": code}))
        else:
            print(f"error: {exc}", file=sys.stderr)
        return code
    if as_json:
        print(json.dumps(res, indent=2))
    else:
        _print_text(args.cmd, res)
    return res["exit_code"]


if __name__ == "__main__":
    sys.exit(main())
