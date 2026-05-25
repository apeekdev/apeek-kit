# Constitution Templating Rules

This document defines the rules for assembling a project constitution from modular blocks and presets. It is consumed by `/apeekkit.constitution` during constitution creation and updates.

## Core Concepts

A **constitution** is assembled from two types of sources:

1. **Preset** — a ready-made configuration that bundles multiple blocks into a coherent whole for a specific project archetype (e.g., fullstack web service, frontend demo MVP). Presets live in `presets/`.
2. **Block** — a standalone, self-contained file covering a single concern (e.g., code quality, frontend stack, security policy). Blocks live in topic directories under `blocks/`

Presets and blocks are **not mutually exclusive** — a user may start from a preset and then add, remove, or override individual blocks.

## Directory Layout

```
constitutions/
├── presets/                    # Ready-made presets (preset-*.md)
├── blocks/                    # Individual blocks grouped by category subdirectories
└── constitution-templating.md # This file
```

Presets, block categories, and individual blocks are all discovered dynamically by scanning directories.

## User Interaction Flow

When `/apeekkit.constitution` is invoked (create or update), the command MUST follow this sequence:

### Step 1 — Choose Assembly Mode

Ask the user:

> **How would you like to configure the constitution?**
>
> 1. **Use a preset** — start from a ready-made configuration for a specific project type
> 2. **Custom assembly** — pick individual blocks to compose your own constitution
> 3. **Preset + customization** — start from a preset, then add/remove/override blocks

### Step 2A — Preset Selection (if mode 1 or 3)

Scan `presets/` directory, list all found presets with a short description derived from each file's `#` heading or first paragraph. Present the list and let the user choose one.

### Step 2B — Block Selection (if mode 2 or 3)

Scan `blocks/` subdirectories, present available blocks grouped by category. Each block MUST show:
- **Name** — file name without extension
- **One-line summary** — derived from the block's `#` heading or first line of content

The user selects blocks by name. Multiple selections are allowed.

### Step 3 — Customization (if mode 3)

After loading the preset, show which blocks it includes and ask:
- **Add** — select additional blocks not in the preset
- **Remove** — exclude blocks the preset includes
- **Override** — replace a preset's block with a different variant (e.g., swap `auth-demo` for `security-prod`)

### Step 4 — Review & Confirm

Before generating the constitution, display a summary of all selected blocks and ask for confirmation. The summary MUST list every block that will be included, grouped by category.

### Step 5 — Generate

Assemble the final `constitution.md` by merging all selected blocks. Each block's content is included as a section. The `IMPORTANT` transfer rules from each block MUST be preserved.

## Preset Origin Metadata

When a constitution is created from a preset, the **preset origin** MUST be recorded in the constitution file. Add the following metadata block at the top of the constitution (after the Sync Impact Report HTML comment, before the first heading):

```markdown
<!-- preset-origin: preset-web-fullstack.md -->
```

The value is the **preset file name** (without directory path). This metadata is used during updates to automatically detect the applicable preset without asking the user.

## Block Rules

1. **Independence** — Each block MUST be usable on its own without requiring other blocks. Cross-references between blocks are allowed but MUST NOT create hard dependencies.
2. **Single concern** — Each block covers exactly one topic. Do not merge unrelated concerns into a single block.
3. **Idempotent merge** — Including the same block twice MUST produce the same result as including it once. Duplicate detection is by file path.
4. **No silent drops** — When a block contains an `IMPORTANT` marker stating that requirements MUST be transferred in full, the constitution generator MUST NOT drop or weaken any requirement. The user may explicitly override individual items, but the default is full inclusion.
5. **Conflict resolution** — When two blocks define conflicting rules (e.g., `auth-demo` vs `security-prod`), the command MUST flag the conflict and ask the user to choose. Do NOT silently merge conflicting blocks.

## Preset Rules

1. **Self-documenting** — Each preset file MUST begin with a heading and a description paragraph explaining what project archetype it targets.
2. **Explicit composition** — A preset is conceptually a named collection of blocks. When a preset is loaded, the constitution command SHOULD resolve it to its constituent blocks so that the user can see and modify individual parts.
3. **Extensible** — Users can create custom presets by placing new files in `presets/`. The command discovers presets dynamically by scanning the directory.

## Adding New Blocks

To add a new block:

1. Create a `.md` file in the appropriate category directory
2. Start with a `#` heading that clearly names the concern
3. Write requirements using RFC 2119 keywords (MUST, SHOULD, MAY)
4. If the block contains non-negotiable requirements, add the `IMPORTANT` transfer marker
5. The block will be automatically discovered and presented in the block selection UI

## Adding New Presets

To add a new preset:

1. Create a file named `preset-<archetype>.md` in `presets/`
2. Start with a heading and description paragraph
3. Define all default requirements for the archetype
4. Include the `IMPORTANT` transfer marker for non-negotiable sections
5. The preset will be automatically discovered and listed in preset selection
