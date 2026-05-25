# Testing Standards

The project MUST maintain comprehensive test coverage following industry best practices:

| Metric                        | Target  | Enforcement        |
| ----------------------------- | ------- | ------------------ |
| **Overall line coverage**     | ≥ 80%   | CI gate (hard fail) |
| **Branch coverage**           | ≥ 75%   | CI gate (hard fail) |
| **Critical path coverage**    | 100%    | Code review         |
| **New code coverage**         | ≥ 90%   | CI gate (hard fail) |

Testing pyramid:
- **Unit tests (Vitest)** — every service, utility, and pure function. Mocked external dependencies. Target: fast execution (< 2 min total). Vitest — fast, ESM out of the box.
- **Integration tests (Vitest)** — API endpoints, database interactions, external service contracts. Run against real dependencies (Docker containers).
- **E2E tests (Playwright)** — critical user flows (auth, core business operations, payment if applicable). Playwright — cross-browser E2E. Run on CI with headless browser.
- **Component tests (Vitest)** (frontend) — render tests for UI components with key states and interactions.

Non-negotiable rules:
- Tests MUST be written alongside the code (not deferred). A task is not "done" until tests pass.
- Test names MUST clearly describe the expected behavior (`should return 404 when user not found`).
- Flaky tests MUST be fixed or quarantined within 48 hours of detection.
- TDD is RECOMMENDED for complex business logic and bug fixes (write failing test first).
- **Auth & RBAC coverage (MANDATORY, 100%):** All code related to authentication, authorization, and role-based access control (RBAC) MUST have 100% test coverage (line + branch). This includes: login/logout flows, token validation/refresh, permission checks, role guards/middleware, role escalation/downgrade logic. Tests MUST cover ALL user roles (regular user, admin, superadmin, and any project-specific roles). No exceptions — auth code with < 100% coverage MUST NOT be merged.
- **Auth double-verification (MANDATORY):** After implementing any auth/authorization/RBAC feature, verification MUST be performed TWICE independently: (1) first pass — verify all roles have correct access and restrictions, (2) second pass — re-verify with focus on edge cases: role boundaries, privilege escalation attempts, expired/invalid tokens, cross-role access. Both passes MUST be documented in verification report. A single pass is NOT sufficient — auth bugs are critical security vulnerabilities.