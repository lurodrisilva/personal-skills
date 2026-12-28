# Installation guide

How to install the skills in this repository, the Claude Code subagents that ship with them, and the MCP servers they use.

- **[MCP servers](mcp/README.md)**: the eight read-only MCP servers whose code lives in this repository, plus the third-party MCP servers that some skills recommend.
- **Per-skill pages**: one page per skill under [`skills/<domain>/<skill>.md`](#per-skill-pages). Each page covers what gets installed, prerequisites, the install command, subagents, tools, MCP servers, verification, update and removal.

## What a skill install contains

| Piece | Where it lives in this repo | How it reaches Claude Code |
|-------|-----------------------------|----------------------------|
| Skill (`SKILL.md` + `tools/`, `templates/`, `references/` when present) | `<domain>/<skill>/` | `npx skills add …` copies the whole skill directory |
| Subagents | `.claude/agents/<agent>.md` | Copy into `~/.claude/agents/` (user) or `<project>/.claude/agents/` (project). The `skills` CLI does **not** install agents |
| Repo-owned MCP servers | `<domain>/<skill>/tools/*_mcp_server.py` | `claude mcp add …` pointing at the installed copy or at a clone |
| Third-party MCP servers | Not vendored. Each is documented with its official install command | `claude mcp add …` |

## Prerequisites

- [Claude Code](https://docs.claude.com/en/docs/claude-code/overview)
- Node.js 18+ (for `npx skills`)
- `git` (only to install subagents from a clone or to run MCP servers from a clone)
- Python 3.9+ for the repo-owned MCP servers and Python tools. They use only the standard library, so there is nothing to `pip install`.
- Each skill page lists the CLIs that skill's tools expect (for example `kubectl`, `az`, `gh`, `op`).

## 1. Install a skill

Skills are installed with the [`skills`](https://github.com/vercel-labs/skills) CLI. This repository nests skills under domain directories, so `--full-depth` is **required**. Without it the CLI finds only the root of the repository.

```bash
# list every skill the CLI can see in this repo
npx skills add lurodrisilva/personal-skills --full-depth --list

# install one skill for Claude Code, user-wide (-g), non-interactive (-y)
npx skills add lurodrisilva/personal-skills --full-depth --skill <skill-name> -g -a claude-code -y
```

`<skill-name>` is the `name:` in the skill's frontmatter. It matches the directory name except for these four:

| Directory | Skill name |
|-----------|------------|
| `engineering/dotnet-hex-clean` | `dotnet-clean-arch` |
| `platform-engineering/auth0-envoy-authZ-authN` | `auth0-envoy-authz-authn` |
| `platform-engineering/auth0-kong-authZ-authN` | `auth0-kong-authz-authn` |
| `platform-engineering/azure-pg-flex` | `azure-pg-flex-observability` |

With `-g` the skill is written to `~/.agents/skills/<skill-name>/` and symlinked from `~/.claude/skills/<skill-name>/`. Omit `-g` to install it into the current project instead.

Manage installed skills:

```bash
npx skills list -g                        # what is installed
npx skills update -g                      # pull the latest version of every installed skill
npx skills remove -g -s <skill-name> -y   # uninstall
```

**Manual alternative.** Clone the repository and copy or symlink the skill directory:

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
ln -s "$PWD/personal-skills/platform-engineering/k3s" ~/.claude/skills/k3s
```

## 2. Install the subagents

Many skills split their work into phases, and each phase is owned by a Claude Code subagent defined in [`.claude/agents/`](../.claude/agents/). Each skill page lists its agents. Install them from a clone:

```bash
git clone https://github.com/lurodrisilva/personal-skills.git
mkdir -p ~/.claude/agents

# the agents for one skill (example: k3s)
cp personal-skills/.claude/agents/k3s-*.md ~/.claude/agents/

# or every agent in the repository
cp personal-skills/.claude/agents/*.md ~/.claude/agents/
```

Copy into `<project>/.claude/agents/` instead to scope the agents to one project. Some agents are shared by several skills (for example the `k8s-*` and `k6-*` agents). Copying the same file twice is harmless. Restart Claude Code, or run `/agents`, to load new agents.

## 3. Install the MCP servers

See **[mcp/README.md](mcp/README.md)**. In short, the eight repo-owned servers are registered with:

```bash
claude mcp add --scope user [-e VAR=/abs/dir] <server-name> -- python3 <abs path to *_mcp_server.py>
```

Registering an MCP server changes your Claude Code configuration, so run it yourself.

## 4. Verify

```bash
npx skills list -g          # skill is listed
ls ~/.claude/agents/        # agents are present
claude mcp list             # MCP servers are registered and connected
```

In Claude Code, `/agents` lists the subagents and `/mcp` shows the status of each MCP server.

## Per-skill pages

### AI

- [bedrock-python](skills/ai/bedrock-python.md)
- [graphify](skills/ai/graphify.md)
- [hermes-agent](skills/ai/hermes-agent.md)
- [kapso-whatsapp](skills/ai/kapso-whatsapp.md)
- [langgraph-agent](skills/ai/langgraph-agent.md)
- [obsidian-brain](skills/ai/obsidian-brain.md)
- [supermemory](skills/ai/supermemory.md)

### Engineering

- [create-makefiles](skills/engineering/create-makefiles.md)
- [docker-compose](skills/engineering/docker-compose.md)
- [dockerfile-instructions](skills/engineering/dockerfile-instructions.md)
- [dotnet-hex-clean](skills/engineering/dotnet-hex-clean.md)
- [fastapi-patterns](skills/engineering/fastapi-patterns.md)
- [golang-hex-clean](skills/engineering/golang-hex-clean.md)
- [load-tests](skills/engineering/load-tests.md)
- [mui-react-modern](skills/engineering/mui-react-modern.md)
- [pydantic-patterns](skills/engineering/pydantic-patterns.md)
- [python-hex-clean](skills/engineering/python-hex-clean.md)

### File exchange

- [cnab-444](skills/file-exchange/cnab-444.md)

### Integrations

- [asaas-api](skills/integrations/asaas-api.md)
- [bigdatacorp-api](skills/integrations/bigdatacorp-api.md)
- [cenprot-api](skills/integrations/cenprot-api.md)
- [clicksign-api](skills/integrations/clicksign-api.md)
- [jucesp-api](skills/integrations/jucesp-api.md)
- [nuvem-fiscal-api](skills/integrations/nuvem-fiscal-api.md)
- [serasa-api](skills/integrations/serasa-api.md)
- [serpro-api](skills/integrations/serpro-api.md)
- [twilio-api](skills/integrations/twilio-api.md)

### Networking

- [kubernetes-networking](skills/networking/kubernetes-networking.md)

### Operations

- [agentic-k8s-ops](skills/operations/agentic-k8s-ops.md)
- [alert-triage](skills/operations/alert-triage.md)
- [azure-sre-agent](skills/operations/azure-sre-agent.md)
- [cloudnative-pg-operations](skills/operations/cloudnative-pg-operations.md)
- [gitops-argocd](skills/operations/gitops-argocd.md)
- [karpenter-operations](skills/operations/karpenter-operations.md)
- [kubernetes-finops](skills/operations/kubernetes-finops.md)
- [kubernetes-operations](skills/operations/kubernetes-operations.md)
- [observability-stack](skills/operations/observability-stack.md)

### Platform engineering

- [addons-and-building-blocks](skills/platform-engineering/addons-and-building-blocks.md)
- [auth0-envoy-authZ-authN](skills/platform-engineering/auth0-envoy-authZ-authN.md)
- [auth0-kong-authZ-authN](skills/platform-engineering/auth0-kong-authZ-authN.md)
- [aws-cli](skills/platform-engineering/aws-cli.md)
- [aws-finops](skills/platform-engineering/aws-finops.md)
- [azure-cli](skills/platform-engineering/azure-cli.md)
- [azure-finops](skills/platform-engineering/azure-finops.md)
- [azure-pg-flex](skills/platform-engineering/azure-pg-flex.md)
- [azure-retail-prices](skills/platform-engineering/azure-retail-prices.md)
- [create-harness](skills/platform-engineering/create-harness.md)
- [crossplane](skills/platform-engineering/crossplane.md)
- [dynatrace](skills/platform-engineering/dynatrace.md)
- [github-actions](skills/platform-engineering/github-actions.md)
- [github-cli](skills/platform-engineering/github-cli.md)
- [helm-chart-packages](skills/platform-engineering/helm-chart-packages.md)
- [hostinger](skills/platform-engineering/hostinger.md)
- [k3s](skills/platform-engineering/k3s.md)
- [kafka-load-test](skills/platform-engineering/kafka-load-test.md)
- [kafka-strimzi-operator](skills/platform-engineering/kafka-strimzi-operator.md)
- [kubernetes-operator-golang](skills/platform-engineering/kubernetes-operator-golang.md)
- [kusto-kql-api](skills/platform-engineering/kusto-kql-api.md)
- [opencost](skills/platform-engineering/opencost.md)
- [platform-architect](skills/platform-engineering/platform-architect.md)
- [shared-infra-change-control](skills/platform-engineering/shared-infra-change-control.md)
- [terraform-iac](skills/platform-engineering/terraform-iac.md)
- [vercel](skills/platform-engineering/vercel.md)
- [vercel-git-cicd](skills/platform-engineering/vercel-git-cicd.md)
- [wiremock-api-mocks](skills/platform-engineering/wiremock-api-mocks.md)

### Security

- [1password](skills/security/1password.md)
- [external-secrets-operator](skills/security/external-secrets-operator.md)
- [kubernetes-security](skills/security/kubernetes-security.md)
- [openhack](skills/security/openhack.md)
- [strix](skills/security/strix.md)
