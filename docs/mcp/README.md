# MCP servers

Some skills come with an MCP server, and some recommend a third-party one. This page covers how to install both kinds.

- **Repo-owned servers.** The code lives in this repository under `<domain>/<skill>/tools/`, next to the skill's other tools. All eight are read-only stdio servers written in standard-library Python 3.9+, so there are no dependencies to install. When you install a skill with `npx skills add`, its `tools/` directory comes with it, which means the server is already on disk at `~/.claude/skills/<skill>/tools/`.
- **Third-party servers.** These are maintained by their vendors and are **not** copied into this repository. Each one is documented below with the official install command, as the skill that uses it records it.

> Registering an MCP server changes your Claude Code configuration. Run these commands yourself in a terminal, or with `!` inside Claude Code.

## Repo-owned servers

| Server name | Skill | Code | Root env var | Wraps |
|-------------|-------|------|--------------|-------|
| `k6-guard` | [load-tests](../skills/engineering/load-tests.md) | [`engineering/load-tests/tools/k6_mcp_server.py`](../../engineering/load-tests/tools/k6_mcp_server.py) | `K6_GUARD_ROOT` (optional) | `k6_guard.py`, `k6-operator-doctor.sh` |
| `cnab444` | [cnab-444](../skills/file-exchange/cnab-444.md) | [`file-exchange/cnab-444/tools/cnab444_mcp_server.py`](../../file-exchange/cnab-444/tools/cnab444_mcp_server.py) | `CNAB444_ROOT` (optional) | `cnab444.py` (must sit next to the server) |
| `hostinger-guard` | [hostinger](../skills/platform-engineering/hostinger.md) | [`platform-engineering/hostinger/tools/hostinger_mcp_server.py`](../../platform-engineering/hostinger/tools/hostinger_mcp_server.py) | `HOSTINGER_GUARD_ROOT` (**required**) | `hostinger_guard.py`, `hostinger-doctor.sh` |
| `k3s-guard` | [k3s](../skills/platform-engineering/k3s.md) | [`platform-engineering/k3s/tools/k3s_mcp_server.py`](../../platform-engineering/k3s/tools/k3s_mcp_server.py) | `K3S_GUARD_ROOT` (optional, defaults to the working directory) | `k3s_guard.py` |
| `1password-guard` | [1password](../skills/security/1password.md) | [`security/1password/tools/op_mcp_server.py`](../../security/1password/tools/op_mcp_server.py) | `OP_GUARD_ROOT` (optional) | `op_guard.py`, the `op` CLI |
| `openhack-guard` | [openhack](../skills/security/openhack.md) | [`security/openhack/tools/openhack_mcp_server.py`](../../security/openhack/tools/openhack_mcp_server.py) | `OPENHACK_GUARD_ROOT` (optional) | `openhack_guard.py`, the `openhack` CLI |
| `strix-guard` | [strix](../skills/security/strix.md) | [`security/strix/tools/strix_mcp_server.py`](../../security/strix/tools/strix_mcp_server.py) | `STRIX_GUARD_ROOT` (optional) | `strix_guard.py`, the `strix` CLI |
| `auth0-envoy-guard` | [auth0-envoy-authZ-authN](../skills/platform-engineering/auth0-envoy-authZ-authN.md) | [`platform-engineering/auth0-envoy-authZ-authN/tools/auth0_envoy_mcp_server.py`](../../platform-engineering/auth0-envoy-authZ-authN/tools/auth0_envoy_mcp_server.py) | `AUTH0_ENVOY_GUARD_ROOT` (optional) | `auth0_envoy_guard.py` (must sit next to the server) |

The root env var confines file arguments to one directory tree. Point it at the project you work in.

### Where the server file is

Use one of these two locations as `<abs path>` in the commands below:

```bash
# A. from the installed skill (after `npx skills add … --skill <skill> -g`)
~/.claude/skills/<skill>/tools/<server>.py

# B. from a clone of this repository
git clone https://github.com/lurodrisilva/personal-skills.git
$PWD/personal-skills/<domain>/<skill>/tools/<server>.py
```

`claude mcp add` stores the path exactly as you type it, so use an absolute path. Write `$HOME/...` rather than `~/...` inside quotes.

### k6-guard (load-tests)

Tools: `k6_lint_script`, `k6_render_testrun`, `k6_testrun_status`, `k6_summarize`, `k6_compare_summaries`, `k6_operator_doctor`.

```bash
claude mcp add --scope user k6-guard -- \
  python3 "$HOME/.claude/skills/load-tests/tools/k6_mcp_server.py"

# confine file arguments to one project
claude mcp add --scope user k6-guard -e K6_GUARD_ROOT=/abs/project/dir -- \
  python3 "$HOME/.claude/skills/load-tests/tools/k6_mcp_server.py"
```

`k6_operator_doctor` and `k6_testrun_status` need `kubectl` pointed at a cluster.

### cnab444 (cnab-444)

Tools: `cnab444_inspect`, `cnab444_validate`, `cnab444_layout`, `cnab444_codes`, `cnab444_filename`, `cnab444_generate`.

```bash
claude mcp add --scope user cnab444 -e CNAB444_ROOT=/abs/dir/with/remessa/files -- \
  python3 "$HOME/.claude/skills/cnab-444/tools/cnab444_mcp_server.py"
```

The server imports `cnab444.py` from its own directory, so keep the `tools/` directory intact.

### hostinger-guard (hostinger)

Tools: `classify_command`, `scan_config`, `dns_diff`, `mcp_allowlist`, `doctor`.

```bash
claude mcp add --scope user -e HOSTINGER_GUARD_ROOT=/abs/project/dir hostinger-guard -- \
  python3 "$HOME/.claude/skills/hostinger/tools/hostinger_mcp_server.py"
```

`HOSTINGER_GUARD_ROOT` is required. The server exits with status 2 if it is unset, or if it is `/` or `$HOME`. The server never reads or prints the Hostinger API token.

### k3s-guard (k3s)

Tools: `k3s_lint_config`, `k3s_lint_registries`, `k3s_diff_server_flags`, `k3s_ports`, `k3s_render_k6_helmchart`, `k3s_render_upgrade_plans`.

```bash
claude mcp add --scope user k3s-guard -e K3S_GUARD_ROOT=/abs/project/dir -- \
  python3 "$HOME/.claude/skills/k3s/tools/k3s_mcp_server.py"
```

The render tools return manifests as text and never apply them.

### 1password-guard (1password)

Tools: `op_status`, `op_vault_list`, `op_item_list`, `op_item_fields`, `op_reference_check`, `op_environment_names`, `op_scan_env_file`, `op_scan_mcp_config`, `op_scan_tree`.

```bash
claude mcp add --scope user 1password-guard -- \
  python3 "$HOME/.claude/skills/1password/tools/op_mcp_server.py"
```

The server needs the 1Password CLI (`op`) signed in, for example through the desktop-app integration. It returns metadata only (names, fields, references) and never a secret value.

### openhack-guard (openhack)

Tools: `openhack_status`, `openhack_workspace`, `openhack_scans`, `openhack_findings`, `openhack_gate`, `openhack_lint_pentest`, `openhack_scan_config`.

```bash
claude mcp add --scope user openhack-guard -- \
  python3 "$HOME/.claude/skills/openhack/tools/openhack_mcp_server.py"
```

The status and scan-history tools need the `openhack` CLI on `PATH`; the tools that read a saved report or an engagement brief work without it. No tool starts a scan or a pentest, and none returns a secret value or the body of a finding's evidence.

### strix-guard (strix)

Tools: `strix_status`, `strix_runs`, `strix_findings`, `strix_gate`, `strix_lint_scope`, `strix_mcp_lint`, `strix_scan_config`.

```bash
claude mcp add --scope user strix-guard -- \
  python3 "$HOME/.claude/skills/strix/tools/strix_mcp_server.py"
```

No tool starts a scan. `strix_findings` returns titles, severities and locations, never evidence or exploit code. `STRIX_GUARD_ROOT` confines path arguments to one directory; when unset, to the current directory and `~/.strix`.

### auth0-envoy-guard (auth0-envoy-authZ-authN)

Tools: `auth0_envoy_decode_jwt`, `auth0_envoy_openid_config`, `auth0_envoy_probe_endpoint`, `auth0_envoy_lint_policy`.

```bash
claude mcp add --scope user auth0-envoy-guard -e AUTH0_ENVOY_GUARD_ROOT=/abs/dir/with/manifests -- \
  python3 "$HOME/.claude/skills/auth0-envoy-authz-authn/tools/auth0_envoy_mcp_server.py"
```

The installed skill directory is `auth0-envoy-authz-authn` (lowercase, the skill `name`). The server never calls the Auth0 Management API and never writes. Network tools use GET/HEAD/OPTIONS over https only (plain http only on localhost), follow no redirects and cap responses at 1 MiB. Decoded tokens come back as claims with the signature replaced by `<redacted N bytes>`; the token itself is never echoed. `jwks_url` must be a URL, and `auth0_envoy_lint_policy` reads only `.yaml`/`.yml`/`.json` files of at most 2 MiB, inside `AUTH0_ENVOY_GUARD_ROOT` when it is set.

### Smoke-test a repo-owned server

Each server speaks JSON-RPC over stdio. You can check one without Claude Code:

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"smoke","version":"0"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
| K3S_GUARD_ROOT="$PWD" python3 "$HOME/.claude/skills/k3s/tools/k3s_mcp_server.py"
```

The skills that ship a `*-selftest.sh` (`k6-selftest.sh`, `cnab444-selftest.sh`, `hostinger-selftest.sh`, `k3s-selftest.sh`, `op-selftest.sh`, `openhack-selftest.sh`, `strix-selftest.sh`, `auth0-envoy-selftest.sh`) also exercise their server.

## Third-party servers

These are the official commands as each skill records them. Check the vendor's documentation for changes before you rely on them.

| Server | Used by | Install |
|--------|---------|---------|
| Vercel (hosted, OAuth) | [vercel](../skills/platform-engineering/vercel.md) | `claude mcp add --transport http vercel https://mcp.vercel.com`, then authenticate with `/mcp` |
| Hostinger (hosted, OAuth) | [hostinger](../skills/platform-engineering/hostinger.md) | `claude mcp add --transport http hostinger https://mcp.hostinger.com` |
| Hostinger (local) | [hostinger](../skills/platform-engineering/hostinger.md) | `npx -y @hostinger/mcp`, with `HOSTINGER_API_TOKEN` in the server's environment. See the skill for the read-only allow-list |
| 1Password developer docs | [1password](../skills/security/1password.md) | `claude mcp add --transport http 1password-dev https://www.1password.dev/mcp` |
| OpenHack platform (hosted, OAuth, read-only) | [openhack](../skills/security/openhack.md) | `claude mcp add --transport http --scope user openhack https://mcp.openhack.com/mcp` |
| Kapso project MCP | [kapso-whatsapp](../skills/ai/kapso-whatsapp.md) | `claude mcp add --transport http kapso https://api.kapso.ai/mcp --header "Authorization: Bearer $KAPSO_API_KEY"` |
| Grafana k6 (`mcp-k6`) | [load-tests](../skills/engineering/load-tests.md) | `claude mcp add --scope=user --transport=stdio k6 -- docker run --rm -i grafana/mcp-k6` |
| Auth0 MCP server (`@auth0/auth0-mcp-server`) | [auth0-envoy-authZ-authN](../skills/platform-engineering/auth0-envoy-authZ-authN.md) | `npx @auth0/auth0-mcp-server init --client claude-code --read-only` (device-flow login to one tenant; token kept in the OS keychain). **Writes to the tenant by default** (create/update applications, APIs and Actions, deploy Actions, save client credentials to a file), so keep `--read-only` or a `--tools 'auth0_list_*,auth0_get_*'` allowlist. `npx @auth0/auth0-mcp-server logout` removes the token |
| Context7 | [load-tests](../skills/engineering/load-tests.md), [auth0-envoy-authZ-authN](../skills/platform-engineering/auth0-envoy-authZ-authN.md) | `claude mcp add --scope user context7 -- npx -y @upstash/context7-mcp --api-key YOUR_API_KEY` |

Other skills describe more vendor servers, for example Azure MCP, GitHub MCP, Supermemory, Dynatrace, OpenCost, Graphify, the Azure SRE Agent and the Kubernetes MCP servers used by `agentic-k8s-ops`. Each [per-skill page](../README.md#per-skill-pages) lists them with the install command its skill documents.

## Remove or inspect a server

```bash
claude mcp list                     # all servers and their connection status
claude mcp get <server-name>        # one server's command, args and env
claude mcp remove <server-name> -s user
```
