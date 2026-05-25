# Plan (landing-contracts-integration fixture)

Minimal plan for integration test of contracts. Two sections.

## Technical Context

- Next.js 15 (App Router, SSG)
- TypeScript 5.x strict
- Tailwind CSS v4
- Zod
- Onest font

## Project Structure

```
src/
  app/
    layout.tsx
    globals.css
    page.tsx
  components/sections/
    hero.tsx
    competencies.tsx
```

## Sections

Hero, Competencies.

## Implementation Notes

- Each section lives in its own `src/components/sections/{name}.tsx` file.
- `page.tsx` composes sections in order and renders the landing layout.
- `layout.tsx` provides the global font, viewport meta, and overflow-x-hidden body.
- Static export via `output: "export"`; no SSR/server runtime needed.

## Constraints

- Container max-width: 1440px (desktop); responsive breakpoints at 768px.
- Extended Latin font subset must be included in font-loading config for non-ASCII strings.
- No client-side JS state — pure static layout per ADR-011 landing mode.
