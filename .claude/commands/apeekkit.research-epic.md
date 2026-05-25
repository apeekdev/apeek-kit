---
description: "@deprecated — use /apeekkit.intake --mode epic. Run pre-epic codebase research to create shared-research.md for all sub-specs."
handoffs: []
---

> **@deprecated**: This command is deprecated as of v0.1. Use `/apeekkit.intake --mode epic` instead.
> The epic runner now dispatches `apeekkit.intake --mode epic` automatically.
> This command will be removed in v0.2.

## User Input

```text
$ARGUMENTS
```

Expected format: `"Epic name — domain description" --epic-dir {absolutePath}`

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts MUST remain in English (commands, templates, memory).
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## Outline

You are running a **READ-ONLY** codebase research for an epic. Your output — `shared-research.md` — will be referenced by ALL sub-specs during their specify and plan phases. It captures the existing codebase baseline so each sub-spec doesn't re-research the same foundation independently.

**This file covers the EXISTING code only.** It does NOT describe what will be built.

### Step 1 — Parse arguments

Extract from `$ARGUMENTS`:

- Epic name and domain description (the text before `--epic-dir`)
- `EPIC_DIR` (from `--epic-dir` flag) — absolute path to the feature directory
- Read `{EPIC_DIR}/epic.md` → extract `epicType`, spec names, domain keywords

### Step 2 — Identify research domains

From the epic description and spec names, extract the domain keywords:

- Example: "UX Redesign — toolbar, inspector, journal, quick access" → domains: toolbar, inspector, journal, quick-access, canvas
- Map each domain to likely file locations in the project (src/components/, server/src/commands/, shared/types.ts, etc.)

### Step 3 — Research existing codebase

For each identified domain, perform targeted Grep/Read of **existing** files:

**3a. Existing types and interfaces**

- Primary: `shared/types.ts` (or project equivalent)
- Extract interfaces/types relevant to the domains
- Note key fields, discriminated unions, relationships
- Limit: extract type NAMES and key fields only — do NOT paste full type bodies

**3b. Existing commands/handlers** (server-side)

- `server/src/commands/registry.ts` or equivalent
- List commands in the domain with their `requiredRole` and handler file
- Document broadcast patterns (who receives what) for each command group

**3c. SessionState current shape** (if project has session state)

- Current version from `shared/types.ts` or `migrations.ts`
- Relevant fields for the epic domain
- Note the migration pattern to follow

**3c-bis. Database models and relations** (if project uses Prisma/ORM — FIX-013)

If `schema.prisma` (or equivalent ORM schema) exists:

1. Read the schema file
2. For EVERY model referenced in the epic spec.md, extract:
   - All scalar fields (name, type)
   - All relation fields with their target model and FK
3. Build a **Business Term → Prisma Path** mapping table:
   - Read spec.md for business terms (e.g., "manager", "mentor", "author", "employee")
   - For each term, find the actual Prisma relation path
   - If no direct field exists, trace through intermediate relations

Example:

```
## Business Term → Prisma Path

| Business Term | Prisma Path | Note |
|---------------|-------------|------|
| Employee | IprPlan.employee → Employee | FK: employeeId |
| Mentor | IprPlan.mentor → Employee | FK: mentorId |
| Manager | Employee.department → Department.head → Employee | No direct manager field on Employee! |
| Position | Employee.position → Position.name | Relation, not a string field |
```

**CRITICAL**: If spec.md uses a term (e.g., "manager") that does NOT correspond to a direct field on the model, document this explicitly: `⚠️ Employee has no manager field. Manager = department.head`. This prevents implement from generating `employee.manager` which crashes at runtime.

**3d. Behavioral invariants**
Scan the domain files and document rules that MUST be preserved:

- Auth checks before mutations (e.g., role guards)
- Broadcast targets (e.g., "all" vs "gm-only" vs "owner-only")
- State sync requirements (e.g., session:joined handler loads X)
- Validation contracts (e.g., which fields are validated server-side)

**3e. Existing patterns** (for consistency)

- How similar features are currently implemented (pick 1-2 representative examples)
- Component structure patterns (hooks, props, state)
- Command handler patterns (auth check → mutation → broadcast → save)

### Step 4 — Write shared-research.md

Write to `{EPIC_DIR}/shared-research.md`:

```markdown
# Shared Epic Research: {epicName}

**Created**: {ISO8601 timestamp}
**Epic Dir**: {epicDir}
**Domain**: {domain description from epic}
**Scope**: this file covers existing code before epic implementation begins.

## Existing Types

| Type       | Key fields       | Where used        |
| ---------- | ---------------- | ----------------- |
| {TypeName} | {field1, field2} | {file references} |

## Business Term → Prisma Path (FIX-013)

| Business Term (from spec.md) | Prisma Path                 | ⚠️                           |
| ---------------------------- | --------------------------- | ---------------------------- |
| {term from spec}             | {Model.field → Model.field} | {warning if no direct field} |

## Existing Commands

| Command      | Role              | File   | Broadcast |
| ------------ | ----------------- | ------ | --------- |
| {cmd:action} | {gm/player/owner} | {file} | {target}  |

## SessionState (current)

**Version**: v{N}
**Relevant fields**:

- `{field}`: {type} — {description}

## Behavioral Invariants

These rules MUST be observed in all sub-specs:

- [ ] BI-E001: {description} — Risk: {HIGH|MEDIUM} — `{file:line}`
- [ ] BI-E002: {description} — Risk: {HIGH|MEDIUM} — `{file:line}`

## Existing Patterns

### {Pattern Name}

{Description with 1-2 file:line references showing the pattern}
```

**Size constraint**: Keep `shared-research.md` ≤ 4000 chars total. Summarize — do NOT paste raw code blocks. Use table format where possible.

### Step 5 — Validate artifact

After writing:

1. Check file exists and is non-empty: `test -s "{EPIC_DIR}/shared-research.md"`
2. Check size: `wc -c < "{EPIC_DIR}/shared-research.md"` — warn if >4000 chars
3. Log: `"✅ shared-research.md written ({N} chars, {M} invariants)"`

## Return Format (MANDATORY)

Respond with ONLY this JSON block — no prose before or after:

```json
{
  "status": "success | failure",
  "artifact": "shared-research.md",
  "decisions": ["key finding 1, ≤120 chars"],
  "warnings": ["any issue, ≤120 chars"],
  "summary": "{N} types, {M} commands, {K} invariants researched for {epicName}",
  "context_export": {
    "constraints": "key behavioral invariants as bullet list, ≤500 chars",
    "interfaces": "key existing types/commands relevant cross-spec, ≤500 chars"
  }
}
```
