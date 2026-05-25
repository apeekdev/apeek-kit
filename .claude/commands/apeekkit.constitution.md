---
description: Create or update the project constitution from interactive or provided principle inputs, ensuring all dependent templates stay in sync.
handoffs:
  - label: Build Specification
    agent: apeekkit.specify
    prompt: Implement the feature specification based on the updated constitution. I want to build...
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Write all output documents in English.

Target specs MUST remain in English:

- Constitution (`.apeekkit/memory/constitution.md`)
- Output specs (`specs/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Outline

You are updating the project constitution at `.apeekkit/memory/constitution.md`. This file is a TEMPLATE containing placeholder tokens in square brackets (e.g. `[PROJECT_NAME]`, `[PRINCIPLE_1_NAME]`). Your job is to (a) collect/derive concrete values, (b) fill the template precisely, and (c) propagate any amendments across dependent artifacts.

**Note**: If `.apeekkit/memory/constitution.md` does not exist yet, it should have been initialized from `.apeekkit/templates/constitution-template.md` during project setup. If it's missing, copy the template first.

## Preset Configurations

When creating a **new** constitution (no existing `.apeekkit/memory/constitution.md`), you MUST offer the user a choice between:

1. **Start from a preset configuration** — use a ready-made config template tailored to a specific project type. Presets provide a complete, opinionated default stack, principles, and bootstrap rules that can be customized after selection.
2. **Start from scratch** — fill the blank constitution template interactively based on user input.

### Available Presets

Two formats are supported: **monolithic configs** (one file, broad preset) and **modular blocks** (preset lists atomic blocks that can be mixed/replaced).

**Monolithic preset configs:**

| Preset            | Config File                                    | Description                                                                                                                                                                                                                            |
| ----------------- | ---------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Web Services**  | `.apeekkit/configs/constitution-config-web.md`  | Full-stack web application (frontend + backend + infrastructure). Includes: Node.js/Express backend, React/Vite frontend, PostgreSQL + Redis + PgBouncer, Docker multi-stage builds, GitLab CI/CD, pnpm monorepo.                      |
| **Frontend Demo** | `.apeekkit/configs/constitution-config-demo.md` | Frontend-only demo/MVP project (no backend, no database, no containers). Includes: React/Vite CSR SPA, React Router v7, TanStack Query, Zustand, shadcn/ui + Radix UI, Tailwind CSS, demo auth (hardcoded credentials), pnpm monorepo. |

**Modular block-based presets** (can be customized by adding/removing individual blocks — see [constitution-templating.md](../../.apeekkit/configs/constitutions/constitution-templating.md)):

| Preset                          | Preset File                                                          | Description                                                                                                                                                                                                                |
| ------------------------------- | -------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Web Fullstack (modular)**     | `.apeekkit/configs/constitutions/presets/preset-web-fullstack.md`     | Same scope as Web Services, but composed from atomic blocks (stack, data, security, ux-ui, build-deploy, principles). Preferred for projects that may need to swap individual concerns (e.g., auth-demo vs user-sessions). |
| **Frontend Demo MVP (modular)** | `.apeekkit/configs/constitutions/presets/preset-frontend-demo-mvp.md` | Same scope as Frontend Demo, composed from blocks. Easier to extend (e.g., add a security block later).                                                                                                                    |
| **Custom assembly**             | `.apeekkit/configs/constitutions/blocks/`                             | Pick individual blocks across 8 categories: stack, data, security, ux-ui, build-deploy, developing, principles, bootstrap. Useful when no preset fits the project archetype.                                               |

### Preset as Requirements Source

Preset configuration files serve as **authoritative requirements sources** for both creation and update of the constitution. The config file's sections marked with **IMPORTANT: ALL requirements MUST be transferred in full** define non-negotiable baseline requirements.

**Preset loading is MANDATORY** in all scenarios — creation and update alike. The preset config MUST be loaded and used as a requirements checklist to validate that the constitution satisfies all baseline requirements defined in the config.

### Preset Selection Flow (New Constitution)

When creating a **new** constitution (no existing `.apeekkit/memory/constitution.md`):

1. **Analyze user input** to determine preset relevance:
   a. If the user **explicitly names a preset** (e.g. "use Web Services preset", "config-web") — select it immediately, skip to step 3.
   b. If the user describes a project without naming a preset — use the **Available Presets table above** to score relevance based on the user's description (tech stack keywords, project type, domain), and **recommend up to 3 best-matching presets** ranked by relevance. Present them as a numbered list with brief rationale for each match. **Do NOT scan or read config files at this stage** — use only the preset name and description from the table.
   c. If no presets match the user's description — offer to start from scratch.
2. **User selects** one of the recommended presets, or opts to start from scratch.
3. If a preset is selected:
   a. Load the selected config file (e.g. `.apeekkit/configs/constitution-config-web.md`).
   b. The config file contains a **Default Tech Stack**, **Default Principles**, and **Bootstrap Rule** sections — these define the defaults that will be proposed to the user.
   c. Present the preset's tech stack and principles summary to the user for confirmation. The user may confirm, partially override, or fully replace individual items (as described in the config file itself).
   d. After confirmation, proceed to fill the constitution template using the confirmed values.
4. If the user starts from scratch: proceed with the standard interactive flow below.

**IMPORTANT:** Presets are starting points, not rigid constraints. The user always has the final say on every tech stack item and principle. The preset simply provides informed defaults to accelerate constitution creation.

### Preset Origin Metadata

When a constitution is created from a preset, the **preset origin** MUST be recorded in the constitution file. Add the following metadata block at the top of the constitution (after the Sync Impact Report HTML comment, before the first heading):

```markdown
<!-- preset-origin: constitution-config-web.md -->
```

The value is the **config file name** (without directory path). This metadata is used during updates to automatically detect the applicable preset without asking the user.

For modular presets, use the preset filename (e.g. `preset-web-fullstack.md`). For custom assemblies (no preset base), record the included blocks:

```markdown
<!-- blocks-origin: stack/backend-node.md, data/postgres.md, security/rate-limiting.md, ... -->
```

### Modular Block-Based Assembly

When the user selects a **modular preset** or **custom assembly**, follow the rules in [`.apeekkit/configs/constitutions/constitution-templating.md`](../../.apeekkit/configs/constitutions/constitution-templating.md). Key points:

1. **Blocks are authoritative requirement sources** — each block's `IMPORTANT` sections (or equivalent requirement statements) MUST be transferred in full into the assembled constitution.
2. **User interaction flow** for custom assembly: (a) show blocks grouped by category, (b) user picks blocks, (c) resolve conflicts when two blocks cover the same concern (e.g., `security/auth-demo.md` vs `security/user-sessions.md`), (d) review + confirm, (e) assemble.
3. **Conflict resolution**: when preset includes block X and user wants block Y covering the same concern, ask which to keep. Never include both silently.
4. **Semantic placement in template**: blocks don't map 1:1 to constitution sections. Route blocks to appropriate template sections:
   - `principles/*` → "I. Code Quality", "II. Testing Standards", "VI. Performance Requirements", governance sections
   - `stack/*`, `data/*`, `build-deploy/*` → "Additional Constraints / Tech Stack"
   - `security/*` → "V. Security Requirements" or dedicated Security section
   - `ux-ui/*` → "III. Design System" / UI section
   - `bootstrap/*` → applied to `001-*` feature specs, not to main constitution body
   - `developing/*` → "Development Workflow" section
5. **Source stays English, output is Russian** (per Language section at top). LLM translates block content during assembly. Do not attempt to pre-translate blocks.

### Preset Compliance Flow (Existing Constitution Update)

When updating an **existing** constitution:

1. **Detect applicable preset**: Look for `<!-- preset-origin: ... -->` metadata in the constitution file. If found — use the referenced config file. If the metadata is absent — fall back to matching the constitution's tech stack and project type against available presets. If still ambiguous — ask the user. Once determined, add or update the `<!-- preset-origin: ... -->` metadata.
2. **Load the preset config file** and parse all sections marked with `IMPORTANT: ALL requirements MUST be transferred in full`.
3. **Cross-check existing constitution** against the preset's baseline requirements:
   - For each requirement in the preset config, verify it exists in the current constitution (wording may differ, but the requirement MUST be semantically present).
   - Flag any **missing requirements** — requirements present in the preset but absent from the constitution.
   - Flag any **weakened requirements** — requirements present but with reduced scope or weaker enforcement level.
4. **Present compliance report** to the user before applying updates:
   - List missing requirements with recommendation to add them.
   - List weakened requirements with recommendation to strengthen them.
   - The user may accept, reject, or modify each recommendation.
5. **Apply updates**: Incorporate the user's requested changes AND any accepted preset compliance fixes.
6. **Document deviations**: If the user explicitly rejects a preset requirement, document the deviation and rationale in the constitution's Governance section or as an inline comment.

Follow this execution flow:

1. Load the existing constitution at `.apeekkit/memory/constitution.md`.
   - Identify every placeholder token of the form `[ALL_CAPS_IDENTIFIER]`.
   - **Load applicable preset config** (see "Preset as Requirements Source" above). For new constitutions — based on user's preset selection. For existing constitutions — detect from project type or ask user. Parse all baseline requirements from the config's `IMPORTANT` sections (Default Tech Stack, Default Principles, Bootstrap Rule).
     **IMPORTANT**: The user might require less or more principles than the ones used in the template. If a number is specified, respect that - follow the general template. You will update the doc accordingly.

   **Separation of concerns**: The constitution defines PRINCIPLES (MUST/SHOULD/MAY).
   Concrete configuration (tokens, versions, component lists) belongs in:
   - `design-system.json` — DS tokens, components, fallback mappings
   - `CLAUDE.md` — tech stack versions, project structure (auto-generated)
   - `spec_draft/` or ADRs — architectural decisions, module interfaces

2. Collect/derive values for placeholders:
   - If user input (conversation) supplies a value, use it.
   - Otherwise infer from existing repo context (README, docs, prior constitution versions if embedded).
   - For governance dates: `RATIFICATION_DATE` is the original adoption date (if unknown ask or mark TODO), `LAST_AMENDED_DATE` is today if changes are made, otherwise keep previous.
   - `CONSTITUTION_VERSION` must increment according to semantic versioning rules:
     - MAJOR: Backward incompatible governance/principle removals or redefinitions.
     - MINOR: New principle/section added or materially expanded guidance.
     - PATCH: Clarifications, wording, typo fixes, non-semantic refinements.
   - If version bump type ambiguous, propose reasoning before finalizing.

3. Draft the updated constitution content:
   - Replace every placeholder with concrete text (no bracketed tokens left except intentionally retained template slots that the project has chosen not to define yet—explicitly justify any left).
   - Preserve heading hierarchy and comments can be removed once replaced unless they still add clarifying guidance.
   - Ensure each Principle section: succinct name line, paragraph (or bullet list) capturing non‑negotiable rules, explicit rationale if not obvious.
   - Ensure Governance section lists amendment procedure, versioning policy, and compliance review expectations.

4. Consistency propagation checklist:
   - Read `.apeekkit/templates/plan-template.md` and ensure "Constitution Check" section aligns with updated principles.
   - Read `.apeekkit/templates/spec-template.md` for scope/requirements alignment.
   - Read `README.md` — update references to principles changed.
   - Do NOT propagate into command files (`.claude/commands/`) — commands read constitution at runtime.

5. Produce a Sync Impact Report (prepend as an HTML comment at top of the constitution file after update):
   - Version change: old → new
   - List of modified principles (old title → new title if renamed)
   - Added sections
   - Removed sections
   - Templates requiring updates (✅ updated / ⚠ pending) with file paths
   - Follow-up TODOs if any placeholders intentionally deferred.

6. Validation before final output:
   - No remaining unexplained bracket tokens.
   - Version line matches report.
   - Dates ISO format YYYY-MM-DD.
   - Principles are declarative, testable, and free of vague language ("should" → replace with MUST/SHOULD rationale where appropriate).
   - **Preset compliance check**: Verify the final constitution against the loaded preset config. Every baseline requirement from the preset's `IMPORTANT` sections MUST be present in the constitution (semantically, not verbatim). Any missing or weakened requirement MUST be flagged in the Sync Impact Report. If the user explicitly rejected a preset requirement during the flow, document it as an accepted deviation — do not flag it as missing.

7. Write the completed constitution back to `.apeekkit/memory/constitution.md` (overwrite).

8. Output a final summary to the user with:
   - New version and bump rationale.
   - Any files flagged for manual follow-up.
   - Suggested commit message (e.g., `docs: amend constitution to vX.Y.Z (principle additions + governance update)`).

Formatting & Style Requirements:

- Use Markdown headings exactly as in the template (do not demote/promote levels).
- Wrap long rationale lines to keep readability (<100 chars ideally) but do not hard enforce with awkward breaks.
- Keep a single blank line between sections.
- Avoid trailing whitespace.

If the user supplies partial updates (e.g., only one principle revision), still perform validation and version decision steps.

If critical info missing (e.g., ratification date truly unknown), insert `TODO(<FIELD_NAME>): explanation` and include in the Sync Impact Report under deferred items.

Do not create a new template; always operate on the existing `.apeekkit/memory/constitution.md` file.
