# Spacious UI — Density Preset

Design tokens and component sizes for generous, breathable interfaces. Optimizes for **clarity per pixel** — when in doubt, add more space.

---

## 1. Spacing Scale

Base unit: 4px. This system defaults to the **upper range** of the scale.

| Token | Value | Usage |
|-------|-------|-------|
| `2` | 8px | Minimum gap — icon-to-label inside a button |
| `3` | 12px | Gap between badge and text, related inline items |
| `4` | 16px | Inner padding for badges, pills, small elements |
| `5` | 20px | Gap between form label and helper text block |
| `6` | 24px | **Minimum** gap between unrelated components |
| `8` | 32px | Standard card padding, gap between form field groups |
| `10` | 40px | Gap between page sections |
| `12` | 48px | Major section breaks |
| `16` | 64px | Page top/bottom breathing room |
| `20` | 80px | Hero-level vertical spacing |
| `24` | 96px | Maximum vertical separation between page zones |

**Golden rules:**
- Card padding: `p-8` (32px). Never `p-4` or `p-6`
- Gap between cards in a grid: `gap-6` minimum, prefer `gap-8`
- Page container padding: `px-6 md:px-10 lg:px-16`
- Page vertical padding: `py-10 lg:py-16`
- Between form fields: `space-y-6` — never less
- Between form sections: `space-y-10` or `<Separator />` with `my-10`
- Between page header and content: `mb-10` or `mb-12`

## 2. Typography

Body text is `text-base` (16px), not `text-sm`.

| Element | Class | Size | Weight |
|---------|-------|------|--------|
| Page title (h1) | `text-4xl font-bold tracking-tight` | 36px | 700 |
| Section title (h2) | `text-2xl font-semibold tracking-tight` | 24px | 600 |
| Card title (h3) | `text-xl font-semibold` | 20px | 600 |
| Subsection label (h4) | `text-base font-medium` | 16px | 500 |
| Body text | `text-base` | 16px | 400 |
| Secondary text | `text-sm text-muted-foreground` | 14px | 400 |
| Small / meta | `text-xs text-muted-foreground` | 12px | 400 |
| Label | `text-sm font-medium` | 14px | 500 |
| Button label | `text-base font-medium` | 16px | 500 |
| Input text | `text-base` | 16px | 400 |
| Table cell | `text-base` | 16px | 400 |
| Table header | `text-sm font-medium` | 14px | 500 |
| KPI value | `text-3xl font-bold tabular-nums` | 30px | 700 |
| KPI label | `text-sm text-muted-foreground` | 14px | 400 |

**Rules:**
- `text-sm` (14px) — for labels, helper text, secondary information
- `text-xs` (12px) — only for timestamps, fine-print, metadata
- Headings always use `tracking-tight`
- Numbers and metrics MUST use `tabular-nums` for alignment
- Maximum paragraph width: `max-w-prose` (65ch)

## 3. Border Radius

Base radius: `0.75rem` (12px) — rounder and softer.

- Cards, containers, modals: `rounded-xl` (12px)
- Buttons, inputs, selects: `rounded-lg` (10px)
- Badges, tags, chips: `rounded-full` (pill shape)
- Avatars: `rounded-full`
- Table cells, inline elements: `rounded-lg` (10px)

## 4. Shadows

| Level | Class | Usage |
|-------|-------|-------|
| 0 | (no shadow) | Flat sections within a page |
| 1 | `shadow-sm` | All cards by default |
| 2 | `shadow-md` | Cards on hover, dropdown menus |
| 3 | `shadow-lg` | Dialogs, modals, floating panels |
| 4 | `shadow-xl` | Command palette, onboarding spotlight |

- Cards: `shadow-sm` default + `hover:shadow-md transition-shadow`
- Dark mode: reduce shadow reliance, use `border` instead

---

## 5. Component Sizes

### 5.1 Buttons

| Size | Height | Padding | Text | Usage |
|------|--------|---------|------|-------|
| `sm` | h-9 | px-4 | text-sm | Compact toolbars, inline actions only |
| `default` | h-11 | px-6 | text-base | Standard secondary buttons |
| `lg` | h-12 | px-8 | text-base | **Primary default** — most buttons |
| `xl` | h-14 | px-10 | text-lg | Hero CTAs, onboarding, key actions |

- **Default rendered size is `lg`** (h-12, 48px)
- `xl` (h-14, 56px) for hero CTAs, onboarding, standalone prominent actions
- `sm` (h-9, 36px) is rare — only compact inline contexts
- Icon buttons: `h-11 w-11` minimum (44px touch target)
- Gap inside button (icon + text): `gap-2.5`, icon size: `h-5 w-5`
- Button groups: `flex items-center gap-3`
- Full-width on mobile: `w-full sm:w-auto`

### 5.2 Form Controls

**Inputs:**

| Property | Value |
|----------|-------|
| Height | `h-12` (48px) |
| Padding | `px-4` (16px) |
| Text size | `text-base` (16px) |
| Border | `border border-input rounded-lg` |
| Focus | `ring-2 ring-ring ring-offset-2` |
| Error | `border-destructive ring-destructive` |

- Textarea: `min-h-[120px]`, `p-4`, `text-base`
- Select trigger: `h-12`, `text-base` — matches input styling
- Checkbox & Radio: `h-5 w-5` (20px), gap to label `gap-3`, label `text-base`
- Switch: pair with `text-base` label, layout `flex items-center justify-between`, `gap-4`

**Form layout:**
- Label → Input gap: `space-y-2.5` (10px)
- Between field groups: `space-y-8` (32px)
- Between form sections: `space-y-12` (48px) with optional `<Separator />`
- Side-by-side fields: `grid grid-cols-2 gap-6`
- Form actions at bottom: `pt-8` or `border-t pt-8 mt-8`

### 5.3 Cards

- Padding: `p-8` (32px)
- Border radius: `rounded-xl`
- Shadow: `shadow-sm` default, `hover:shadow-md transition-shadow` for interactive
- Content items gap: `space-y-6`
- CardFooter: `border-t pt-6`
- KPI metric value: `text-3xl font-bold tabular-nums`, icon `h-5 w-5`
- KPI delta badge: `text-sm` with color-coded `text-emerald-600` / `text-red-600`

### 5.4 Data Tables

| Property | Value |
|----------|-------|
| Header row height | h-12 (48px) |
| Body row height | h-16 (64px) |
| Cell text | text-base (16px) |
| Header text | text-sm font-medium (14px) |
| Cell padding | px-6 |
| Toolbar padding | p-6 |
| Row hover | hover:bg-muted/50 |
| Stripe (optional) | even:bg-muted/20 |
| Border | divide-y divide-border |

- Numeric columns: `text-right tabular-nums`
- Status columns: inline badge or colored dot + text
- Action column: right-aligned, `gap-2` between icon buttons

### 5.5 Badges & Status

- Padding: `px-3 py-1`
- Text: `text-sm` (14px)
- Always `rounded-full`
- Status dot: `h-2.5 w-2.5 rounded-full` inline before text

### 5.6 Dialogs

- Width: `sm:max-w-[520px]`
- Internal padding: `p-8`
- Title: `text-xl font-semibold`
- Description: `text-base text-muted-foreground`
- Content gap: `space-y-6`
- Footer buttons: `size="lg"` with `gap-3`

### 5.7 Sheets (Side Panels)

- Width: `w-[480px]` minimum
- Padding: `p-8`
- Title: `text-xl font-semibold`
- Close button: `h-10 w-10`
- Content spacing: `space-y-8`

### 5.8 Sidebar Navigation

- Item height: `h-11` (44px)
- Item padding: `px-4`
- Item text: `text-base`
- Item icon: `h-5 w-5`
- Icon-to-label gap: `gap-3`
- Group label: `text-sm font-medium text-muted-foreground`
- Between groups: `space-y-6`
- Active item: `bg-accent text-accent-foreground`

---

## 6. Anti-Patterns

1. **Cramped forms** — never `space-y-4` between fields. Minimum `space-y-6`, prefer `space-y-8`
2. **Small buttons** — never `size="sm"` as primary. Always `lg` or `xl`
3. **Short inputs** — never `h-9`. Always `h-12` minimum
4. **Tight card padding** — never `p-4`. Always `p-8`
5. **Text-xs for readable content** — only for timestamps and metadata
6. **Stacking without gaps** — every visual group needs breathing room
7. **Sharp corners on large elements** — `rounded-xl` on cards, `rounded-lg` on controls
8. **Missing hover states** — interactive cards need `hover:shadow-md transition-shadow`
9. **Full-width forms without max-width** — always `max-w-2xl` or `max-w-lg`
10. **Buttons that don't feel clickable** — size, padding, hover state must invite the click

---

## 7. Checklist

- [ ] Buttons `h-12` (lg) or `h-14` (xl) — never `h-9` for main actions
- [ ] Inputs `h-12` with `text-base`
- [ ] Card padding `p-8`
- [ ] Between fields: `space-y-6` minimum, prefer `space-y-8`
- [ ] Between sections: `space-y-10` or `space-y-12`
- [ ] Page title `text-4xl font-bold tracking-tight`
- [ ] Body text `text-base` (16px)
- [ ] Cards `rounded-xl`, buttons `rounded-lg`
- [ ] Interactive cards `hover:shadow-md transition-shadow`
- [ ] Page padding: `px-6 md:px-10 lg:px-16` / `py-10 lg:py-16`
- [ ] Auth/onboarding CTA: `size="xl" w-full`
- [ ] Settings form width: `max-w-2xl`
- [ ] Data tables: `h-16` rows, `text-base` cells, `px-6` padding
- [ ] Numeric values use `tabular-nums`
- [ ] Mobile: buttons `w-full`, inputs `h-12`
- [ ] All spacing on 4px grid
- [ ] Dark mode works (CSS variables)
