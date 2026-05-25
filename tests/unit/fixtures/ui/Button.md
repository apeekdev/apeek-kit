# UI Component: Button

**Type**: Atom
**Feature**: specs/001-test/spec.md
**User Story**: -
**Figma**: https://figma.com/file/DEF456
**Created**: 2026-02-03

---

## Props

| Prop | Type | Required | Default |
|------|------|----------|---------|
| `variant` | `'primary' \| 'secondary'` | No | `'primary'` |
| `disabled` | `boolean` | No | `false` |
| `onClick` | `() => void` | No | - |

---

## States

| State | Trigger | Figma Frame | CSS Class |
|-------|---------|-------------|-----------|
| Default | - | [link] | `.btn` |
| Hover | Mouse over | [link] | `.btn:hover` |
| Disabled | `disabled=true` | [link] | `.btn--disabled` |

---

## Accessibility

- **Role**: `button`
- **Keyboard**: Enter/Space → onClick
