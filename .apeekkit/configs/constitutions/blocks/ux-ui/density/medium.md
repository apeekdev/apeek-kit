# Medium UI — Density Preset

Design tokens and component sizes for balanced interfaces. Optimized for **comfort at scale** — SaaS products, CRMs, project management tools, and mixed content/data layouts. Enough density to be productive, enough space to stay readable.

---

## 1. Spacing Scale

Base unit: 4px. This system defaults to the **middle range** of the scale.

| Token | Value | Usage |
|-------|-------|-------|
| `1` | 4px | Micro-gap — inline icon adjustments |
| `1.5` | 6px | Inner padding for compact badges |
| `2` | 8px | Icon-to-label inside a button, tight label gaps |
| `3` | 12px | Gap between related inline items |
| `4` | 16px | Inner padding for small elements, form label gap |
| `5` | 20px | Standard card padding, gap between form fields |
| `6` | 24px | Gap between unrelated components |
| `8` | 32px | Gap between page sections |
| `10` | 40px | Major section breaks |
| `12` | 48px | Page top/bottom breathing room |
| `16` | 64px | Maximum vertical separation between page zones |

**Golden rules:**
- Card padding: `p-5` (20px) for data cards, `p-6` (24px) for content cards. Never `p-8`
- Gap between cards in a grid: `gap-4` minimum, prefer `gap-5`
- Page container padding: `px-5 md:px-8 lg:px-10`
- Page vertical padding: `py-6 lg:py-10`
- Between form fields: `space-y-4` — never less than `space-y-3`
- Between form sections: `space-y-8` or `<Separator />` with `my-8`
- Between page header and content: `mb-6` or `mb-8`

## 2. Typography

Body text is `text-sm` (14px). Headings use larger sizes for clear hierarchy.

| Element | Class | Size | Weight |
|---------|-------|------|--------|
| Page title (h1) | `text-3xl font-bold tracking-tight` | 30px | 700 |
| Section title (h2) | `text-xl font-semibold tracking-tight` | 20px | 600 |
| Card title (h3) | `text-lg font-semibold` | 18px | 600 |
| Subsection label (h4) | `text-sm font-medium` | 14px | 500 |
| Body text | `text-sm` | 14px | 400 |
| Secondary text | `text-sm text-muted-foreground` | 14px | 400 |
| Small / meta | `text-xs text-muted-foreground` | 12px | 400 |
| Label | `text-sm font-medium` | 14px | 500 |
| Button label | `text-sm font-medium` | 14px | 500 |
| Input text | `text-sm` | 14px | 400 |
| Table cell | `text-sm` | 14px | 400 |
| Table header | `text-xs font-medium` | 12px | 500 |
| KPI value | `text-3xl font-bold tabular-nums` | 30px | 700 |
| KPI label | `text-sm text-muted-foreground` | 14px | 400 |

**Rules:**
- `text-sm` (14px) — default for body, inputs, buttons, table cells, form labels, secondary text
- `text-xs` (12px) — table headers, metadata, small/meta info
- Headings always use `tracking-tight`
- Numbers and metrics MUST use `tabular-nums` for alignment
- Maximum paragraph width: `max-w-prose` (65ch)

## 3. Border Radius

Base radius: `0.625rem` (10px) — balanced between soft and functional.

- Cards, containers, modals: `rounded-xl` (12px)
- Buttons, inputs, selects: `rounded-lg` (8px)
- Badges, tags, chips: `rounded-full` (pill shape)
- Avatars: `rounded-full`
- Table cells, inline elements: `rounded-md` (6px)

## 4. Shadows

Subtle shadow hierarchy — borders for dense areas, shadows for elevated elements.

| Level | Class | Usage |
|-------|-------|-------|
| 0 | (no shadow) | Flat sections within a page |
| 1 | `shadow-sm` | Cards by default |
| 2 | `shadow-md` | Cards on hover, dropdown menus |
| 3 | `shadow-lg` | Dialogs, modals, floating panels |
| 4 | `shadow-xl` | Command palette |

- Cards: `shadow-sm` default + `hover:shadow-md transition-shadow` for interactive
- Dense data areas (tables, lists): prefer `border` over shadow
- Dark mode: reduce shadow reliance, use `border` instead

---

## 5. Component Sizes

### 5.1 Buttons

| Size | Height | Padding | Text | Usage |
|------|--------|---------|------|-------|
| `xs` | h-7 | px-2.5 | text-xs | Inline table actions only |
| `sm` | h-8 | px-3 | text-sm | Compact toolbars, secondary actions |
| `default` | h-9 | px-4 | text-sm | **Default** — most buttons |
| `lg` | h-10 | px-6 | text-sm | Page-level CTAs, primary standalone |

- **Default rendered size is `default`** (h-9, 36px)
- `lg` (h-10, 40px) for primary page-level actions and form submits
- `xs` (h-7, 28px) for inline table row actions
- Icon buttons: `h-9 w-9` default (36px), `h-8 w-8` for compact
- Gap inside button (icon + text): `gap-2`, icon size: `h-4 w-4`
- Button groups: `flex items-center gap-2`
- Full-width on mobile: `w-full sm:w-auto`

### 5.2 Form Controls

**Inputs:**

| Property | Value |
|----------|-------|
| Height | `h-10` (40px) |
| Padding | `px-3` (12px) |
| Text size | `text-sm` (14px) |
| Border | `border border-input rounded-lg` |
| Focus | `ring-2 ring-ring ring-offset-2` |
| Error | `border-destructive ring-destructive` |

- Textarea: `min-h-[100px]`, `p-3`, `text-sm`
- Select trigger: `h-10`, `text-sm` — matches input styling
- Checkbox & Radio: `h-4 w-4` (16px), gap to label `gap-2.5`, label `text-sm`
- Switch: pair with `text-sm` label, layout `flex items-center justify-between`, `gap-3`

**Form layout:**
- Label → Input gap: `space-y-2` (8px)
- Between field groups: `space-y-5` (20px)
- Between form sections: `space-y-8` (32px) with optional `<Separator />`
- Side-by-side fields: `grid grid-cols-2 gap-5`
- Form actions at bottom: `pt-6` or `border-t pt-6 mt-6`

### 5.3 Cards

- Padding: `p-5` (20px) for data cards, `p-6` (24px) for content cards
- Border radius: `rounded-xl`
- Shadow: `shadow-sm` default, `hover:shadow-md transition-shadow` for interactive
- Content items gap: `space-y-4`
- CardFooter: `border-t pt-4`
- KPI metric value: `text-3xl font-bold tabular-nums`, icon `h-5 w-5`
- KPI delta badge: `text-xs` with color-coded `text-emerald-600` / `text-red-600`

### 5.4 Data Tables

| Property | Value |
|----------|-------|
| Header row height | h-10 (40px) |
| Body row height | h-12 (48px) |
| Cell text | text-sm (14px) |
| Header text | text-xs font-medium (12px) |
| Cell padding | px-4 |
| Toolbar padding | p-4 |
| Row hover | hover:bg-muted/50 |
| Stripe (optional) | even:bg-muted/20 |
| Border | divide-y divide-border |

- Numeric columns: `text-right tabular-nums`
- Status columns: inline badge or colored dot + text
- Action column: right-aligned, `gap-1.5` between icon buttons

### 5.5 Badges & Status

- Padding: `px-2.5 py-0.5`
- Text: `text-xs` (12px)
- `rounded-full` (pill shape)
- Status dot: `h-2 w-2 rounded-full` inline before text

### 5.6 Dialogs

- Width: `sm:max-w-[480px]`
- Internal padding: `p-6`
- Title: `text-lg font-semibold`
- Description: `text-sm text-muted-foreground`
- Content gap: `space-y-5`
- Footer buttons: `size="default"` with `gap-2`

### 5.7 Sheets (Side Panels)

- Width: `w-[440px]` minimum
- Padding: `p-6`
- Title: `text-lg font-semibold`
- Close button: `h-9 w-9`
- Content spacing: `space-y-5`

### 5.8 Sidebar Navigation

- Item height: `h-9` (36px)
- Item padding: `px-3`
- Item text: `text-sm`
- Item icon: `h-4 w-4`
- Icon-to-label gap: `gap-2`
- Group label: `text-xs font-medium text-muted-foreground`
- Between groups: `space-y-5`
- Active item: `bg-accent text-accent-foreground`

---

## 6. Anti-Patterns

1. **Over-spacious layouts** — never `p-8` on cards or `space-y-10` between fields
2. **Over-compact layouts** — never `p-3` on content cards or `space-y-2` between fields
3. **Oversized buttons** — never `size="xl"`. Maximum `lg` for primary CTAs
4. **Undersized inputs** — never `h-8`. Always `h-10`
5. **Body text as text-base** — use `text-sm` for body, reserve `text-base` for card titles and above
6. **Inconsistent card separation** — pick shadow OR border per context and be consistent
7. **Missing tabular-nums** — all numeric columns and KPIs MUST use `tabular-nums`
8. **Missing hover states** — interactive cards need `hover:shadow-md transition-shadow`
9. **Full-width forms without max-width** — always `max-w-xl` or `max-w-2xl`
10. **Single-column forms when data fits side-by-side** — use `grid-cols-2` for related field pairs

---

## 7. Checklist

- [ ] Buttons `h-9` (default) — `h-10` for primary CTAs
- [ ] Inputs `h-10` with `text-sm`
- [ ] Card padding `p-5` or `p-6` — never `p-3` or `p-8`
- [ ] Between fields: `space-y-4` or `space-y-5`
- [ ] Between sections: `space-y-8`
- [ ] Page title `text-3xl font-bold tracking-tight`
- [ ] Body text `text-sm` (14px)
- [ ] Cards `rounded-xl`, buttons `rounded-lg`
- [ ] Interactive cards `hover:shadow-md transition-shadow`
- [ ] Page padding: `px-5 md:px-8 lg:px-10` / `py-6 lg:py-10`
- [ ] Data tables: `h-12` rows, `text-sm` cells, `px-4` padding
- [ ] Numeric values use `tabular-nums`
- [ ] Forms use two-column layout for related field pairs
- [ ] All spacing on 4px grid
- [ ] Dark mode works (CSS variables)
