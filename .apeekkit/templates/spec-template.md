# Feature Specification: [FEATURE NAME]

**Feature Branch**: `[###-feature-name]`  
**Created**: [DATE]  
**Status**: Draft  
**Input**: User description: "$ARGUMENTS"

## User Scenarios & Testing _(mandatory)_

<!--
  IMPORTANT: User stories should be PRIORITIZED as user journeys ordered by importance.
  Each user story/journey must be INDEPENDENTLY TESTABLE - meaning if you implement just ONE of them,
  you should still have a viable MVP (Minimum Viable Product) that delivers value.

  Assign priorities (P1, P2, P3, etc.) to each story, where P1 is the most critical.
  Think of each story as a standalone slice of functionality that can be:
  - Developed independently
  - Tested independently
  - Deployed independently
  - Demonstrated to users independently
-->

### User Story 1 - [Brief Title] (Priority: P1)

[Describe this user journey in plain language]

**Why this priority**: [Explain the value and why it has this priority level]

**Independent Test**: [Describe how this can be tested independently - e.g., "Can be fully tested by [specific action] and delivers [specific value]"]

**Acceptance Scenarios**:

1. **Given** [initial state], **When** [action], **Then** [expected outcome]
2. **Given** [initial state], **When** [action], **Then** [expected outcome]

---

### User Story 2 - [Brief Title] (Priority: P2)

[Describe this user journey in plain language]

**Why this priority**: [Explain the value and why it has this priority level]

**Independent Test**: [Describe how this can be tested independently]

**Acceptance Scenarios**:

1. **Given** [initial state], **When** [action], **Then** [expected outcome]

---

### User Story 3 - [Brief Title] (Priority: P3)

[Describe this user journey in plain language]

**Why this priority**: [Explain the value and why it has this priority level]

**Independent Test**: [Describe how this can be tested independently]

**Acceptance Scenarios**:

1. **Given** [initial state], **When** [action], **Then** [expected outcome]

---

[Add more user stories as needed, each with an assigned priority]

### Edge Cases

<!--
  ACTION REQUIRED: The content in this section represents placeholders.
  Fill them out with the right edge cases.
-->

- What happens when [boundary condition]?
- How does system handle [error scenario]?

## Requirements _(mandatory)_

<!--
  ACTION REQUIRED: The content in this section represents placeholders.
  Fill them out with the right functional requirements.
-->

### Functional Requirements

- **FR-001**: System MUST [specific capability, e.g., "allow users to create accounts"]
- **FR-002**: System MUST [specific capability, e.g., "validate email addresses"]
- **FR-003**: Users MUST be able to [key interaction, e.g., "reset their password"]
- **FR-004**: System MUST [data requirement, e.g., "persist user preferences"]
- **FR-005**: System MUST [behavior, e.g., "log all security events"]

_Example of marking unclear requirements:_

- **FR-006**: System MUST authenticate users via [NEEDS CLARIFICATION: auth method not specified - email/password, SSO, OAuth?]
- **FR-007**: System MUST retain user data for [NEEDS CLARIFICATION: retention period not specified]

### Key Entities _(include if feature involves data)_

- **[Entity 1]**: [What it represents, key attributes without implementation]
- **[Entity 2]**: [What it represents, relationships to other entities]

## Success Criteria _(mandatory)_

<!--
  ACTION REQUIRED: Define measurable success criteria.
  These must be technology-agnostic and measurable.
-->

### Measurable Outcomes

- **SC-001**: [Measurable metric, e.g., "Users can complete account creation in under 2 minutes"]
- **SC-002**: [Measurable metric, e.g., "System handles 1000 concurrent users without degradation"]
- **SC-003**: [User satisfaction metric, e.g., "90% of users successfully complete primary task on first attempt"]
- **SC-004**: [Business metric, e.g., "Reduce support tickets related to [X] by 50%"]

## Open Questions _(optional — remove if none)_

<!--
  Questions that could not be resolved during the specification phase.
  Plan Phase 0.7 uses them as input for code-research-based questions.
  - resolution: auto  → plan will find the answer in the codebase
  - resolution: user  → requires user decision (only with --interactive)
  Remove this section entirely if there are no questions.
-->

- [Question 1: brief description of the ambiguity]

## Contract Enforcement Rules _(optional — remove if none)_

<!--
  Machine-checkable rules for verify Step 15e (Contract Enforcement Check).
  Each rule defines a required code pattern that MUST be present in implementation.
  Format: RULE_TYPE: required_pattern | scope: glob_pattern | pattern: grep_pattern

  Rule types:
  - QUERY_FILTER: required field in Prisma/DB WHERE clause
  - HANDLER_GUARD: required check in handler/executor function
  - IMPORT_PATTERN: required import or dependency

  Verify will grep the scope for the pattern and flag matches missing the required_pattern.
  Remove this section if the feature has no explicit enforcement requirements.
-->

<!-- Example rules (replace with feature-specific rules):
- QUERY_FILTER: tenantId: ctx.tenantId | scope: tools/**/*.ts | pattern: prisma\.(findMany|findFirst|findUnique)
- QUERY_FILTER: employeeId: ctx.employeeId | scope: tools/get-my-*.ts | pattern: prisma\.findMany
- HANDLER_GUARD: ROLE_HIERARCHY | scope: tools/registry.ts | pattern: executeToolCall
-->

## Handler Safety Contract _(optional — for features with L1/write tools)_

<!--
  Architectural guideline for features with validate/handler split (e.g., L1 confirmation tools).
  Remove this section if the feature has no L1 tools or two-phase execution patterns.

  Key principle: handler MUST be self-validating.
  - validate() is an advisory pre-check (fast feedback before user confirmation)
  - handler() is the authoritative execution point — it MUST NOT assume validate() ran
  - Between validate() and handler(), there is a time gap (user confirmation, network delay)
  - Data can change during this gap (TOCTOU: Time-of-Check-to-Time-of-Use)

  Handler MUST independently verify:
  1. Permission/authorization (user can perform this action)
  2. Data scope (tenant isolation, employee ownership)
  3. Data existence and state (entity still exists, not soft-deleted, correct status)
  4. Business invariants (balance sufficient, no duplicate, within limits)
-->
