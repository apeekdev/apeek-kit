# [PROJECT_NAME] Constitution

> **Version**: [CONSTITUTION_VERSION]
> **Ratified**: [RATIFICATION_DATE]
> **Status**: Active
> **Last Amended**: [LAST_AMENDED_DATE]

---

## Scope

[PROJECT_SCOPE_DESCRIPTION]

**Related documents**:
- [RELATED_DOC_LINKS]

---

## I. Code Quality

**MUST**: All code written in [PRIMARY_LANGUAGE] with strict typing enabled.

[CODE_QUALITY_RULES]

**Rationale**: [CODE_QUALITY_RATIONALE]

---

## II. Testing Standards

**MUST**: Automated testing at all levels.

| Level | Scope | Coverage Target |
|-------|-------|-----------------|
| **Unit** | Services, utils, business logic | [UNIT_COVERAGE_TARGET] |
| **Integration** | API endpoints, DB queries | [INTEGRATION_COVERAGE_TARGET] |
| **E2E** | Critical user flows | [E2E_COVERAGE_TARGET] |

**CI gates**:
- Tests MUST block merge to main
- Tests MUST block deploy to production
- Coverage reports in PR

[ADDITIONAL_TESTING_RULES]

**Rationale**: [TESTING_RATIONALE]

---

## III. Design System Policy

**MUST**: Use a unified design system across the project.

- DS library: [DS_LIBRARY_NAME]
- Token usage: MUST use token classes, NEVER hardcoded hex values
- Component imports: MUST import from DS library for standard elements
- Overrides: via `className` only (no forked copies)

> **Token mappings, component lists, and Figma references belong in `design-system.json`, NOT here.**

**Accessibility**: MUST meet [WCAG_LEVEL] compliance.

[ADDITIONAL_DS_RULES]

**Rationale**: [DS_RATIONALE]

---

## IV. API Standards

**MUST**: Consistent API design across all endpoints.

- Validation: [VALIDATION_LIBRARY] on all inputs
- Error format: [ERROR_FORMAT]
- Versioning: [API_VERSIONING_STRATEGY]

[ADDITIONAL_API_RULES]

**Rationale**: [API_RATIONALE]

---

## V. Security

**MUST**: Security-first approach.

- Authentication: [AUTH_STRATEGY]
- Authorization: [AUTHZ_STRATEGY]
- Secrets: MUST NOT be committed. Use `.env` files (gitignored) or vault
- Dependencies: MUST audit regularly (`npm audit` / `pnpm audit`)

[ADDITIONAL_SECURITY_RULES]

**Rationale**: [SECURITY_RATIONALE]

---

## VI. Performance Budgets

**SHOULD**: Meet performance targets.

| Metric | Target |
|--------|--------|
| [PERF_METRIC_1] | [PERF_TARGET_1] |
| [PERF_METRIC_2] | [PERF_TARGET_2] |

[ADDITIONAL_PERF_RULES]

**Rationale**: [PERF_RATIONALE]

---

## VII. Documentation Language

**MUST**: All markdown documentation written in a single, consistent project language (declared by the team — typically English).

- Product/framework names remain in English (React, PostgreSQL, Docker)
- Code, commands, variable names remain in English
- Code comments: follow the same project language

**Rationale**: Consistent language reduces cognitive load and simplifies onboarding.

---

## VIII. Git Workflow

- Branching: [BRANCHING_STRATEGY]
- Commits: [COMMIT_CONVENTION]
- PR requirements: [PR_REQUIREMENTS]

[ADDITIONAL_GIT_RULES]

---

## IX. Architecture Decisions

> Architectural details, module interfaces, evolution triggers, and tech stack versions
> belong in ADRs and `CLAUDE.md` (auto-generated), NOT in this constitution.

- [ADR_LINKS]

---

## X. Governance

### Change Process

1. Propose change with rationale (Issue/PR)
2. Review by tech lead
3. Team discussion (if MAJOR/MINOR)
4. Update version
5. Migration plan for existing code

### Versioning

- **MAJOR**: Removal of principles, breaking changes in standards
- **MINOR**: New principles, expanded guidance
- **PATCH**: Clarifications, typo fixes

### Compliance

- PR review includes constitution compliance check
- Automated checks in CI where possible
- Deviations MUST be documented:

```markdown
<!-- CONSTITUTION DEVIATION -->
**Principle**: [PRINCIPLE_NUMBER_AND_NAME]
**Deviation**: [WHAT_IS_DIFFERENT]
**Reason**: [WHY_NEEDED]
**Ticket**: [TICKET_REFERENCE]
```

---

**Version**: [CONSTITUTION_VERSION] | **Ratified**: [RATIFICATION_DATE] | **Last Amended**: [LAST_AMENDED_DATE]
