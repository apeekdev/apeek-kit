# Tailwind CSS — Optimization & Standardization

All styling MUST use Tailwind CSS utility classes following these optimization and standardization rules. The goal is maximum consistency, minimal bundle size, and zero style drift.

---

## 1. Token-Only Styling

- All colors, spacing, radii, and fonts MUST come from `@theme inline` design tokens
- **PROHIBITED:** arbitrary values (`text-[#ff0000]`, `p-[13px]`, `w-[347px]`) — except rare layout one-offs justified in code review
- **PROHIBITED:** inline `style` attributes for anything Tailwind covers (color, spacing, typography, layout)
- If a value is used more than once and has no token — add it to `@theme inline`, do not repeat arbitrary values

## 2. No Custom CSS

- Custom CSS files, CSS modules, `styled-components`, Emotion, or `<style>` blocks are **PROHIBITED**
- Exceptions require written justification and team approval:
  - Third-party library overrides that cannot be done with utilities
  - Complex CSS animations not covered by `tw-animate-css`
  - Print stylesheets
- When exceptions are approved, isolate them in `src/styles/overrides/` with a comment explaining why

## 3. Class Composition Standards

### 3.1 Utility ordering

Follow consistent class ordering: `layout → positioning → sizing → spacing → typography → colors → borders → shadows → effects → transitions → states`

### 3.2 Class merging

- Always use `cn()` (clsx + tailwind-merge) for conditional and composable classes
- **PROHIBITED:** string concatenation for class composition
- **PROHIBITED:** ternaries inside template literals without `cn()`

### 3.3 Variant management

- Use `class-variance-authority` (cva) for components with more than 2 visual variants
- Single-variant toggles can use simple `cn()` conditionals
- **PROHIBITED:** manual switch/if-else chains building class strings

## 4. Responsive Design

- **Mobile-first approach:** base classes for mobile, then `sm:`, `md:`, `lg:`, `xl:`, `2xl:` overrides
- Use project breakpoints only — no arbitrary breakpoints (`min-[834px]:`)
- Group responsive overrides logically per property, not scattered across unrelated properties

## 5. Dark Mode

- Use semantic color tokens (`text-foreground`, `bg-card`, `border-border`) — they auto-switch between themes
- **PROHIBITED:** hardcoded light/dark pairs when a semantic token exists
- `dark:` prefix allowed ONLY for adjustments not covered by tokens

## 6. State Variants

Standard state class patterns — use consistently across all components:

| State | Pattern | Notes |
|-------|---------|-------|
| Hover | `hover:` | Always pair with `transition-*` |
| Focus visible | `focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-*` | Ring offset per density preset |
| Active | `active:scale-[0.98]` | Subtle press feedback for buttons |
| Disabled | `disabled:opacity-50 disabled:pointer-events-none` | Standard disabled pattern |
| Aria selected | `aria-selected:bg-accent` | For selectable items |
| Data state | `data-[state=open]:` | For radix/shadcn state bindings |

- **PROHIBITED:** custom `:focus` styles — always use `focus-visible:` to avoid focus ring on click
- Transitions: `transition-colors` for color changes, `transition-shadow` for shadow changes, `transition-all` only when multiple properties animate

## 7. Layout Patterns

### 7.1 Standard layouts

| Layout | Pattern |
|--------|---------|
| Horizontal center | `flex items-center justify-center` |
| Space between | `flex items-center justify-between` |
| Stack | `flex flex-col` with `gap-*` or `space-y-*` |
| Grid | `grid grid-cols-*` with `gap-*` |
| Centered container | `mx-auto max-w-*` |
| Full-height page | `min-h-svh` (not `min-h-screen`) |

### 7.2 Spacing consistency

- Use `gap-*` for flex/grid layouts (preferred over `space-*` for new code)
- Use `space-y-*` / `space-x-*` only for simple vertical/horizontal stacks
- **PROHIBITED:** mixing `gap-*` and margin-based spacing in the same container
- **PROHIBITED:** negative margins for layout (allowed only for visual overlap effects)

## 8. Performance

- `@apply` is acceptable ONLY inside `@layer base` for element-level resets
- Keep component class strings declarative in JSX — do not extract to variables unless reused across files
- Prefer Tailwind's built-in animations and `tw-animate-css` over custom keyframes

## 9. Prohibited Patterns

| Pattern | Why | Use Instead |
|---------|-----|-------------|
| `!important` via `!` prefix | Specificity wars | Fix the cascade or use `cn()` |
| Arbitrary properties `[property:value]` | Unmaintainable | Add to theme or use a token |
| `@apply` in components | Bundle bloat | Utility classes in JSX |
| `className` prop drilling > 2 levels | Fragile coupling | cva variants or `cn()` composition |
| Hardcoded pixel values | Breaks scale | Tailwind spacing scale tokens |
| `opacity-0 pointer-events-none` for hiding | Accessibility issues | Conditional rendering or `hidden` |

## 10. Checklist

- [ ] Zero arbitrary color values — all from design tokens
- [ ] Zero arbitrary spacing values — all from Tailwind scale
- [ ] All conditional classes use `cn()` helper
- [ ] Multi-variant components use `cva`
- [ ] Responsive classes follow mobile-first order
- [ ] No custom CSS files added (or justified exception documented)
- [ ] Dark mode uses semantic tokens, not `dark:` pairs
- [ ] Focus states use `focus-visible:`, not `focus:`
- [ ] All transitions use appropriate `transition-*` class
- [ ] No `@apply` outside `@layer base`
- [ ] No `!important` overrides
- [ ] Layout uses `gap-*` consistently within each container
