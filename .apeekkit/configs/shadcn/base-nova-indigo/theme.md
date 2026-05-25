# Theme: Base Nova Indigo

## components.json

Use these values when configuring `components.json` in the project.

| Key | Value | Description |
|---|---|---|
| `style` | `"base-nova"` | Component style preset |
| `rsc` | `false` | No React Server Components |
| `tsx` | `true` | TypeScript with JSX |
| `tailwind.config` | `""` | No separate TW config |
| `tailwind.css` | `"src/styles/globals.css"` | Global stylesheet path |
| `tailwind.baseColor` | `"neutral"` | Base color palette |
| `tailwind.cssVariables` | `true` | CSS variables for theming |
| `iconLibrary` | `"tabler"` | Tabler icons integration |
| `rtl` | `false` | Left-to-right only |
| `menuColor` | `"default-translucent"` | Menu background style |
| `menuAccent` | `"subtle"` | Menu accent style |

## CSS styles

All styles must be in a single file: `src/styles/globals.css`. Apply styles from `theme.css` to this file.
