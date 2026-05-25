# Styling & UI Kit

Mandatory rules for visual implementation. All UI code MUST follow these constraints.

## shadcn/ui

- MUST use base components before custom ones
- MUST NOT use `shadcn init`, configure manually
- MUST NOT use `@base-ui-components/react` — deprecated, MUST use `@base-ui/react` instead

## Dependencies

Install all packages with `pnpm add`. Versions **equal to or higher** than listed.

| Package | Min version | Description |
|---|---|---|
| `@base-ui/react` | 1.2.0 | Headless UI primitives |
| `@tabler/icons-react` | 3.40.0 | Icon library |
| `@fontsource-variable/inter` | 5.2.8 | Inter Variable font |
| `class-variance-authority` | 0.7.1 | Component variants (cva) |
| `clsx` | 2.1.1 | Classname utility |
| `tailwind-merge` | 3.5.0 | Merge Tailwind classes |
| `tw-animate-css` | 1.4.0 | CSS animations |
| `shadcn` | 4.0.5 | Component CLI tool |
| `react` | 19.2.0 | React framework |
| `react-dom` | 19.2.0 | React DOM renderer |
| `zod` | 3.25.20 | Schema validation |
| `tailwindcss` | 4.1.17 | Tailwind CSS framework |
| `@tailwindcss/vite` | 4.1.17 | Tailwind Vite plugin |
| `@vitejs/plugin-react` | 5.1.1 | Vite React plugin (dev) |
| `typescript` | 5.9.3 | TypeScript compiler (dev) |
| `vite` | 7.2.4 | Build tool (dev) |

### components.json

| Key | Value |
|---|---|
| `style` | `"base-nova"` |
| `rsc` | `false` |
| `tsx` | `true` |
| `tailwind.config` | `""` |
| `tailwind.css` | `"src/styles/globals.css"` |
| `tailwind.baseColor` | `"neutral"` |
| `tailwind.cssVariables` | `true` |
| `iconLibrary` | `"tabler"` |
| `rtl` | `false` |
| `menuColor` | `"default-translucent"` |
| `menuAccent` | `"subtle"` |
