---
description: Download Figma assets (logos, icons, mockups, decorative SVG) to public/images/ + update _index.md Asset Mapping with concrete paths
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

Expected format:

```
--feature-dir {absolutePath}
```

## Language

All **produced project documentation** MUST be in **English** (Asset Mapping descriptions, diagnostic messages). Source artifacts (paths, file-names) stay in English/kebab-case.

## Outline

You are an **asset-download agent** for landing pipeline. You bridge the gap between `apeekkit.figma-extract` (which produces per-section extracts with Figma asset URLs) and `apeekkit.implement-ui` (which consumes concrete `public/images/<section>/<file>.<ext>` paths in JSX).

**Why this phase exists**: without it, implement-ui has nothing to connect — agents resort to inventing `getAbbreviation()` fallbacks or leaving `bg-[#2d2d3f]` placeholders. This was root cause of V003/V014/V017/V018/V023 regressions (FIX-028 post-mortem).

**Zero-invention policy**: download ONLY what exists in Figma. Never stub missing assets with synthetic SVGs. If download fails — emit `[ASSET_UNAVAILABLE]` marker, let downstream handle it.

---

## Step 1 — Parse Arguments and Locate Artifacts

Extract `--feature-dir` path. Read:

1. `{FEATURE_DIR}/figma-extract/_index.md` — current Asset Mapping (may be category-level, needs upgrading)
2. `{FEATURE_DIR}/figma-extract/*.md` (each section + its `_mobile.md`) — look for:
   - `## Assets` / `## Asset Mapping` section
   - Raw Figma asset URLs (mcp://... or asset-IDs)
   - Node-IDs of asset Instances
3. `{FEATURE_DIR}/figma-extract/*.raw.txt` — JSX with `src={imgXXX}` references

---

## Step 2 — Build Concrete Asset Manifest

For each section, produce manifest entries. Format:

```json
{
  "section": "Hero",
  "assets": [
    {
      "figma_node_id": "45:688",
      "source_type": "image|svg|icon",
      "target_path": "public/images/hero/logo.svg",
      "jsx_ref_hint": "imgApeekLogo",
      "format": "svg",
      "expected_dimensions": {"width": 144, "height": 42}
    },
    ...
  ]
}
```

Rules:

- **target_path** = `public/images/<section-kebab>/<semantic-name>.<ext>`
- **semantic-name**: derive from Figma layer name (e.g. "Apeek Logo" → `apeek-logo.svg`, "iPhone Mockup" → `iphone-mockup.png`). Preserve PascalCase names from Figma for clarity.
- **format detection**:
  - Vector (Figma `Vector`, `Icon`, `Logo` layer types) → SVG
  - Raster (`Image`, `Photo`, screenshots) → PNG
  - Solid background with gradient → SVG
- **Semantic grouping**: client logos → `public/images/clients/`, tech stack → `public/images/tech-stack/`, etc.

If a section has NO assets in Figma (e.g. Stats is text-only) → skip, don't generate entries.

---

## Step 3 — Download Each Asset via Figma MCP

For each manifest entry, use one of these tool calls (in priority order):

### 3a. SVG / Vector assets → `get_image_fills` or inline SVG extraction

```python
# Preferred: export as SVG from Figma Node
svg_content = mcp_figma_get_design_context(
    fileKey=fileKey,
    nodeId=entry.figma_node_id,
    format="svg"  # if supported
)
# Fall back to get_screenshot with svg=true if context returns fragment
```

Write result to `{FEATURE_DIR}/../public/images/<section>/<name>.svg`.

If SVG contains CSS variables for tint (e.g. `currentColor`, `var(--...)`), preserve them — downstream may need to re-tint for dark/light themes.

### 3b. Raster assets → `get_screenshot` with scale=2

```python
png_data = mcp_figma_get_screenshot(
    fileKey=fileKey,
    nodeId=entry.figma_node_id,
    scale=2  # retina by default
)
```

Write binary to PNG path. Use Write tool with mime hint if needed.

### 3c. Fallback — `get_image_fills` returning CDN URL

```python
urls = mcp_figma_get_image_fills(fileKey, entry.figma_node_id)
# Then curl the URL:
curl -sSL "{url}" -o public/images/<section>/<name>.<ext>
```

### 3d. If ALL fail — mark as `[ASSET_UNAVAILABLE]`

Write placeholder SVG with failure marker (so implement-ui gets a visible signal, not silently missing):

```svg
<!-- [ASSET_UNAVAILABLE] {nodeId}: MCP download failed -->
<svg xmlns="..." viewBox="0 0 100 100"><rect fill="#ff0000" opacity="0.2"/>
  <text x="50%" y="50%" text-anchor="middle">ASSET MISSING</text>
</svg>
```

---

## Step 4 — Update `_index.md` Asset Mapping

Replace category-level mapping with concrete path table. Schema:

```markdown
## Asset Mapping

| Section      | Asset Path                                | JSX Target Hint          | Status               |
| ------------ | ----------------------------------------- | ------------------------ | -------------------- |
| Header       | public/images/header/apeek-logo.svg       | Header logo              | ✅ downloaded        |
| Hero         | public/images/hero/decorative-frame.svg   | Floating decoration 1/8  | ✅ downloaded        |
| Hero         | public/images/hero/chat-icon.svg          | Floating decoration 2/8  | ❌ ASSET_UNAVAILABLE |
| ServicesGrid | public/images/services-grid/uberzoo-1.png | UberZOO phone mockup 1/4 | ✅ downloaded        |
| ...          | ...                                       | ...                      | ...                  |
```

Path format is **machine-parseable** by `AssetMappingConsumed` gate (regex `public/images/[\w-]+/[\w.-]+\.(svg|png|jpg|webp)`).

---

## Step 5 — Report Summary

At end of phase, emit summary:

```
Asset Download Summary:
- 47 assets total (across 11 sections)
- 45 downloaded successfully
- 2 marked [ASSET_UNAVAILABLE] (see diagnostic below)

Per-section:
  Header:     1/1  (100%)
  Hero:       6/8  (75%) — 2 decorative icons failed MCP fetch
  ServicesGrid: 12/12 (100%)
  ...

Total size: 8.2 MB
```

---

## Behavioral Invariants

1. **Read-only to source code**: never modify `.tsx`, `.css`, `.ts` — only write to `public/images/` + `figma-extract/_index.md`.
2. **Zero invention**: never create synthetic SVGs (logos/icons/mockups) that weren't in Figma. If MCP fails repeatedly — `[ASSET_UNAVAILABLE]` marker, not fake asset.
3. **Idempotent**: re-running overwrites existing files only if Figma extract changed (check file mtime vs extract mtime). Safe to run on resume.
4. **Semantic naming**: `public/images/<section>/<purpose>-<variant>.<ext>` — e.g. `hero/decorative-chat-icon.svg`, not `hero/_frame_45_688.svg`.
5. **Format correctness**: SVG for vectors (scalable, tintable); PNG for raster (photos, UI mockups); WebP only if original Figma export format is WebP.
6. **No upscaling raster**: respect Figma source dimensions. `scale=2` for retina means 2x the logical CSS pixels — fine for Next.js `<Image>`.

## Post-conditions (bash gate validates)

- `AssetsDownloaded`: `find public/images -type f | wc -l ≥ 20` (empirical minimum for landing — 11 sections × 2 avg)
- `AssetMappingHasConcretePaths`: `_index.md` contains ≥10 lines matching `public/images/[\w-]+/[\w.-]+\.(svg|png|jpg|webp)`
- `NoMissingAssets`: every path in Asset Mapping table exists on disk OR is `[ASSET_UNAVAILABLE]`-marked

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_ASSET_DOWNLOAD.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_ASSET_DOWNLOAD)

### Consumes

- `{FEATURE_DIR}/figma-extract/*.md` — **mobile-aware** — MUST read `*_mobile.md` files alongside desktop
- `{FEATURE_DIR}/figma-extract/_index.md`

### Produces

- `public/images/**/*.{svg,png,jpg,webp}` — cardinality: 20..n
- `{FEATURE_DIR}/figma-extract/_index.md`

### Post-conditions (validated by bash gate)

- **`AssetsDownloaded`**: minimum 20 asset files in public/images/ (landing empirical baseline)
- **`AssetMappingHasConcretePaths`**: _index.md Asset Mapping contains concrete public/images/... paths (≥10)
- **`NoMissingAssetsInMapping`**: each path in Asset Mapping exists on disk OR is marked ASSET_UNAVAILABLE
- **`SvgHasAbsoluteDimensions`**: downloaded SVGs have absolute width/height attrs (not '100%'), otherwise naturalWidth=0 in browser — logo invisible
- **`SvgValidViewBox`**: downloaded SVGs have valid viewBox='minX minY W H' — without it browser cannot correctly scale (may render at natural size instead of width/height from <img>)
- **`PngIconsHaveTransparency`** **(warn)**: warn if PNG named icon-*/logo-* has no alpha channel (colorType 4 or 6). Without alpha the icon renders on white background instead of blending with dark section

<!-- /GENERATED FROM CONTRACT -->
