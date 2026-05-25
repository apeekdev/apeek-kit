# UI Component: ShareDialog

**Type**: Organism
**Feature**: specs/008-knowledge-base/spec.md
**User Story**: US1, US2

---

## Figma References

| Source | URL             | Node       | Context       | Maps To |
| ------ | --------------- | ---------- | ------------- | ------- |
| Basic  | [figma...](URL) | `290:5997` | Default state | Default |

---

## Visual Implementation

<!-- EXPERT_NOTE: Title uses 18px medium, NOT semibold - source: ui-analysis.md:453 -->
<!-- EXPERT_NOTE: Dropdown width is 224px, NOT 239px - source: ui-analysis.md:525 -->
<!-- EXPERT_NOTE: RadioIndicator fill is #0a0a0a (black), NOT #155dfc - source: ui-analysis.md:612 -->

[MCP_UNAVAILABLE] Figma MCP was not accessible during generation.

| Property       | Value | Status        |
| -------------- | ----- | ------------- |
| Dialog width   | 580px | [VISUAL_TODO] |
| Dropdown width | 224px | [VISUAL_TODO] |

---

## Props Interface

| Prop      | Type         | Required | Default | Description                |
| --------- | ------------ | -------- | ------- | -------------------------- |
| `onClose` | `() => void` | Yes      | -       | Close handler              |
| `users`   | `User[]`     | No       | `[]`    | [TODO] describe users prop |

---

## States

| State   | Figma Source | Trigger   | Visual     | Logic        | Visual Status |
| ------- | ------------ | --------- | ---------- | ------------ | ------------- |
| Default | Basic        | Initial   | Dialog     | -            | [VISUAL_TODO] |
| Loading | -            | API call  | Spinner    | Disable form | [VISUAL_TODO] |
| Error   | -            | API error | Red border | Show message | [VISUAL_TODO] |

---

## Behavior

### User Actions

[TODO] Complete behavior section

---

## Accessibility

- **Role**: `dialog`
- **ARIA**: `aria-modal="true"`
- **Keyboard**: Escape to close

---

## Dependencies

**Uses**: Button, Input from design system
**Used By**: KnowledgeBasePage
