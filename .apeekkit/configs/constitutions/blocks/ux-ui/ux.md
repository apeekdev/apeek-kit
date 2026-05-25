# User Experience Consistency

All user-facing interfaces MUST maintain visual and behavioral consistency.

## Design System

All UI components MUST use the project's design system. Custom components only when design system doesn't cover the use case — with justification.

## Loading States

- **Pages and large sections:** full-area loading indicator (spinner or progress bar)
- **Components (cards, lists, forms):** skeleton placeholders matching the shape of expected content
- No blank screens during data fetching — every async operation MUST show either indicator or skeleton

## Error Handling

User-facing errors MUST be human-readable and actionable. No raw error codes, stack traces, or technical jargon shown to end users.

## Empty States

Every list/table/collection view MUST handle the empty state:

- Large icon (muted, centered)
- Text below: short message like «No data yet»
- Optional call-to-action button if user can create content

## Card Grid Consistency

Cards in flex/grid layouts MUST maintain equal height within a row:

- Use `stretch` alignment or explicit equal heights
- If a card has less content — empty space or placeholder stub to preserve visual alignment
- No ragged card grids — uniform height is mandatory
- Surface treatment MUST be consistent across all cards: same border weight, shadow depth, corner radius, padding scale, and typography

## Color Semantics

Gray builds structure. Color communicates status, action, emphasis, identity. Unmotivated color is noise.

## Navigation Context

Screens MUST have grounding: navigation, location indicator, user context. Sidebar: consider same background as main content, subtle border for separation.

## Accessibility

WCAG 2.1 Level AA compliance MUST be maintained. Semantic HTML, ARIA labels, keyboard navigation, and sufficient color contrast are mandatory.

## Iconography

Icons clarify, not decorate — if removing an icon loses no meaning, remove it. Consistent icon set throughout. Standalone icons get subtle background containers.

## Animations & Transitions

Fast and functional. MUST respect `prefers-reduced-motion` user preference.

- Micro-interactions: ~150ms
- Larger transitions: 200–250ms
- Easing: smooth deceleration
- No spring/bounce in professional interfaces

## Internationalization

If i18n is required, all user-facing strings MUST go through the i18n system from day one. No hardcoded strings in components.
