# UI Component: LoginForm

**Type**: Molecule
**Feature**: specs/001-test/spec.md
**User Story**: US1
**Figma**: https://figma.com/file/ABC123
**Created**: 2026-02-03

---

## Props Interface

| Prop | Type | Required | Default | Description |
|------|------|----------|---------|-------------|
| `onSubmit` | `(data: LoginData) => Promise<void>` | Yes | - | Submit handler |
| `isLoading` | `boolean` | No | `false` | Loading state |
| `onCancel` | `() => void` | No | - | Cancel handler |

---

## States

| State | Source | Trigger | Figma Frame | Logic |
|-------|--------|---------|-------------|-------|
| Default | - | Initial render | [link] | - |
| Loading | spec.md | onSubmit called | [link] | Disable inputs |
| Error | spec.md | API error | [link] | Show error message |

---

## Behavior

### User Actions

| Trigger | Precondition | Validation | Action | Result |
|---------|--------------|------------|--------|--------|
| Click Submit | Form visible | All fields valid | Call onSubmit | Loading → Success/Error |
| Press Enter | Focus in form | Same | Same | Same |

---

## Accessibility

- **Role**: `form`
- **ARIA**: `aria-busy="true"` during loading
- **Keyboard**: Enter = submit, Escape = cancel

---

## Dependencies

**Uses**:
- `Button` from design system
- `Input` from design system

**Used By**:
- `LoginPage`
