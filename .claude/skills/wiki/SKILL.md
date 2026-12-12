---
name: wiki
description: "LLM Wiki — persistent markdown knowledge base that compounds across sessions (Karpathy model)"
triggers: ["wiki", "wiki this", "wiki add", "wiki lint", "wiki query"]
omc-full-body: "../../skill-bodies/wiki/SKILL.md"
---

<!-- OMC:COMPACT-PLUGIN-SKILL -->

# wiki

This is a compact Claude Code plugin registry shim. It keeps startup skill descriptions small while preserving the full OMC skill body for on-demand invocation.

When this skill is invoked, read and follow the full bundled instructions from the active plugin root:

`${CLAUDE_PLUGIN_ROOT:-${OMC_PLUGIN_ROOT}}/skill-bodies/wiki/SKILL.md`

The plugin root is the directory containing both `skills/` and `skill-bodies/`. Do not resolve `skill-bodies/wiki/SKILL.md` under this shim's `skills/wiki/` directory; `skill-bodies/` is a direct child of the plugin root. The same archived body path is recorded in frontmatter as `omc-full-body: ../../skill-bodies/wiki/SKILL.md` for hosts that understand plugin-root-relative metadata.
