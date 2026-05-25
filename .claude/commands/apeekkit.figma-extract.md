---
description: Extract Figma design data in parallel per-section for downstream apeekkit.ui consumption
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

Expected format:

```
https://figma.com/design/ABC123/File — Hero section
https://figma.com/design/ABC123/File?node-id=171-823 — ForWhom
--feature-dir {absolutePath}
```

## Language

All **produced project documentation** MUST be written in **English** where applicable.
Source operational artifacts MUST remain in English (commands, templates, memory).
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## Outline

You are a **read-only Figma extraction agent**. Your output — `figma-extract/*.md` files — will be consumed by `apeekkit.ui` to generate UI component specifications without direct Figma MCP calls.

**Analogy**: Like `apeekkit.research-epic` extracts codebase data into `shared-research.md`, you extract Figma data into structured per-section files. The orchestrator passes the path — downstream agents read the files themselves.

**Zero additions policy**: Extract ONLY what exists in Figma. Never invent, improve, or add elements. If data is missing → `[EXTRACT_INCOMPLETE]` marker.

## Step 1 — Parse Arguments

Extract from `$ARGUMENTS`:

1. **Figma URLs**: All lines matching `https://figma\.com/(design|file|board|make)/[^\s)]+`
   - Parse each URL: extract `fileKey`, `nodeId` (from `?node-id=X-Y`), description (text after `—`)
2. **FEATURE_DIR**: From `--feature-dir` flag
3. **spec.md context**: Read `{FEATURE_DIR}/spec.md` → extract user story titles for section↔story mapping

```python
parsed_urls = []
for line in arguments.split('\n'):
    match = re.search(r'https://figma\.com/(design|file|board|make)/([^/\s?]+)[^\s]*', line)
    if match:
        url = match.group(0)
        file_key = match.group(2)
        node_id_match = re.search(r'node-id=([0-9]+-[0-9]+)', url)
        node_id = node_id_match.group(1) if node_id_match else None
        description = line.split(' — ', 1)[1].strip() if ' — ' in line else None
        parsed_urls.append({
            'url': url, 'file_key': file_key,
            'node_id': node_id, 'description': description
        })
```

---

## Step 2 — Build Inventory

**Goal**: Produce a flat list of `(section_name, node_id, file_key)` for parallel extraction.

### Case A: All URLs contain node-id

If every parsed URL has a `node_id`:

- Inventory = URLs as-is (skip MCP decompose)
- Each URL = one section
- `section_name` = description from URL line, or `"Section_{index}"`
- Log: `"All URLs contain node-id — skipping inventory decompose (N sections)"`

### Case B: At least one root URL (no node-id)

For each URL **without** `node_id`:

1. Call `get_design_context(fileKey, nodeId=null, depth=1)` → parse top-level children
2. Call `get_screenshot(fileKey)` → visual map for validation
3. Each top-level child frame = one section entry:
   - `section_name` = frame name from Figma
   - `node_id` = child node ID
   - `file_key` = same as parent

Merge: URLs with node-id (Case A entries) + decomposed children (Case B entries).

**Dedup**: If a decomposed child's `node_id` matches an explicit URL → use the explicit URL's description.

### Output

```python
inventory = [
    {"section_name": "Hero", "node_id": "171-766", "file_key": "ABC123"},
    {"section_name": "ForWhom", "node_id": "171-823", "file_key": "ABC123"},
    # ...
]
```

Log inventory table:

```
┌─────────────────────────────────────┐
│  Figma Inventory (N sections)       │
├─────┬───────────┬──────────┬────────┤
│  #  │ Section   │ Node     │ Source │
│  1  │ Hero      │ 171-766  │ URL    │
│  2  │ ForWhom   │ 171-823  │ URL    │
│  3  │ About     │ 171-900  │ decomp │
└─────┴───────────┴──────────┴────────┘
```

---

## Step 2.5 — Page Spacing Map

**Purpose**: Extract inter-section gaps from the root frame so implement can set correct spacing between sections (not generic `py-20`).

1. Call `get_metadata(fileKey, rootNodeId)` where rootNodeId = the full desktop frame (e.g., `171:765`)
2. From the response XML, extract top-level children: each `<frame>` with its `y` and `height` attributes
3. Compute gap between consecutive sections:
   ```
   gap[i] = sections[i+1].y - (sections[i].y + sections[i].height)
   ```
4. Write **Page Spacing Map** into `_index.md`:

   ```markdown
   ## Page Spacing Map (from root frame {rootNodeId})

   | #   | From    | To          | Gap (px) |
   | --- | ------- | ----------- | -------- |
   | 1   | Hero    | ForWhom     | 120      |
   | 2   | ForWhom | AccentBlock | 120      |
   | ... | ...     | ...         | ...      |

   **Recommendation**: If all gaps identical → `gap-[{value}px]` on `<main>` wrapper.
   If gaps vary → per-section `mt-[{value}px]` (values in table above).
   ```

> This is pure arithmetic from XML coordinates — zero interpretation, zero fabrication risk.

---

## Step 3 — Global Constraints

Before per-section extraction, capture global data:

1. **Artboard width**: `get_metadata(fileKey, rootNodeId)` → parse `width` attribute of root frame
   - This is the master constraint for all sections
   - If root URL has no node-id, use the file root
2. **Global tokens**: `get_variable_defs(fileKey)` → extract design tokens (colors, spacing, typography scales)
   - Filter to tokens actually used in this file (if API supports)

Store for inclusion in `_index.md`.

---

## Step 4 — Parallel Section Extraction

**Batch size**: Up to 5 parallel Agent invocations per batch. If N > 5, process in batches.

For each section in inventory, launch an Agent with this prompt:

```
Extract Figma design data for section "{section_name}" (node {node_id}, file {file_key}).

You are a Figma data extractor. Follow the extract template EXACTLY.

## Instructions

1. Call get_metadata(fileKey="{file_key}", nodeId="{node_id}") → XML tree
   - Parse parent-child relationships → DOM Tree section
   - Parse element positions (x, y, width, height) → Positions section
   - Parse artboard/frame dimensions → Global Constraints

2. Call get_design_context(fileKey="{file_key}", nodeId="{node_id}", depth="deep")
   - Parse JSX classNames → Layout, Flex Containers, Typography, Colors sections
   - Parse text content from JSX → Text Content section (VERBATIM, never improve)
   - Parse dimensions from classNames ONLY (gap, padding, width, height, border-radius)
   - NEVER estimate dimensions from screenshots

3. Call get_screenshot(fileKey="{file_key}", nodeId="{node_id}")
   - Cross-check text content against screenshot
   - Identify assets (images, icons, illustrations) → Assets section
   - Do NOT use screenshots for dimension estimation

4. Call get_variable_defs(fileKey="{file_key}", nodeId="{node_id}") (if available)
   - Map colors/spacing to design tokens → Colors table Token column

5. **Cross-check: get_metadata vs get_design_context for absolute elements**
   - From get_metadata XML: list ALL child nodes with absolute positions (x, y coordinates)
   - From get_design_context JSX: list ALL elements with `className="absolute ..."`
   - If a node exists in metadata but NOT in JSX → Figma MCP dropped it (known non-deterministic behavior)
   - For each dropped node: record in "## Absolute Elements" table with `status: dropped_from_jsx`
     Include coords from metadata (x, y, w, h) so implement can position manually
   - For each node in BOTH: copy exact className from JSX into "## Absolute Elements" table
   - This catches small decorative elements (Union arrows, connectors, badges) that MCP inconsistently includes

## Output Format

Read the template from: .apeekkit/templates/figma-extract-template.md
Replace ALL placeholders with extracted data.
Write output to: {FEATURE_DIR}/figma-extract/{section_name}.md

## Rules (Zero Additions Policy)

- Extract ONLY what exists in Figma nodes
- Use EXACT colors (no semantic substitution unless token found)
- Text VERBATIM — no paraphrasing, shortening, or "improvements"
- Dimensions from get_design_context classNames ONLY
- If data missing or MCP unavailable → [EXTRACT_INCOMPLETE] marker
- DOM tree from get_metadata XML = blueprint for implementation
```

### Error handling per section

| Agent result        | Action                                                                          |
| ------------------- | ------------------------------------------------------------------------------- |
| Success             | Write `figma-extract/{section_name}.md`                                         |
| MCP unavailable     | Write partial file with `[EXTRACT_INCOMPLETE]` markers, set `status: "partial"` |
| Agent timeout/crash | Log WARNING, skip section, add to `_index.md` as `status: "failed"`             |

**Partial failure is NOT a full failure.** If ≥1 section extracted successfully → proceed. Only fail if ALL sections fail.

---

## Step 4.5 — Asset Download

**Purpose**: Download actual image/vector assets so implement can reference real files, not broken paths.

After all section extractions complete, collect all image assets from extract files:

1. **Collect asset list**: Scan each `figma-extract/{Section}.md` for the `## Assets` table. Extract entries with `Type: image` or `Type: vector` that have a Figma MCP URL or node ID.

2. **⛔ Detect composite icons BEFORE downloading** (RC-15):
   - In the raw JSX, find parent nodes with `data-name="Icon"` or `data-name="Container"` that:
     - Are ≤64×64px in size
     - Contain ONLY Vector/path children (no text, no frames)
   - These are **composite icons** — multiple SVG paths that form one visual element
   - Do NOT download each child Vector separately — download the **parent** as one asset:
     - Use `get_screenshot(fileKey, parentNodeId)` to get the icon as a single PNG/SVG
     - In Asset Mapping, record the **parent node ID**, not children
   - If raw JSX shows `const imgVector`, `const imgVector1`, `const imgVector2` all inside one parent Icon → that's ONE icon, not three assets

3. **Download each asset**:

   ```bash
   curl -sL "{figma_mcp_asset_url}" -o "public/images/{section}-{asset_name}.bin"
   file "public/images/{section}-{asset_name}.bin"  # detect actual type
   mv "public/images/{section}-{asset_name}.bin" "public/images/{section}-{asset_name}.{ext}"
   ```

   - Use `file` command to detect real type (SVG, PNG, JPEG)
   - Rename with correct extension
   - For SVGs: check `fill` attribute against design context color (RC-6 fix)

4. **If asset URL not available** (only node ID): use `get_screenshot(fileKey, nodeId)` as fallback to get a raster version. Mark as `[ASSET_RASTER_FALLBACK]`.

5. **Write Asset Mapping** to `_index.md`:

   > **FIX-028 contract**: the Asset Mapping table must use **concrete paths** (`public/images/<section>/<name>.<ext>`), not category labels (`Cover images ~6`). Downstream `apeekkit.asset-download` uses these paths to fetch and verify assets. Downstream `apeekkit.implement-ui` has `AssetMappingConsumed` gate that requires ≥80% of these paths to appear in `src/`. Paths format: kebab-case section directory + semantic asset name.

   Schema (required columns):

   ```markdown
   ## Asset Mapping

   | Section   | Asset Path                          | JSX Target Hint                        | Status  |
   | --------- | ----------------------------------- | -------------------------------------- | ------- | ------------ |
   | Hero      | public/images/hero/hero-photo.png   | Hero background                        | pending |
   | About     | public/images/about/about-photo.png | About portrait                         | pending |
   | Formats   | illustration                        | public/images/formats-illustration.svg | SVG     | fill checked |
   | CTAFooter | qr-code                             | public/images/cta-qr-code.svg          | SVG     |              |
   ```

6. **Update section extract files**: In each `{Section}.md`, replace MCP URLs in Assets table with local paths from the mapping.

> **Why here, not in implement**: MCP asset URLs expire in 7 days. By download time in implement (hours/days later), URLs may be dead. Download immediately during extract.

---

## Step 4.6 — Raw JSX Preservation

**Purpose**: Save raw `get_design_context` output for verify anti-fabrication checks.

For each section extracted in Step 4:

1. Save the raw JSX response from `get_design_context` to `figma-extract/{Section}.raw.txt`
2. This is the **ground truth** — verify-ui can diff extract.md vs raw.txt
3. If an element exists in extract.md but NOT in raw.txt → fabrication
4. If an element exists in raw.txt but is visually hidden (behind another element) → mark `[HIDDEN_IN_FIGMA]` in extract.md

> Do NOT process or clean the raw output. Save as-is.

---

## Step 5 — Write \_index.md

After all sections complete, write `{FEATURE_DIR}/figma-extract/_index.md`:

```markdown
# Figma Extract Index

**Extracted:** {ISO8601 timestamp}
**Source URLs:** {count} URLs → {count} sections
**Status:** {all_success | partial | all_failed}

## Global Constraints

- **Design viewport:** {W}px (Figma artboard — the canvas width the designer worked on)
- **Max content width:** max-w-[{W'}px] (projet-specific; if root frame has an inner "Container" auto-layout frame, use its width — otherwise 1440px default, NEVER equal to viewport width)

> **FIX-032 contract**: do NOT write `"Container: 1920×…"` or conflate viewport width with rendered container. Downstream `ContainerComponentUsed` gate enforces `max-w-[Npx]` (or `<Container>` import) in every `src/components/sections/*.tsx`. The **Max content width** value flows into `ui/*.md Layout (desktop)` and eventually into `<Container>` component.

## Global Tokens

| Token | Value | Usage |
| ----- | ----- | ----- |

{extracted design tokens}

## DS Mapping Hints (FIX-024)

After extracting raw tokens, attempt to discover project DS:

- Glob for `tailwind.config.{js,ts,cjs}` (exclude node_modules), read `fontFamily`
- Glob for `globals.css` / `global.css`, read `--font-family` CSS variable

If discovered, append mapping hints:

| Raw Token          | DS Equivalent                            | Note                             |
| ------------------ | ---------------------------------------- | -------------------------------- |
| font-family: Onest | ⚠️ Inherited from body (`--font-family`) | Do NOT hardcode `font-['Onest']` |
| font-family: Inter | ⚠️ Fallback in `--font-family`           | Do NOT hardcode `font-['Inter']` |
| 14px               | text-sm                                  | Standard tailwind size           |
| 16px               | text-base                                | Standard tailwind size           |
| ...                | ...                                      | ...                              |

> These hints help `apeekkit.implement-ui` avoid DS token violations (RC-DS).

## Page Spacing Map (from root frame)

| #   | From | To  | Gap (px) |
| --- | ---- | --- | -------- |

{computed from Step 2.5}

**Recommendation**: {if all gaps identical: "gap-[Xpx] on main wrapper" | else: "per-section mt-[Xpx]"}

## Sections

| #   | Section | Node    | Status  | File                     | Raw                                |
| --- | ------- | ------- | ------- | ------------------------ | ---------------------------------- |
| 1   | Hero    | 171-766 | success | [Hero.md](Hero.md)       | [Hero.raw.txt](Hero.raw.txt)       |
| 2   | ForWhom | 171-823 | success | [ForWhom.md](ForWhom.md) | [ForWhom.raw.txt](ForWhom.raw.txt) |
| 3   | About   | 171-900 | partial | [About.md](About.md)     | [About.raw.txt](About.raw.txt)     |

## Asset Mapping

| Section | Asset | File | Type | Notes |
| ------- | ----- | ---- | ---- | ----- |

{from Step 4.5 — local file paths after download}

## Extraction Notes

{any warnings, partial failures, skipped sections}
```

---

## Step 6 — Return

```json
{
  "status": "success | partial | failure",
  "artifact": "figma-extract/_index.md",
  "decisions": [
    "Artboard width: {W}px — downstream must use max-w-[{W}px]",
    "Extracted {N}/{total} sections successfully"
  ],
  "warnings": ["list of failed/partial sections, if any"],
  "context_export": {
    "decisions": "Figma artboard width: {W}px. Global tokens: {list}.",
    "constraints": "Container max-width must match artboard ({W}px, not 1280px default). {N} sections extracted to figma-extract/*.md — apeekkit.ui reads from path."
  }
}
```

**context_export** is consumed by the orchestrator's `accumulatedContext` mechanism. Include only architectural constraints, not per-section data.

---

## Behavioral Invariants

1. **Read-only**: This agent never modifies source code, spec.md, plan.md, or ui/\*.md
2. **Zero additions**: Never invent elements not present in Figma metadata/design context
3. **Verbatim text**: Copy ALL text exactly as found — no editorial improvements
4. **Dimensions from code only**: Use `get_design_context` classNames, never screenshot estimation
5. **DOM tree = Figma tree**: `get_metadata` XML parent-child relationships are the structural blueprint
6. **Partial success is success**: Extract what you can, mark failures, let downstream handle fallback
7. **No context accumulation**: Each parallel Agent extracts independently. No cross-section state.
8. **Template compliance**: Every section file MUST follow `figma-extract-template.md` exactly

## Asset Download Rules (from observed failures)

When downloading assets from Figma MCP URLs (`https://www.figma.com/api/mcp/asset/...`):

1. **Asset type detection**: Figma MCP returns binary data without content-type headers.
   After download, run `file <path>` to determine actual type. Rename extension accordingly:
   - `file` reports "SVG Scalable Vector Graphics" → `.svg`
   - `file` reports "PNG image data" → `.png`
   - `file` reports "JPEG image data" → `.jpg`
     **Do NOT trust the URL or assume type from context.**

2. **SVG fill color audit**: After downloading SVG assets, check `fill` attributes.
   Figma MCP returns SVG with the **master component's** fill color, NOT the instance override.
   Cross-reference with `get_design_context` JSX output to get the actual rendered color.
   If fill differs → update SVG fill to match the design context color.
   Common pattern: `fill="var(--fill-0, #COLOR)"` — the #COLOR is the default, not instance.

3. **Record in extract file**: For each downloaded asset, record in the Assets table:
   - Actual file type (from `file` command)
   - Fill color (for SVGs)
   - Whether fill was overridden from MCP default

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_FIGMA_EXTRACT.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_FIGMA_EXTRACT)

### Consumes

- `{FEATURE_DIR}/spec.md`

### Produces

- `{FEATURE_DIR}/figma-extract/_index.md` — required
- `{FEATURE_DIR}/figma-extract/*.md` — cardinality: 1..n

### Post-conditions (validated by bash gate)

- **`IndexMdPresent`**: figma-extract/_index.md exists
- **`NoEmptyExtracts`**: each figma-extract/*.md > 100 bytes
- **`AssetMappingSection`**: _index.md contains '## Asset Mapping' section

<!-- /GENERATED FROM CONTRACT -->
