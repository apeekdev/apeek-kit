# Code Quality

All code MUST adhere to the following quality standards:

- **Linting & Formatting (TypeScript):** Enforced via ESLint + Prettier. CI MUST fail on lint errors.
- **Linting & Formatting (Python):** When Python is used, enforce **Ruff** (linter + formatter) with strict config. Type checking via **mypy** (`strict` mode). CI MUST fail on lint/type errors.
- **Type Safety:** TypeScript strict mode (`strict: true`) MUST be enabled for all TypeScript code. No `any` type without explicit justification comment.
- **Code Review:** All changes MUST go through merge request review before merging to protected branches.
- **Static Analysis (optional):** SonarQube, CodeClimate, or equivalent MAY be integrated into CI pipeline when project complexity warrants it.
- **Naming Conventions:** Follow language-idiomatic conventions (camelCase for TypeScript variables/functions, PascalCase for components/classes, SCREAMING_SNAKE_CASE for constants).
- **Dead Code:** Unused imports, variables, and functions MUST be removed before merge. No commented-out code in production branches.
- **Dependency Hygiene:** Dependencies MUST be kept up-to-date. Security vulnerabilities (npm audit / equivalent) MUST be resolved within SLA: critical — 24h, high — 7 days, medium — 30 days.