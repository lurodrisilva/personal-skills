# k3s

> Install, operate, upgrade, secure, troubleshoot and load-test a K3s cluster, with k6-operator as the load-test standard.

Skill source: [`platform-engineering/k3s/SKILL.md`](../../../platform-engineering/k3s/SKILL.md) · Skill name: `k3s`

## What gets installed

- The skill `k3s` (`SKILL.md`, `templates/`, `tools/`)
- 6 subagents
- 5 read-only tools
- MCP servers: 1 repo-owned

## Prerequisites

- Linux hosts that meet SKILL.md section A.1 (host requirements); `tools/k3s-preflight.sh` checks them
- `kubectl` and a kubeconfig for the read-only doctor
- Python 3 for `k3s_guard.py` and the MCP server; PyYAML is optional

## Install the skill

```bash
npx skills add lurodrisilva/personal-skills --full-depth --skill k3s -g -a claude-code -y
```

Omit `-g` for a project install. See [Install a skill](../../README.md#1-install-a-skill).

## Install the subagents

| Agent | Role |
|---|---|
| `k3s-ha-datastore-operator` | Datastore choice, HA control plane, etcd snapshots and restore |
| `k3s-installer` | Requirements, install script, config, tokens, registries, uninstall |
| `k3s-loadtest-platform` | Prepare K3s for k6-operator performance tests |
| `k3s-networking-engineer` | CIDRs, flannel, Traefik, CoreDNS, ServiceLB, Helm controller |
| `k3s-troubleshooter` | Logs, join failures, etcd, Helm controller, known environment issues |
| `k3s-upgrade-security-operator` | Upgrades, system-upgrade-controller, rollback, certificates, CIS hardening |

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents
cp personal-skills/.claude/agents/k3s-*.md ~/.claude/agents/
```

Restart Claude Code, or run `/agents`, to load them.

The k3s agents hand test work to the k6 team (`k6-operator-engineer`, `k6-script-author`, `k6-test-strategist`, `k6-results-analyst`, `k6-pipeline-integrator`), which belongs to the `load-tests` skill. They also name `calico-architect`, `k8s-network-fundamentals`, `k8s-workload-troubleshooter`, `k8s-rbac-iam-auditor` and `k8s-cluster-hardener`. Install those from the pages of the skills that own them if you want the hand-offs to resolve.

## Tools

All tools are read-only. Run them from the installed skill directory.

| Tool | What it does |
|---|---|
| `tools/k3s-preflight.sh` | Host preflight; `--role server or agent`, `--ha`, `--flannel` |
| `tools/k3s-doctor.sh` | `kubectl get` only; honours `KUBECONFIG` and `--context` |
| `tools/k3s_guard.py` | `lint-config`, `lint-registries`, `diff-server-flags`, `render-k6-helmchart`, `render-upgrade-plans`, `ports` |
| `tools/k3s_mcp_server.py` | The `k3s-guard` MCP server (stdio) |
| `tools/k3s-selftest.sh` | Offline self-test |

## MCP servers

**Repo-owned: `k3s-guard`.** Tools: `k3s_lint_config`, `k3s_lint_registries`, `k3s_diff_server_flags`, `k3s_ports`, `k3s_render_k6_helmchart`, `k3s_render_upgrade_plans`. Render tools return manifests as text and never apply them. Details in [MCP servers](../../mcp/README.md#k3s-guard-k3s). `K3S_GUARD_ROOT` must be an absolute project directory.

```bash
claude mcp add --scope user k3s-guard -e K3S_GUARD_ROOT=/abs/project/dir -- \
  python3 "$HOME/.claude/skills/k3s/tools/k3s_mcp_server.py"
```

Registering an MCP server changes your Claude Code configuration, so run the command yourself.

## Verify

```bash
npx skills list -g | grep k3s
ls ~/.claude/agents/ | grep -E 'k3s-'
bash ~/.agents/skills/k3s/tools/k3s-selftest.sh
claude mcp list
```

## Update and uninstall

```bash
npx skills update -g
npx skills remove -g -s k3s -y
rm ~/.claude/agents/k3s-*.md
claude mcp remove k3s-guard -s user
```

## References

- [SKILL.md](../../../platform-engineering/k3s/SKILL.md)
- [AGENTS.md](../../../platform-engineering/k3s/AGENTS.md)
- [tools/AGENTS.md](../../../platform-engineering/k3s/tools/AGENTS.md)
- [Installation guide](../../README.md) · [MCP servers](../../mcp/README.md)
