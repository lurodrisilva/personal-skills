---
name: mui-react-modern
description: MUST USE when an AI coding agent in Codex, Claude, OpenCode, Cursor, Devin, or another tool needs to build, refactor, migrate, or review React UI that uses @mui/material, @mui/system, @mui/icons-material, @mui/x-* components, MUI themes, CSS variables, sx/styled patterns, slot/slotProps APIs, Grid, Data Grid, Next.js or Vite integration, accessibility, performance, responsive layouts, or migrations from older Material UI versions to current MUI releases. Modern Material UI / MUI specialist for React applications.
license: BSD-3-Clause
compatibility: opencode
metadata:
  language: typescript
  framework: react
  library: material-ui
  pattern: component-ui
---

# MUI React Modern

## Objective

Build, migrate, and review React interfaces using current Material UI practices while preserving the target project's existing design system, package manager, framework, and testing conventions.

## Compatibility

Use this skill as a tool-agnostic Agent Skills folder. Do not assume Codex, Claude Code, OpenCode, Cursor, Devin, a specific MCP runtime, or any project-specific wrapper command exists. Use the current agent's normal file-reading, editing, documentation lookup, testing, and browser/screenshot tools.

## Current Baseline

As of 2026-06-19, official MUI docs identify Material UI v9 as the current stable line, and npm reports `@mui/material` 9.1.1 and `@mui/x-data-grid` 9.6.0. Always inspect the target project's installed versions before applying version-specific APIs.

## Workflow

1. Inspect the project before editing:
   - Read `package.json`, lockfile, framework config, theme/provider files, and existing component patterns.
   - Identify React, Material UI, MUI X, TypeScript, bundler, SSR framework, and styling engine versions.
   - Follow the package manager implied by the lockfile.

2. Confirm current API surface:
   - Use official MUI docs for version-sensitive APIs, migration guides, and component props.
   - Use official React docs for React Compiler, hooks, memoization, and server/client boundaries.
   - Treat older snippets and blog posts as stale unless they match the installed major version.

3. Choose the smallest project-consistent change:
   - Reuse existing theme tokens, wrappers, layout primitives, and component conventions.
   - Prefer `ThemeProvider`, `createTheme`, `components.defaultProps`, `components.styleOverrides`, and variants for repeated design decisions.
   - Prefer `sx` for one-off styling and compact layout adjustments.
   - Prefer `styled` or extracted components only when styling is reused, stateful, or too large for readable `sx`.
   - Prefer `slots` and `slotProps` over deprecated component-specific override props.

4. Preserve product quality:
   - Build accessible controls with native semantics where possible.
   - Cover keyboard navigation, focus management, labels, contrast, disabled/loading/error states, and responsive behavior.
   - Avoid replacing semantic elements with `div`/`span` unless the MUI component API and accessibility attributes are handled deliberately.

5. Verify before completion:
   - Run targeted tests or add regression tests for changed behavior.
   - Run typecheck, lint, and build commands when available.
   - For visual work, run the app and inspect the affected route with browser automation or screenshots when feasible.

## Decision Rules

- Prefer current `Grid` APIs. Do not introduce `GridLegacy`; migrate away from it when touching related code and scope allows.
- Prefer CSS theme variables for modern apps, especially SSR or color-scheme support. Use `theme.vars.*` in styles when variables are enabled.
- Prefer native CSS color functions when `cssVariables.nativeColor` is enabled; avoid JavaScript color helpers on CSS variable tokens unless official docs say the usage is safe.
- Treat Pigment CSS as an explicit migration, not the default. Keep Emotion unless the project already uses Pigment CSS or the user asks for that migration.
- Avoid private deep imports such as `@mui/material/styles/createTheme`; use public package exports.
- Use MUI X packages for advanced components such as Data Grid, Date Pickers, Charts, Tree View, or complex enterprise UI. Check MUI X version separately from Material UI.
- Do not add new UI dependencies when MUI already provides the needed component or primitive.
- With React Compiler-enabled projects, avoid reflexive `React.memo`, `useMemo`, and `useCallback`; use manual memoization only for measured expensive work, referential stability required by APIs, or existing tested code.

## Source References

Read `references/current-practices.md` when:

- Starting a non-trivial MUI implementation or refactor.
- Migrating between MUI major versions.
- Reviewing code for modern MUI patterns.
- Working with theming, CSS variables, Grid, slots, Pigment CSS, MUI X, SSR, accessibility, or performance.

For tiny one-line fixes, inspect local code first and load the reference only if the API is version-sensitive.
