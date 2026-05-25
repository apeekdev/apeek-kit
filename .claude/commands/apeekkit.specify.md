---
description: Create or update the feature specification from a natural language feature description.
handoffs:
  - label: Build Technical Plan
    agent: apeekkit.plan
    prompt: Create a plan for the spec. I am building with...
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

### `--input` Flag Support (FR-012)

Scan `$ARGUMENTS` for `--input <path>` flags (may appear multiple times). For each:

1. Resolve path (absolute or relative to repo root)
2. Read file content
3. Treat content as **primary description** — the rest of `$ARGUMENTS` (without `--input` parts) is supplementary context

If `--input` files are present, they become the main source for feature description, requirements, and business terms. The positional text in `$ARGUMENTS` serves as a brief label/supplement.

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

The text the user typed after `/apeekkit.specify` in the triggering message **is** the feature description. Assume you always have it available in this conversation even if `$ARGUMENTS` appears literally below. Do not ask the user to repeat it unless they provided an empty command.

Given that feature description, do this:

1. **Generate a concise short name** (2-4 words) for the branch:
   - **MANDATORY: First spec naming rule**: If the calculated feature number is `1` (i.e., this is the very first spec in the project), the short name MUST always be `app-init`, regardless of the user's feature description. This spec covers application initialization and project setup. Pass `--short-name "app-init"` to the create script.
   - Analyze the feature description and extract the most meaningful keywords
   - Create a 2-4 word short name that captures the essence of the feature
   - Use action-noun format when possible (e.g., "add-user-auth", "fix-payment-bug")
   - Preserve technical terms and acronyms (OAuth2, API, JWT, etc.)
   - Keep it concise but descriptive enough to understand the feature at a glance
   - Examples:
     - "I want to add user authentication" → "user-auth"
     - "Implement OAuth2 integration for the API" → "oauth2-api-integration"
     - "Create a dashboard for analytics" → "analytics-dashboard"
     - "Fix payment processing timeout bug" → "fix-payment-timeout"

2. **Create the feature branch** by running the script with `--short-name` (and `--json`), and do NOT pass `--number` (the script auto-detects the next globally available number across all branches and spec directories):
   - Example: `.apeekkit/scripts/bash/create-new-feature.sh "$ARGUMENTS" --json --short-name "user-auth" "Add user authentication"`

   **IMPORTANT**:
   - Do NOT pass `--number` — the script determines the correct next number automatically
   - Always include the `--json` flag so the output can be parsed reliably
   - You must only ever run this script once per feature
   - The JSON is provided in the terminal as output - always refer to it to get the actual content you're looking for
   - The JSON output will contain BRANCH_NAME and SPEC_FILE paths
   - For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot")

3. Load spec template — choose based on detected/forced route:
   - **Default**: `.apeekkit/templates/spec-template.md` (full structure)
   - **Landing mode** (ADR-011): `.apeekkit/templates/spec-minimal-template.md` when ANY of:
     - Environment has `FORCE_LANDING=1` (set by `orchestrate-headless.sh --landing`)
     - User description mentions "landing page / hero section" AND includes Figma URL AND no backend terms (API, database, WebSocket)
     - User frontmatter explicitly sets `route: LANDING_PAGE`
   - Landing spec omits data-model / contracts / user-stories sections — Figma IS the spec.

3b. **Load source document** (CRITICAL — prevents feature loss in epic mode):

- Check if the orchestrator context or epic.md contains a `Source:` field for this spec
- If `Source:` path exists → **read the full source document** at that path
- This is the **authoritative feature description** — it contains concrete details (data models, UI mockups, integration points, MVP scope) that the epic.md summary omits
- Use the source document as primary input; the epic.md description is a summary only
- If no `Source:` field → proceed with the description from epic.md / orchestrator prompt (this is normal for features without pre-existing docs)

3c. **Load intake.md** (FR-016 — inline baseline in spec.md):

- Check if `{FEATURE_DIR}/intake.md` exists (created by PHASE_INTAKE)
- If it exists → read the file and extract:
  1.  `## Existing Codebase` section — embed this verbatim into spec.md **after `## Overview`, before `## Requirements`** (or before `## User Scenarios` if no `## Requirements` heading). Truncate to ≤2000 chars if longer.
  2.  Answered Open Questions — use answered OQs as additional context for requirement generation (treat answered OQ values as clarified constraints)
  3.  Business Term Mapping — use as reference for consistent terminology in spec.md
- If `intake.md` does NOT exist → proceed normally (backward compat with `--no-intake` / `--lite` flows)

4. Follow this execution flow:
   1. Parse user description from Input
      If empty: ERROR "No feature description provided"
   2. Extract key concepts from description
      Identify: actors, actions, data, constraints
   3. For unclear aspects:
      - Make informed guesses based on context and industry standards
      - Only add to `## Open Questions` if:
        - The choice significantly impacts feature scope or user experience
        - Multiple reasonable interpretations exist with different implications
        - No reasonable default exists
      - **LIMIT: Maximum 3 open questions total**
      - Prioritize by impact: scope > security/privacy > user experience > technical details
   4. Fill User Scenarios & Testing section
      If no clear user flow: ERROR "Cannot determine user scenarios"
   5. Generate Functional Requirements
      Each requirement must be testable
      Use reasonable defaults for unspecified details (document assumptions in Assumptions section)
   6. Define Success Criteria
      Create measurable, technology-agnostic outcomes
      Include both quantitative metrics (time, performance, volume) and qualitative measures (user satisfaction, task completion)
      Each criterion must be verifiable without implementation details
   7. Identify Key Entities (if data involved)
   8. Return: SUCCESS (spec ready for planning)

5. Write the specification to SPEC_FILE using the template structure, replacing placeholders with concrete details derived from the feature description (arguments) while preserving section order and headings.

6. **Specification Quality Validation**: After writing the initial spec, validate it against quality criteria:

   a. **Create Spec Quality Checklist**: Generate a checklist file at `FEATURE_DIR/checklists/requirements.md` using the checklist template structure with these validation items:

   ```markdown
   # Specification Quality Checklist: [FEATURE NAME]

   **Purpose**: Validate specification completeness and quality before proceeding to planning
   **Created**: [DATE]
   **Feature**: [Link to spec.md]

   ## Content Quality

   - [ ] No implementation details (languages, frameworks, APIs)
   - [ ] Focused on user value and business needs
   - [ ] Written for non-technical stakeholders
   - [ ] All mandatory sections completed

   ## Requirement Completeness

   - [ ] No `[NEEDS CLARIFICATION]` markers in spec body (unresolved ambiguities go to `## Open Questions` section only)
   - [ ] Requirements are testable and unambiguous
   - [ ] Success criteria are measurable
   - [ ] Success criteria are technology-agnostic (no implementation details)
   - [ ] All acceptance scenarios are defined
   - [ ] Edge cases are identified
   - [ ] Scope is clearly bounded
   - [ ] Dependencies and assumptions identified

   ## Specification Precision (from clarify categories)

   - [ ] Scope boundaries clearly defined — what is IN and OUT of scope
   - [ ] Data model entities have defined attributes and types (no "entity X" without fields)
   - [ ] Non-functional requirements have measurable criteria (no "fast", "secure", "scalable" without numbers)
   - [ ] Integration touch-points with external systems specified (APIs, events, shared state)
   - [ ] No contradictory requirements (constraint conflicts)
   - [ ] Terminology consistent — same concept uses same name throughout spec

   ## Feature Readiness

   - [ ] All functional requirements have clear acceptance criteria
   - [ ] User scenarios cover primary flows
   - [ ] Feature meets measurable outcomes defined in Success Criteria
   - [ ] No implementation details leak into specification

   ## Notes

   - Items marked incomplete require spec updates before `/apeekkit.plan`
   ```

   b. **Run Validation Check**: Review the spec against each checklist item:
   - For each item, determine if it passes or fails
   - Document specific issues found (quote relevant spec sections)

   c. **Handle Validation Results**:
   - **If all items pass**: Mark checklist complete and proceed to step 7

   - **If items fail (excluding [NEEDS CLARIFICATION])**:
     1. List the failing items and specific issues
     2. Update the spec to address each issue
     3. Re-run validation until all items pass (max 3 iterations)
     4. If still failing after 3 iterations, document remaining issues in checklist notes and warn user

   - **If `## Open Questions` section has entries**:
     1. Ensure max 3 questions — drop least critical ones and make informed guesses
     2. Write each question to spec.md `## Open Questions` section in format:
        ```
        - [Q1: {topic}] {question text}
        ```
     3. Do NOT ask the user interactively — Plan Phase 0.7 handles resolution
     4. Re-run validation; the checklist item passes as long as questions are recorded in `## Open Questions` (not as `[NEEDS CLARIFICATION]` markers)

   d. **Update Checklist**: After each validation iteration, update the checklist file with current pass/fail status

7. Report completion with branch name, spec file path, checklist results, and readiness for the next phase (`/apeekkit.plan`).

**NOTE:** The script creates and checks out the new branch and initializes the spec file before writing.

## Bootstrap Rule (001-\* features)

When the feature branch has a `001-*` prefix, load and apply the Bootstrap Rule from the constitution ("Bootstrap Rule (001-\* features)" section). Activate automatically by branch/directory name without user prompt. Enrich the specification with requirements derived from the constitution's tech stack and principles as needed.

## General Guidelines

## Quick Guidelines

- Focus on **WHAT** users need and **WHY**.
- Avoid HOW to implement (no tech stack, APIs, code structure).
- Written for business stakeholders, not developers.
- DO NOT create any checklists that are embedded in the spec. That will be a separate command.

### Section Requirements

- **Mandatory sections**: Must be completed for every feature
- **Optional sections**: Include only when relevant to the feature
- When a section doesn't apply, remove it entirely (don't leave as "N/A")

### For AI Generation

When creating this spec from a user prompt:

1. **Make informed guesses**: Use context, industry standards, and common patterns to fill gaps
2. **Document assumptions**: Record reasonable defaults in the Assumptions section
3. **Limit open questions**: Maximum 3 entries in `## Open Questions` — use only for critical decisions that:
   - Significantly impact feature scope or user experience
   - Have multiple reasonable interpretations with different implications
   - Lack any reasonable default
4. **Prioritize open questions**: scope > security/privacy > user experience > technical details
5. **Think like a tester**: Every vague requirement should fail the "testable and unambiguous" checklist item
6. **Common areas needing clarification** (only if no reasonable default exists):
   - Feature scope and boundaries (include/exclude specific use cases)
   - User types and permissions (if multiple conflicting interpretations possible)
   - Security/compliance requirements (when legally/financially significant)

**Examples of reasonable defaults** (don't ask about these):

- Data retention: Industry-standard practices for the domain
- Performance targets: Standard web/mobile app expectations unless specified
- Error handling: User-friendly messages with appropriate fallbacks
- Authentication method: Standard session-based or OAuth2 for web apps
- Integration patterns: Use project-appropriate patterns (REST/GraphQL for web services, function calls for libraries, CLI args for tools, etc.)

### Success Criteria Guidelines

Success criteria must be:

1. **Measurable**: Include specific metrics (time, percentage, count, rate)
2. **Technology-agnostic**: No mention of frameworks, languages, databases, or tools
3. **User-focused**: Describe outcomes from user/business perspective, not system internals
4. **Verifiable**: Can be tested/validated without knowing implementation details

**Good examples**:

- "Users can complete checkout in under 3 minutes"
- "System supports 10,000 concurrent users"
- "95% of searches return results in under 1 second"
- "Task completion rate improves by 40%"

**Bad examples** (implementation-focused):

- "API response time is under 200ms" (too technical, use "Users see results instantly")
- "Database can handle 1000 TPS" (implementation detail, use user-facing metric)
- "React components render efficiently" (framework-specific)
- "Redis cache hit rate above 80%" (technology-specific)

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_SPECIFY.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_SPECIFY)

### Produces

- `{FEATURE_DIR}/spec.md` — required

### Post-conditions (validated by bash gate)

- **`SpecMdPresent`**: spec.md created and not empty (>200 bytes)
- **`ExistingCodeBaselinePresent`**: spec.md contains section '## Existing Codebase' (FR-016: baseline from intake.md embedded in spec.md)
- **`FigmaURLsPresent`**: LANDING requires at least one Figma URL with node-id in spec.md
- **`FigmaURLsFormatValid`**: URLs in format 'URL — SectionName' (with em-dash separator)

<!-- /GENERATED FROM CONTRACT -->
