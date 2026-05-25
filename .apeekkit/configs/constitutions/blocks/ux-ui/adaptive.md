# Adaptive & Responsive Design

The application MUST be fully adaptive and responsive across three device categories.

## Navigation Patterns

Two supported desktop navigation layouts:

### Option A: Sidebar (left side)

| Device | Viewport | Default state | Behavior |
|--------|----------|---------------|----------|
| Desktop | ≥ 1024px | Expanded | User can collapse to icon-only mode |
| Tablet | 768px – 1023px | Collapsed (icon-only) | User can expand; overlay on content (no layout push) |
| Mobile | < 768px | Hidden | Bottom navigation bar instead |

### Option B: Top navigation (no sidebar)

| Device | Viewport | Behavior |
|--------|----------|----------|
| Desktop | ≥ 1024px | Horizontal nav bar at top |
| Tablet | 768px – 1023px | Horizontal nav bar, items may collapse to menu |
| Mobile | < 768px | Bottom navigation bar |

## Data Display

| Device | Default | Alternative |
|--------|---------|-------------|
| Desktop | Tables or cards | Either format depending on context |
| Tablet | Tables or cards | Either format depending on context |
| Mobile | Cards | Tables available via explicit toggle (e.g. "Show as table") |

- On mobile, list/collection data MUST default to cards or list items
- If a desktop view uses a table, mobile MUST default to card-based layout
- Table view on mobile is allowed only as opt-in switch — user explicitly toggles to table mode

## Non-negotiable Rules

- Every page and component MUST render correctly on all three breakpoints without horizontal scroll
- Touch targets on mobile and tablet MUST be at least 44×44 px (WCAG 2.1 / Apple HIG)
- Layout MUST use a mobile-first CSS approach with progressive enhancement for larger viewports
- Critical user flows MUST be tested on all three breakpoints (automated viewport tests or manual QA checklist)
