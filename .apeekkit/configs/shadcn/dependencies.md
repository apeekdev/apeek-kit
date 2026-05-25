# Dependencies

## How to install

All dependencies from the table below must be installed. Always check for the latest stable version of each package before installing. Use the following command format:

```bash
pnpm add <package-name>
```

## Mandatory requirements

- **NEVER** use `@base-ui-components/react`. This is a deprecated package that has been replaced by `@base-ui/react`. Always use `@base-ui/react` instead.

## Minimum required versions

Install versions **equal to or higher** than listed below.

| Dep | Env | Min version | Description |
|---|---|---|---|
| `@base-ui/react` | runtime | 1.2.0 | Headless UI primitives |
| `@tabler/icons-react` | runtime | 3.40.0 | Icon library |
| `@fontsource-variable/inter` | runtime | 5.2.8 | Inter Variable font |
| `class-variance-authority` | runtime | 0.7.1 | Component variants (cva) |
| `clsx` | runtime | 2.1.1 | Classname utility |
| `tailwind-merge` | runtime | 3.5.0 | Merge Tailwind classes |
| `tw-animate-css` | runtime | 1.4.0 | CSS animations |
| `shadcn` | runtime | 4.0.5 | Component CLI tool |
| `react` | runtime | 19.2.0 | React framework |
| `react-dom` | runtime | 19.2.0 | React DOM renderer |
| `zod` | runtime | 3.25.20 | Schema validation |
| `tailwindcss` | runtime | 4.1.17 | Tailwind CSS framework |
| `@tailwindcss/vite` | runtime | 4.1.17 | Tailwind Vite plugin |
| `@vitejs/plugin-react` | dev | 5.1.1 | Vite React plugin |
| `typescript` | dev | 5.9.3 | TypeScript compiler |
| `vite` | dev | 7.2.4 | Build tool |
