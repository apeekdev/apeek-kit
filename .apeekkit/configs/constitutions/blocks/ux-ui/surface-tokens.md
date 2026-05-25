# Surface & Token Architecture

Rules for color primitives, elevation hierarchy, and border treatment in portal/dashboard interfaces.

## Color Primitives

Every color MUST trace back to one of these categories:

- **Foreground** — text colors (primary, secondary, muted)
- **Background** — surface colors (base, elevated, overlay)
- **Border** — edge colors (default, subtle, strong)
- **Brand** — primary accent
- **Semantic** — functional colors (destructive, warning, success)

Don't invent new colors. Map everything to these primitives.

## Surface Elevation

Surfaces stack. A dropdown sits above a card which sits above the page:

| Level | Surface | Example |
|-------|---------|---------|
| 0 | Base background | App canvas |
| 1 | Cards, panels | Same visual plane as base |
| 2 | Floating | Dropdowns, popovers |
| 3 | Stacked overlays | Nested dropdowns |
| 4 | Highest elevation | Rare — command palette over modal |

- Dark mode: higher elevation = slightly lighter
- Light mode: higher elevation = slightly lighter or uses shadow

## Subtlety Principle

Surfaces MUST be **barely different** but still distinguishable. Borders MUST **define regions without demanding attention**.

- **Surfaces:** difference between levels — a few percentage points of lightness, not dramatic jumps
- **Borders:** low opacity (0.05–0.12 alpha for dark mode, slightly higher for light). Border should disappear when you're not looking for it, but be findable when you need structure

**The squint test:** blur your eyes. You should still perceive hierarchy. No single border or surface should jump out.

**Common AI mistakes:**
- Borders too visible (1px solid gray instead of subtle rgba)
- Surface jumps too dramatic
- Different hues for different surfaces
- Harsh dividers where subtle borders would do

## Border Progression

| Level | Usage |
|-------|-------|
| **Default** | Standard borders |
| **Subtle/Muted** | Softer separation |
| **Strong** | Emphasis, hover states |
| **Stronger** | Maximum emphasis, focus rings |

## Control Tokens

Form controls MUST have dedicated tokens — don't reuse surface tokens:

- **Control background** — often different from surface backgrounds
- **Control border** — needs to feel interactive
- **Control focus** — clear focus indication

## Context-Aware Bases

Different areas may need different base surfaces:

- Marketing pages — darker/richer backgrounds
- Dashboard/app — neutral working backgrounds
- Sidebar — may differ from main canvas

## Alternative Backgrounds

Use contrasting backgrounds to create depth without shadows:

- Empty states in data grids
- Code blocks
- Inset panels
- Visual grouping without borders

## Controls

**Never use native form elements for styled UI.** Native `<select>`, `<input type="date">` render OS-native dropdowns. Build custom components:
- Custom select: trigger button + positioned dropdown
- Custom date picker: input + calendar popover
- Custom checkbox/radio: styled div with state management

Custom select triggers: `display: inline-flex` + `white-space: nowrap`.
