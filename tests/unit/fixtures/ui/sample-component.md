# UI Component: SampleButton

**Type**: Atom
**Feature**: specs/001-sample/spec.md
**User Story**: US1

---

## Figma References

| Source | URL | Node | Context | Maps To |
|--------|-----|------|---------|---------|
| Main | [figma...](https://figma.com/file/ABC) | `100:200` | Button | Default |

---

## Props

| Prop | Type | Required | Default | Description |
|------|------|----------|---------|-------------|
| `label` | `string` | Yes | - | Button label |
| `onClick` | `() => void` | Yes | - | Click handler |
| `disabled` | `boolean` | No | `false` | Disabled state |

---

## States

| State | Trigger | Visual | Logic |
|-------|---------|--------|-------|
| Default | Initial | Standard button | - |
| Hover | Mouse over | [VISUAL_TODO] | - |
| Disabled | disabled=true | [VISUAL_TODO] | Prevent clicks |

---

## Accessibility

- **Role**: `button`
- **ARIA**: `aria-disabled` when disabled
- **Keyboard**: Enter/Space to activate
