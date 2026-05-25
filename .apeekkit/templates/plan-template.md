# Implementation Plan: [FEATURE]

**Branch**: `[###-feature-name]` | **Date**: [DATE] | **Spec**: [link]
**Input**: Feature specification from `/specs/[###-feature-name]/spec.md`

**Note**: This template is filled in by the `/apeekkit.plan` command. See `.apeekkit/templates/plan-template.md` for the execution workflow.

## Summary

[Extract from feature spec: primary requirement + technical approach from research]

## Technical Context

<!--
  ACTION REQUIRED: Replace the content in this section with the technical details
  for the project. The structure here is presented in advisory capacity to guide
  the iteration process.
-->

**Language/Version**: [e.g., Python 3.11, Swift 5.9, Rust 1.75 or NEEDS CLARIFICATION]  
**Primary Dependencies**: [e.g., FastAPI, UIKit, LLVM or NEEDS CLARIFICATION]  
**Storage**: [if applicable, e.g., PostgreSQL, CoreData, files or N/A]  
**Testing**: [e.g., pytest, XCTest, cargo test or NEEDS CLARIFICATION]  
**Target Platform**: [e.g., Linux server, iOS 15+, WASM or NEEDS CLARIFICATION]
**Project Type**: [e.g., library/cli/web-service/mobile-app/compiler/desktop-app or NEEDS CLARIFICATION]  
**Performance Goals**: [domain-specific, e.g., 1000 req/s, 10k lines/sec, 60 fps or NEEDS CLARIFICATION]  
**Constraints**: [domain-specific, e.g., <200ms p95, <100MB memory, offline-capable or NEEDS CLARIFICATION]  
**Scale/Scope**: [domain-specific, e.g., 10k users, 1M LOC, 50 screens or NEEDS CLARIFICATION]

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

[Gates determined based on constitution file]

## Project Structure

### Documentation (this feature)

```text
specs/[###-feature]/
├── plan.md              # This file (/apeekkit.plan command output)
├── research.md          # Phase 0 output (/apeekkit.plan command)
├── data-model.md        # Phase 1 output (/apeekkit.plan command)
├── quickstart.md        # Phase 1 output (/apeekkit.plan command)
├── contracts/           # Phase 1 output (/apeekkit.plan command)
└── tasks.md             # Phase 2 output (/apeekkit.tasks command - NOT created by /apeekkit.plan)
```

### Source Code (repository root)
<!--
  ACTION REQUIRED: Replace the placeholder tree below with the concrete layout
  for this feature. Delete unused options and expand the chosen structure with
  real paths (e.g., apps/admin, packages/something). The delivered plan must
  not include Option labels.
-->

```text
# [REMOVE IF UNUSED] Option 1: Single project (DEFAULT)
src/
├── models/
├── services/
├── cli/
└── lib/

tests/
├── contract/
├── integration/
└── unit/

# [REMOVE IF UNUSED] Option 2: Web application (when "frontend" + "backend" detected)
backend/
├── src/
│   ├── models/
│   ├── services/
│   └── api/
└── tests/

frontend/
├── src/
│   ├── components/
│   ├── pages/
│   └── services/
└── tests/

# [REMOVE IF UNUSED] Option 3: Mobile + API (when "iOS/Android" detected)
api/
└── [same as backend above]

ios/ or android/
└── [platform-specific structure: feature modules, UI flows, platform tests]
```

**Structure Decision**: [Document the selected structure and reference the real
directories captured above]

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| [e.g., 4th project] | [current need] | [why 3 projects insufficient] |
| [e.g., Repository pattern] | [specific problem] | [why direct DB access insufficient] |

## Navigation Implications

For each navigable relationship in the data model, document the expected UI navigation path. This section is consumed by `verify-behavioral` Pass 6 (Flow Integration) to check that UI provides paths in both directions for annotated relationships.

**Mark each relationship as:**
- **navigable** — UI must provide a path (e.g., parent→child via sidebar expand, child→parent via breadcrumb)
- **reference-only** — no UI navigation needed (e.g., `createdBy` shown as text, not a link)

| Relationship | Direction | Navigable? | UI Path | Notes |
|-------------|-----------|------------|---------|-------|
| _Example: Page.parentId_ | _up (child→parent)_ | _navigable_ | _breadcrumb_ | _filtered by access_ |
| _Example: Page.parentId_ | _down (parent→children)_ | _navigable_ | _sidebar tree expand_ | — |
| _Example: PageAccess.grantedBy_ | _to user_ | _reference-only_ | — | _display name only_ |

## Test Strategy

*GATE: If project constitution defines testing standards → this section is MANDATORY. Skip only if no constitution or no testing section.*

*Filled from: constitution test requirements + file tree analysis + spec FR list. Consumed by: apeekkit.tasks (generates per-service test tasks), apeekkit.implement (test targets), apeekkit.verify-structural step 15d (enforcement).*

### Unit Tests (per service)

| Service File | Test Priority | FR Refs | Key Scenarios |
|-------------|---------------|---------|---------------|
| _[service-file.ts]_ | _CRITICAL / HIGH / MEDIUM_ | _FR-NNN, FR-MMM_ | _[2-3 key test scenarios from FR]_ |

*List ALL service files from the Source Code file tree above that contain business logic (not routers, not glue, not static schemas). Assign priority based on: CRITICAL = core business logic / data mutation, HIGH = important but not core, MEDIUM = utility / helper.*

### Integration Tests (cross-service journeys)

| Journey | Services Involved | Completes In Phase | FR Refs | What to Verify |
|---------|-------------------|--------------------|---------|----------------|
| _[journey name]_ | _[svc1 → svc2 → svc3]_ | _[phase where journey endpoint lives]_ | _FR-NNN_ | _[expected end-to-end outcome]_ |

*Integration test task goes into the story phase where the journey COMPLETES — that phase's implement has access to all prior phases' code. For cross-phase journeys: test task references contracts/api.md for endpoint shapes.*

### Safety Tests (if constitution requires)

| Requirement | Test Scenario | FR Refs |
|-------------|---------------|---------|
| _[constitutional requirement]_ | _[concrete test assertion]_ | _FR-NNN_ |

*Only if constitution has safety/compliance section. Each requirement becomes a separate test task.*

### Coverage Target

_[From constitution, e.g., "80% business logic coverage". If no constitution → "No formal target".]_

### Not Testing (with reason)

| File | Why |
|------|-----|
| _[router/glue file]_ | _Express wiring, no logic_ |
| _[static schema]_ | _Declarative Zod, no runtime behavior_ |
