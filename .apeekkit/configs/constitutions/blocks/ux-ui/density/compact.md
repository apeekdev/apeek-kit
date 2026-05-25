# Compact UI — Density Preset

Design tokens and component sizes for dense, data-rich interfaces. Optimized for **information density** — admin panels, complex SaaS dashboards, analytics, and data-heavy workflows. Every pixel earns its place.

---

## 1. Spacing Scale

Base unit: 4px. This system defaults to the **lower range** of the scale.

| Token | Value | Usage |
|-------|-------|-------|
| `0.5` | 2px | Micro-gap — inline icon adjustments |
| `1` | 4px | Inner padding for compact badges, tight label gaps |
| `1.5` | 6px | Gap between related inline items, icon-to-label |
| `2` | 8px | Inner padding for small elements, tight form label gap |
| `3` | 12px | Standard card padding, gap between form fields |
| `4` | 16px | Gap between unrelated components, card content spacing |
| `5` | 20px | Gap between form sections |
| `6` | 24px | Gap between page sections |
| `8` | 32px | Major section breaks |
| `10` | 40px | Page top/bottom breathing room |
| `12` | 48px | Maximum vertical separation between page zones |

**Golden rules:**
- Card padding: `p-3` (12px) for data cards, `p-4` (16px) for content cards. Never `p-8`
- Gap between cards in a grid: `gap-3` minimum, prefer `gap-4`
- Page container padding: `px-4 md:px-6 lg:px-8`
- Page vertical padding: `py-4 lg:py-6`
- Between form fields: `space-y-3` — never more than `space-y-4`
- Between form sections: `space-y-5` or `<Separator />` with `my-5`
- Between page header and content: `mb-4` or `mb-6`

## 2. Typography

Body text is `text-sm` (14px). Prioritize scanability over readability of long prose.

| Element | Class | Size | Weight |
|---------|-------|------|--------|
| Page title (h1) | `text-2xl font-bold tracking-tight` | 24px | 700 |
| Section title (h2) | `text-lg font-semibold tracking-tight` | 18px | 600 |
| Card title (h3) | `text-base font-semibold` | 16px | 600 |
| Subsection label (h4) | `text-sm font-medium` | 14px | 500 |
| Body text | `text-sm` | 14px | 400 |
| Secondary text | `text-xs text-muted-foreground` | 12px | 400 |
| Small / meta | `text-[11px] text-muted-foreground` | 11px | 400 |
| Label | `text-xs font-medium` | 12px | 500 |
| Button label | `text-sm font-medium` | 14px | 500 |
| Input text | `text-sm` | 14px | 400 |
| Table cell | `text-sm` | 14px | 400 |
| Table header | `text-xs font-medium uppercase tracking-wide` | 12px | 500 |
| KPI value | `text-2xl font-bold tabular-nums` | 24px | 700 |
| KPI label | `text-xs text-muted-foreground` | 12px | 400 |

**Rules:**
- `text-sm` (14px) — default for everything: body, inputs, buttons, table cells
- `text-xs` (12px) — labels, headers, metadata, secondary info
- `text-[11px]` — allowed for dense metadata rows, timestamps in tables
- Headings always use `tracking-tight`
- Numbers and metrics MUST use `tabular-nums` for alignment in tables and dashboards
- Maximum paragraph width: `max-w-2xl` (42rem)

## 3. Border Radius

Base radius: `0.5rem` (8px) — functional and clean.

- Cards, containers, modals: `rounded-lg` (8px)
- Buttons, inputs, selects: `rounded-md` (6px)
- Badges, tags, chips: `rounded-md` (6px) or `rounded-full` for status dots
- Avatars: `rounded-full`
- Table cells, inline elements: `rounded-sm` (4px)

## 4. Shadows

Minimize shadows — prefer borders for separation in dense layouts.

| Level | Class | Usage |
|-------|-------|-------|
| 0 | (no shadow) | Default for most cards — use `border` instead |
| 1 | `shadow-xs` | Subtle lift for dropdown triggers |
| 2 | `shadow-sm` | Dropdown menus, popovers |
| 3 | `shadow-md` | Dialogs, modals |
| 4 | `shadow-lg` | Command palette, floating panels |

- Cards: `border border-border` default, no shadow. `hover:bg-accent/50 transition-colors` for interactive
- Dark mode: borders only, no shadows

---

## 5. Component Sizes

### 5.1 Buttons

| Size | Height | Padding | Text | Usage |
|------|--------|---------|------|-------|
| `xs` | h-7 | px-2.5 | text-xs | Inline table actions, icon-only compact |
| `sm` | h-8 | px-3 | text-sm | **Default** — most buttons |
| `default` | h-9 | px-4 | text-sm | Prominent actions, form submits |
| `lg` | h-10 | px-5 | text-sm | Page-level CTAs, standalone actions |

- **Default rendered size is `sm`** (h-8, 32px)
- `xs` (h-7, 28px) for inline table row actions, toolbar icon buttons
- `lg` (h-10, 40px) only for primary page-level actions
- Icon buttons: `h-8 w-8` default, `h-7 w-7` for compact contexts
- Gap inside button (icon + text): `gap-1.5`, icon size: `h-4 w-4`
- Button groups: `flex items-center gap-2`
- Full-width on mobile: `w-full sm:w-auto`

### 5.2 Form Controls

**Inputs:**

| Property | Value |
|----------|-------|
| Height | `h-9` (36px) |
| Padding | `px-3` (12px) |
| Text size | `text-sm` (14px) |
| Border | `border border-input rounded-md` |
| Focus | `ring-2 ring-ring ring-offset-1` |
| Error | `border-destructive ring-destructive` |

- Textarea: `min-h-[80px]`, `p-3`, `text-sm`
- Select trigger: `h-9`, `text-sm` — matches input styling
- Checkbox & Radio: `h-4 w-4` (16px), gap to label `gap-2`, label `text-sm`
- Switch: pair with `text-sm` label, layout `flex items-center justify-between`, `gap-3`

**Form layout:**
- Label → Input gap: `space-y-1.5` (6px)
- Between field groups: `space-y-4` (16px)
- Between form sections: `space-y-6` (24px) with optional `<Separator />`
- Side-by-side fields: `grid grid-cols-2 gap-4` or `grid-cols-3 gap-3`
- Form actions at bottom: `pt-4` or `border-t pt-4 mt-4`

### 5.3 Cards

- Padding: `p-3` (12px) for data cards, `p-4` (16px) for content cards
- Border radius: `rounded-lg`
- Border: `border border-border` default, no shadow
- Interactive: `hover:bg-accent/50 transition-colors`
- Content items gap: `space-y-3`
- CardFooter: `border-t pt-3`
- KPI metric value: `text-2xl font-bold tabular-nums`, icon `h-4 w-4`
- KPI delta badge: `text-xs` with color-coded `text-emerald-600` / `text-red-600`

### 5.4 Data Tables

| Property | Value |
|----------|-------|
| Header row height | h-9 (36px) |
| Body row height | h-10 (40px) |
| Cell text | text-sm (14px) |
| Header text | text-xs font-medium uppercase tracking-wide (12px) |
| Cell padding | px-3 |
| Toolbar padding | p-3 |
| Row hover | hover:bg-muted/50 |
| Stripe (optional) | even:bg-muted/30 |
| Border | divide-y divide-border |

- Numeric columns: `text-right tabular-nums`
- Status columns: inline badge or colored dot + text
- Action column: right-aligned, `gap-1` between icon buttons

### 5.5 Badges & Status

- Padding: `px-2 py-0.5`
- Text: `text-xs` (12px)
- `rounded-md` for labels, `rounded-full` for status indicators
- Status dot: `h-2 w-2 rounded-full` inline before text

### 5.6 Dialogs

- Width: `sm:max-w-[440px]`
- Internal padding: `p-5`
- Title: `text-base font-semibold`
- Description: `text-sm text-muted-foreground`
- Content gap: `space-y-4`
- Footer buttons: `size="default"` with `gap-2`

### 5.7 Sheets (Side Panels)

- Width: `w-[400px]` minimum
- Padding: `p-5`
- Title: `text-base font-semibold`
- Close button: `h-8 w-8`
- Content spacing: `space-y-4`

### 5.8 Sidebar Navigation

- Item height: `h-8` (32px)
- Item padding: `px-2`
- Item text: `text-sm`
- Item icon: `h-4 w-4`
- Icon-to-label gap: `gap-2`
- Group label: `text-xs font-medium uppercase tracking-wide text-muted-foreground`
- Between groups: `space-y-4`
- Active item: `bg-accent text-accent-foreground`

---

## 6. Anti-Patterns

1. **Wasteful spacing** — never `p-8` on cards or `space-y-8` between fields. Maximum `p-4` / `space-y-4`
2. **Oversized buttons** — never `size="lg"` or `size="xl"` in data-dense views. Default is `sm`
3. **Tall inputs** — never `h-12`. Always `h-9`
4. **Large headings** — never `text-4xl`. Maximum `text-2xl` for page titles
5. **Body text as text-base** — use `text-sm` for everything in dense layouts
6. **Shadows on cards** — use `border` for separation, not shadows
7. **Rounded-xl on small elements** — `rounded-lg` on cards, `rounded-md` on controls
8. **Missing tabular-nums** — all numeric columns and KPIs MUST use `tabular-nums`
9. **Wide forms without columns** — use `grid-cols-2` or `grid-cols-3` to reduce vertical scroll
10. **Single-metric cards taking full width** — KPI cards should be in `grid-cols-3` or `grid-cols-4`

---

## 7. Checklist

- [ ] Buttons `h-8` (sm) default — `h-7` for inline table actions
- [ ] Inputs `h-9` with `text-sm`
- [ ] Card padding `p-3` or `p-4` — never `p-8`
- [ ] Between fields: `space-y-3` or `space-y-4`
- [ ] Between sections: `space-y-5` or `space-y-6`
- [ ] Page title `text-2xl font-bold tracking-tight`
- [ ] Body text `text-sm` (14px)
- [ ] Cards `rounded-lg`, buttons `rounded-md`
- [ ] Cards use `border` not `shadow` for separation
- [ ] Page padding: `px-4 md:px-6 lg:px-8` / `py-4 lg:py-6`
- [ ] Data tables: `h-10` rows, `text-sm` cells, `px-3` padding
- [ ] Numeric values use `tabular-nums`
- [ ] KPI cards in `grid-cols-3` or `grid-cols-4`
- [ ] Forms use multi-column layout where possible
- [ ] All spacing on 4px grid
- [ ] Dark mode works (CSS variables, borders over shadows)
