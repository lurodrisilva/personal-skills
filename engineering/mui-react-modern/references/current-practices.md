# Current MUI React Practices

Use this reference after inspecting the target project. Keep local conventions authoritative unless they conflict with current MUI APIs, accessibility, or maintainability.

## Version And Documentation Baseline

- Verified on 2026-06-19: official MUI docs list Material UI v9 as the current stable line; npm reports `@mui/material` 9.1.1 and `@mui/x-data-grid` 9.6.0.
- Re-check current market/package versions before making version-sensitive decisions: `npm view @mui/material version`, `npm view @mui/x-data-grid version`, or the target package manager equivalent.
- Check installed versions in `package.json` and the lockfile before using v9-only APIs.

Official references:

- Material UI docs: https://mui.com/material-ui/
- Material UI versions: https://mui.com/material-ui/getting-started/versions/
- Material UI v9 migration: https://mui.com/material-ui/migration/upgrade-to-v9/
- Material UI v7 migration: https://mui.com/material-ui/migration/upgrade-to-v7/
- Theming: https://mui.com/material-ui/customization/theming/
- Theme components: https://mui.com/material-ui/customization/theme-components/
- CSS theme variables: https://mui.com/material-ui/customization/css-theme-variables/overview/
- Native color: https://mui.com/material-ui/customization/css-theme-variables/native-color/
- Grid migration: https://mui.com/material-ui/migration/upgrade-to-grid-v2/
- Next.js integration: https://mui.com/material-ui/integrations/nextjs/
- Pigment CSS migration: https://mui.com/material-ui/migration/migrating-to-pigment-css/
- React Compiler: https://react.dev/learn/react-compiler

## Installation And Imports

- Install core Material UI with `@mui/material @emotion/react @emotion/styled` unless the project already uses another supported styling engine.
- Import from public entry points:
  - Good: `import { createTheme } from '@mui/material/styles';`
  - Good: `import Button from '@mui/material/Button';`
  - Avoid: private paths such as `@mui/material/styles/createTheme`.
- Keep `@mui/icons-material`, `@mui/system`, `@mui/material-nextjs`, and other MUI packages on compatible major versions.
- Treat MUI X packages as separately versioned. Do not assume their version equals `@mui/material`.

## Theming

- Centralize repeated product decisions in the theme:
  - `palette`, `typography`, `spacing`, `shape`, `breakpoints`, `zIndex`, and `transitions`.
  - `components.MuiX.defaultProps`, `styleOverrides`, and `variants`.
- Use TypeScript module augmentation for custom theme tokens and component variants.
- Prefer theme tokens over hard-coded colors, spacing, and radii.
- Enable CSS variables for modern SSR/color-scheme needs:

```ts
const theme = createTheme({
  cssVariables: true,
});
```

- With built-in light/dark color schemes and CSS variables, prefer `theme.vars.*` in styles. Do not rely on the theme object changing when the mode changes.
- If `cssVariables.nativeColor` is enabled, prefer CSS `color-mix()` and relative color syntax. Be careful with `alpha`, `lighten`, and `darken` on CSS variable backed tokens.
- Consider `enhanceHighContrast` only when the installed MUI version supports it and the product needs forced-colors / Windows High Contrast improvements.

## Styling Choices

- Use `sx` for one-off layout, spacing, and small responsive style changes.
- Use `styled` for reusable styled components, complex selectors, or styles shared across files.
- Use theme component overrides for repeated component defaults and design-system behavior.
- Use plain CSS or CSS modules only if the project already has that convention or the styling is global/non-MUI.
- Avoid large anonymous `sx` objects that obscure component structure; extract named objects or components.

## Components And APIs

- Prefer `slots` and `slotProps` for internal element replacement and prop forwarding.
- Do not add deprecated props such as `TransitionComponent` / `TransitionProps` when `slots.transition` / `slotProps.transition` is the current API.
- Use `onClose` reason handling for Dialog/Modal escape and backdrop behavior.
- For button-like components with custom `component`, preserve correct native semantics. In v9, use `nativeButton` deliberately when changing the rendered element type.
- Use current `Grid`:

```tsx
<Grid container spacing={2}>
  <Grid size={{ xs: 12, sm: 6 }}>
    ...
  </Grid>
</Grid>
```

- Do not use `GridLegacy` for new code. When touching legacy code, prefer migration if scope allows.
- For advanced tables, prefer MUI X Data Grid over hand-rolled tables when sorting, filtering, virtualization, editing, or large datasets are required.

## React And Performance

- Keep rendering pure and state minimal. Derive UI from props/state instead of duplicating data.
- In React Compiler-enabled codebases, avoid blanket `React.memo`, `useMemo`, and `useCallback`. Use them for measured expensive calculations, stable identities required by child APIs, or existing behavior that is already tested.
- Avoid recreating large column definitions, options arrays, or theme objects inside render. Move stable definitions outside components or memoize where needed.
- Use Data Grid virtualization instead of rendering large lists manually.
- Split client-only MUI interactions appropriately in server-rendered frameworks.

## Next.js, SSR, And App Router

- Use `@mui/material-nextjs` integration matching the project's Next.js router.
- Enable CSS variables to reduce SSR color-scheme flicker when appropriate.
- Put theme creation and providers in the correct client boundary. Do not mark broad layout trees as client components unless needed.
- Respect the project's font-loading strategy and MUI docs for font optimization.

## Pigment CSS

- Treat Pigment CSS as an intentional migration, not a default.
- Use it when the project targets supported frameworks and wants build-time CSS extraction / better React Server Component compatibility.
- Check limitations before applying:
  - Next.js App Router with webpack v5 is supported by the current guide; verify Turbopack support before adopting.
  - Vite is supported.
  - Runtime-dependent dynamic styles may not work because styles are extracted at build time.
- Keep Emotion unless the project already uses Pigment CSS or the user asks for the migration.

## Accessibility Checklist

- Preserve native elements for buttons, links, lists, menus, tabs, steppers, dialogs, and form fields whenever possible.
- Ensure every input has a label, helper/error text is connected, and invalid state is announced.
- Check focus order, focus visibility, ESC behavior, roving tabindex components, and keyboard navigation.
- Avoid icon-only buttons without `aria-label` or visible label.
- Ensure loading and disabled states do not trap focus or silently drop user actions.

## Review Checklist

- Version-specific APIs match installed MUI and React versions.
- Public imports only; no private deep imports.
- No deprecated MUI props or legacy components introduced.
- Theme tokens are used for repeated design choices.
- `sx`, `styled`, and theme overrides are chosen intentionally.
- Responsive states use breakpoints and preserve layout on mobile.
- Accessibility states and keyboard behavior are covered.
- TypeScript stays strict with no unnecessary `any`.
- Tests, typecheck, lint/build, and visual smoke checks run or the gap is reported.
