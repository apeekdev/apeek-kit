# Figma Extract: {Section} (node {nodeId})

**Extracted:** {ISO8601}
**File:** {fileKey}
**Status:** {success | partial}

## Global Constraints
- **Artboard width:** {W}px (from get_metadata root frame)
- **Section dimensions:** {sectionW}px × {sectionH}px

## DOM Tree (from get_metadata)

> This tree is the STRUCTURAL BLUEPRINT for implementation.
> Each `<frame>` → `<div>`, each `<text>` → `<p>`/`<span>`/`<h*>`.
> Parent-child relationships MUST be preserved 1:1 in JSX.

```
{Section}
├─ {Child1} ({type}, {role})
│  ├─ {Grandchild1} ({type}, w={W}, h={H})
│  └─ {Grandchild2} ({type})
└─ {Child2} ({type}, x={X}, y={Y})
   ├─ ...
   └─ ...
```

## Section Spacing (MANDATORY — implement MUST use these, not generic py-20)
- **Padding top:** {value}px → `pt-[{value}px]`
- **Padding bottom:** {value}px → `pb-[{value}px]`
- **Padding left/right:** {value}px → `px-[{value}px]`
- **Internal gap (children):** {value}px → `gap-[{value}px]`
- **Border-radius:** {value}px → `rounded-[{value}px]`
- **Background:** {color or none}

> Source: `get_design_context` classNames for the section root container.
> These values OVERRIDE any generic spacing pattern.
> If implement uses `py-20` instead of these values → verify-ui MUST flag it.

## Layout
- **Container:** {exact Tailwind/CSS classes from get_design_context}
- **Children layout:** {child layout description}
- **Overflow:** {visible | hidden | scroll}

## Flex Containers

| Container | Direction | Align | Justify | Gap | Wrap |
|-----------|-----------|-------|---------|-----|------|
| {name} | {row\|col} | {start\|center\|end} | {start\|center\|between\|end} | {value} | {yes\|no} |

> These flex properties define RELATIONSHIPS between siblings.
> `items-start` vs `items-center` changes vertical alignment of siblings — verify this explicitly.

## Positions (absolute coords from get_metadata, relative to section container)

| Element | X | Y | W | H | Fixed? |
|---------|---|---|---|---|--------|
| {name} | {x} | {y} | {w} | {h} | {yes\|no} |

## Typography

| Element | Font | Size | Weight | Color | Leading | Letter-spacing |
|---------|------|------|--------|-------|---------|----------------|
| {name} | {font-family} | {size}px | {weight} | {color} | {leading} | {spacing} |

## Colors

| Element | Property | Figma Value | Token (if matched) |
|---------|----------|-------------|--------------------|
| {name} | {bg\|text\|border\|fill} | {exact hex/rgba} | {token or —} |

## Text Content (verbatim — copy EXACTLY from Figma, never "improve")

| Element | Text |
|---------|------|
| {name} | {exact text from Figma} |

> Rules:
> - Copy text EXACTLY as shown — do not paraphrase, shorten, or improve
> - If text unreadable from get_design_context → use get_screenshot
> - If neither works → `[EXTRACT_INCOMPLETE]`

## Absolute Elements (from metadata × design_context cross-check)

> Implement MUST copy exact classes. Do NOT approximate positions.

| Element | Node ID | Exact Classes (from raw JSX) | X | Y | W | H | Z-Order | Status |
|---------|---------|------------------------------|---|---|---|---|---------|--------|
| {name} | {nodeId} | `{exact className from JSX}` | {x} | {y} | {w} | {h} | {1=lowest, N=highest} | {found_in_both\|dropped_from_jsx} |

> **Z-Order**: Position in raw JSX DOM order (1 = first/lowest, N = last/highest).
> Later elements render ON TOP of earlier ones. Implement MUST preserve this order
> or use explicit `z-[N]` classes. Mixing up z-order causes blobs over photos, badges behind text.

> Status `dropped_from_jsx`: element exists in get_metadata but was omitted from get_design_context JSX.
> Use metadata coordinates (X, Y, W, H) to reconstruct: `absolute left-[{X}px] top-[{Y}px] w-[{W}px] h-[{H}px]`

## Assets (vector/image nodes requiring export)

| Asset | Node ID | Type | Format | Fill/Src | Dimensions | Description |
|-------|---------|------|--------|----------|------------|-------------|
| {name} | {nodeId} | {vector\|image\|icon} | {SVG\|PNG\|JPEG} | {fill or image URL} | {w}×{h} | {description} |

> Format from `file` command after download. SVG with CSS variables (`var(...)` in fill) → use `<img>` not `<Image>`.

## States / Variants (if multiple Figma variants found for this section)

| Element | State | Visual diff from default |
|---------|-------|--------------------------|
| {name} | {hover\|active\|disabled\|error} | {description of visual change} |

## Extraction Notes

{Any warnings, incomplete data, MCP quality issues}
- {e.g., "get_variable_defs returned empty — no token mapping available"}
- {e.g., "Typography for Footer sub-section: [EXTRACT_INCOMPLETE] — node too deep"}
