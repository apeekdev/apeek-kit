# Constitution Template: Web Services

Default constitution template for web service projects. Used by `/apeekkit.constitution` as the base configuration when creating a constitution for projects built on web technologies (frontend + backend + infrastructure). Contains the default tech stack, development principles, and bootstrap rules for initial project setup (001-*).

## Default Tech Stack

**IMPORTANT:** When creating or updating a constitution, a Tech Stack section MUST be present. ALL requirements from this section MUST be transferred in full — wording and style may be adapted, but no requirement may be dropped or weakened. The user may confirm, partially override, or fully replace individual items.

### Target Load

- **1000 concurrent users** — baseline for architecture, infrastructure sizing, and load testing targets.

### Target Versions (MANDATORY)

Target major versions for all stack components. All components MUST use stable LTS versions where available; when LTS is not applicable — latest stable release within the specified major. When creating or updating a constitution, both tables MUST be transferred in full. The user may override individual versions.

**Core (languages, runtimes, infrastructure images):**

| Category | Technology | Target Version | Notes |
| --- | --- | --- | --- |
| **Runtime** | Node.js | 24.x LTS | Active LTS "Krypton" |
| **Runtime** | pnpm | 10.x | |
| **Runtime** | TypeScript | 5.x | `strict: true`, latest 5.9.x |
| **Runtime** | Python | 3.13.x | When ML services needed |
| **Database** | PostgreSQL | 16.x | Alpine image |
| **Database** | pgvector | pg16 | When embeddings needed |
| **Database** | PgBouncer | 1.25.x | edoburu/pgbouncer, Alpine image |
| **Cache** | Redis | 8.x | RSALv2/SSPLv1/AGPLv3 license |
| **Infra** | nginx | 1.x | Alpine image, frontend |
| **Infra** | Docker Compose | 2.x | `docker compose` (v2) |


### Runtime & Backend

- **Backend framework:** Express.js + `node:cluster` (all CPU cores, session/rate limiter state shared via Redis)
- **ORM:** Drizzle ORM (types inferred from TS schema, no code generation)

### DB Migrations

Managed via `drizzle-kit`:

- **Workflow:** schema change → `drizzle-kit generate` → commit migration SQL alongside schema
- **Direct push:** PROHIBITED in dev/stage/prod (allowed only for local prototyping)
- **Cluster safety:** migrations run in master process only — workers wait until complete
- **Connection:** direct PostgreSQL (`DATABASE_MIGRATION_URL`), bypassing PgBouncer — DDL incompatible with transaction pooling
- **`DB_AUTO_MIGRATE`** (default: `true`) — auto-apply pending migrations on startup
- **`DB_MIGRATE_TARGET`** (optional) — migrate to specific version (up or down)

### DB Seed & Startup

- **Seed:** runs in master process only, MUST be idempotent
- **Connection:** via PgBouncer (`DATABASE_URL`) — standard DML, compatible with transaction pooling
- **Startup order:** migrations (direct PG) → seed (PgBouncer) → fork workers
- **Superadmin init:** idempotent create/update via seed, credentials from env variables

### Sessions

`express-session` + `connect-redis`:

- **Store:** Redis (native TTL)
- **TTL:** 30 days (`maxAge: 30 * 24 * 60 * 60 * 1000`)
- **Revocation:** administrator MUST be able to revoke any session before TTL expiry
- **User block/delete:** ALL active sessions MUST be invalidated immediately

### Password Policy

- **Hashing:** `bcrypt` + `worker_threads` (non-blocking)
- **Default requirements:** min 8 chars, at least one digit, at least one special character

### Reverse Proxy (nginx)

- **`location /api/`** — proxy to backend service (`proxy_pass http://<container_name>:PORT/`), where `<container_name>` is the Docker Compose service name of the backend container
- **Headers:** `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto` MUST be forwarded to backend
- **Express `trust proxy`:** MUST be enabled (`app.set('trust proxy', 1)`) — required for correct client IP detection by rate limiter and session behind nginx

### Rate Limiting

`express-rate-limit` + Redis store. Each limit — separate middleware instance:

| Endpoint | Limit | Window |
| --- | --- | --- |
| Auth (login, register) | 5 attempts | 15 min |
| Password reset | 3 requests | 60 min |

- **Scope:** per-IP only (protects against credential stuffing from single source)
- **Error response:** generic "Invalid credentials" — MUST NOT distinguish "user not found" from "wrong password"
- **429 response:** MUST include `Retry-After` header
- **Configuration:** all rate limit values (limits and windows) MUST be configurable via environment variables, read once at container startup. Defaults from the table above apply when variables are not set
- **Logging:** all rate limit events MUST be logged for security monitoring

### CORS

`cors` middleware on Express.js:

- **Allowed origins:** via env variable (`CORS_ALLOWED_ORIGINS`), never hardcoded
- **Credentials:** `credentials: true` (session cookie transmission)
- **Production:** only required HTTP methods and headers — no wildcard `*`

### HTTPS/TLS

- **Termination:** externally via centralized Traefik reverse proxy (outside project scope)
- **Application services:** listen on HTTP only
- **Secure cookies:** `secure: true` in non-local environments where Traefik provides TLS

### Frontend

- **Bundler:** Vite
- **Framework:** React.js
- **Rendering mode:** CSR ONLY — pure SPA, static files via nginx. SSR/SSG — PROHIBITED
- **Routing:** React Router v7 (framework mode), `ssr: false` in `react-router.config.ts` for SPA mode. SSR adapters (`@react-router/express`, `@react-router/node`) — PROHIBITED
- **Server state:** TanStack Query
- **Client state:** Zustand
- **Forms:** React Hook Form + Zod (schema validation)
- **Auth context:** React Context + TanStack Query (`useAuth` hook)

### Styling & UI Kit

- **Styling:** Tailwind CSS utility classes only. Custom CSS/CSS modules/styled-components — PROHIBITED (unless justified)
- **UI Kit:** shadcn/ui + Radix UI

- **shadcn/ui initialization** (MANDATORY for 001-* features):
  - MUST run AFTER frontend is fully scaffolded (Vite + React + Tailwind configured)
  - **Prerequisites:** path aliases — `"paths": { "@/*": ["./src/*"] }` in `tsconfig.json`/`tsconfig.app.json` and `resolve.alias` in `vite.config.ts`
  - **Command** (from `apps/frontend/`): `pnpm dlx shadcn@latest init -d -t vite --monorepo --preset abWkVN2`
  - **Flags:** `-d` (defaults, no prompts), `-t vite` (Vite template), `--monorepo` (monorepo support), `--preset` (theme preset)

### MCP Servers (always use during development)

- **Figma MCP** — when design assets are available; enables pixel-perfect UI implementation by extracting exact styles, spacing, and tokens from Figma designs
- **shadcn MCP** — access to shadcn/ui component registry: browse, search, and get installation commands for components
- **Prisma MCP** — database schema exploration, Prisma Studio, and migration management
- **Playwright MCP** — browser automation for E2E testing, runtime smoke tests, and UI verification
- **Vitest MCP** — run and analyze unit/integration/component tests, view coverage reports
- **Context7 MCP** — up-to-date documentation for Node.js, React.js, and other libraries

### Data Storage

- **PostgreSQL (Alpine, MANDATORY)** — primary data store. Docker image: `postgres:<version>-alpine`
  - Locally: Docker container in docker-compose
  - Dev/stage/prod: managed cloud service (do NOT include in GitLab CI)
  - **pgvector variant:** if embeddings needed, replace with `pgvector/pgvector:pg<version>` (non-Alpine — no official Alpine image, explicit exception)

- **S3-compatible storage** — file/blob storage
  - Locally: MinIO as Docker container in docker-compose
  - Dev/stage/prod: cloud S3 service (do NOT include in GitLab CI)

- **Redis (LTS/stable, MANDATORY)** — session store, rate limiter store, cache
  - Locally: Docker container in docker-compose
  - Dev/stage/prod: managed cloud service

- **PgBouncer (MANDATORY)** — connection pooling proxy, ALL environments
  - Application MUST connect to PgBouncer (`transaction` mode), never directly to PostgreSQL (except migrations — see DB Migrations)
  - `AUTH_TYPE=scram-sha-256` (MANDATORY). MD5/plain-text — PROHIBITED
  - Ports: `6432` — PgBouncer (`DATABASE_URL`), `5432` — direct PostgreSQL (`DATABASE_MIGRATION_URL`, migrations only)

### LLM & ML Integration

- **Native SDKs** (OpenAI, Anthropic, etc.) — for simple LLM calls
- **LangGraph, LangChain** — for complex AI workflows (TypeScript versions for Node.js)
- **Python** MAY be used for mature ML ecosystem needs. Python services go in `services/` with own `pyproject.toml` and Dockerfile

### Directory Structure (MANDATORY)

pnpm monorepo with strict directory conventions. Three top-level directories separate **TypeScript applications** (`apps/`), **shared library packages** (`packages/`), and **non-JS services** (`services/`):

```
project/
├── pnpm-workspace.yaml       # packages: ['apps/*', 'packages/*']
├── package.json               # workspace scripts: dev, build, lint, test
├── .npmrc                     # pnpm settings (e.g., shamefully-hoist=false)
├── .env.local                 # root env vars for local docker-compose
├── docker-compose.yml         # local development: all services + infra
├── .gitlab-ci.yml             # CI/CD pipeline
│
├── apps/                      # TypeScript applications (pnpm workspace)
│   ├── frontend/              # React Router + shadcn/ui + Vite
│   │   ├── src/
│   │   ├── package.json
│   │   ├── vite.config.ts
│   │   └── Dockerfile
│   └── backend/               # Express.js + node:cluster
│       ├── src/
│       ├── api/               # OpenAPI spec owned by this service
│       │   └── openapi.yaml
│       ├── package.json
│       └── Dockerfile
│
├── packages/                  # shared library packages (NO Dockerfiles)
│   ├── shared-types/          # shared TypeScript types and contracts
│   │   └── package.json
│   ├── ui-kit/                # shared UI components (optional)
│   │   └── package.json
│   └── utils/                 # shared utilities (optional)
│       └── package.json
│
├── services/                  # non-JS services (NOT in pnpm-workspace.yaml)
│   └── ml-worker/             # Python — own dependency management
│       ├── src/
│       ├── api/               # OpenAPI spec owned by this service
│       │   └── openapi.yaml
│       ├── pyproject.toml
│       └── Dockerfile
│
├── specs/                     # feature specifications
└── .gitignore
```

**Directory rules:**

- `apps/*` — TypeScript applications, managed by pnpm workspace. Each has its own Dockerfile
- `packages/*` — shared TypeScript library packages, managed by pnpm workspace. NO Dockerfiles — consumed by `apps/*` as workspace dependencies
- `services/*` — non-JS services (Python, Go, etc.), NOT in `pnpm-workspace.yaml`. Own dependency management (`pyproject.toml`, `go.mod`) and Dockerfile

**API contracts:**

- Each service MUST keep its OpenAPI spec in its own `api/` directory (e.g., `apps/backend/api/openapi.yaml`)
- The service that implements the API owns its contract. Consumers generate typed clients from the producer's spec
- Shared TypeScript types (DTOs, enums) go into `packages/shared-types/`

**Commit rules:**

- Adding a new TypeScript app/package MUST update `pnpm-workspace.yaml` in the same commit
- Adding a new app or service MUST update root `docker-compose.yml` in the same commit
- `pnpm-workspace.yaml` MUST list: `['apps/*', 'packages/*']`

## Project Environment

### Environments

| Environment | Purpose | Deploy |
| --- | --- | --- |
| `local` | Local development | docker-compose |
| `dev` | Development | GitLab CI/CD |
| `stage` | Staging (production data copy) | GitLab CI/CD |
| `prod` | Production | GitLab CI/CD |

### Docker Images & Base Requirements

**Alpine base images (MANDATORY):**

- ALL Docker images MUST use Alpine-based stable versions
  - Application: `node:lts-alpine`, `python:X.Y-alpine`
  - Infrastructure: `postgres:X-alpine`, `redis:X-alpine`, `minio/minio` (Alpine by default)
- Non-Alpine variants (`-slim`, `-bookworm`, `-bullseye`) — PROHIBITED unless Alpine is unavailable
- **Known exception:** `pgvector/pgvector:pg<version>` — no Alpine variant. Document reason in Dockerfile

**Containers:**

- Each service in `apps/` and `services/` MUST have its own Dockerfile
- Infrastructure services run as pre-built Alpine-based Docker containers
- Local dev: `docker compose up` or `pnpm dev` (app services) + Docker (infra)
- Application containers MUST be stateless — all persistent data in external services (PostgreSQL, Redis, S3)

**No source code in images (MANDATORY):**

- Final images: only compiled JS (`dist/`), production `node_modules`, static assets
- MUST NOT contain: source files (`.ts`, `.tsx`), `devDependencies`, tests, docs, build tooling
- `.dockerignore` MUST exclude source, dev artifacts, and secrets

### Multi-Stage Builds

All application Dockerfiles MUST use multi-stage builds. Default target stage: `production`.

**TypeScript apps (`apps/*`)** — MUST use `pnpm deploy` for isolated bundles:

- Stage 1 `deps` — copy `pnpm-workspace.yaml`, `pnpm-lock.yaml`, `package.json`, `.npmrc` + all relevant `package.json` files → `pnpm install --frozen-lockfile`
- Stage 2 `builder` — copy source, compile TypeScript → `pnpm --filter <app> deploy /app/deploy-output --prod`
- Stage 3 `production` — `node:lts-alpine`, copy only `/app/deploy-output`
- No manual Dockerfile updates when adding `packages/*` — `pnpm deploy` resolves workspace deps automatically

**Frontend Docker image (nginx, MANDATORY):**

- Stages: (1) `deps` + `builder` → `vite build`, (2) `production` → `nginx:alpine` + `dist/` + `nginx.conf`
- Nginx: cache headers + `try_files $uri $uri/ /index.html` for SPA routing

**Production build optimization:**

- Only production dependencies in final image (`pnpm deploy --prod`)
- Backend: `tsc` or `esbuild`

**Python services:**

- Stage 1 `builder` — build deps and wheels
- Stage 2 `production` — `python:X.Y-alpine`, install only pre-built wheels. No build tools, tests, docs

### Environment Variables

**Per-service `.env.local`:**

- Each service MUST have `.env.local` with descriptions of ALL its env variables
- Format: `VAR_NAME=default_or_empty # Description of the variable`
- MUST be kept in sync — add/remove/rename variable → update `.env.local` in the same commit
- MUST be committed to git. Actual `.env` files (without `.local`) MUST NOT be committed
- `NODE_ENV`: `development` for local, `production` for dev/stage/prod

**Root `.env.local`:**

- Project root MUST contain `.env.local` with all variables for local docker-compose
- `docker-compose.yml` MUST use `env_file: .env.local`
- MUST be committed — contains only local defaults, no secrets
- Goal: `git clone` + `docker compose up` works immediately

### Local Development (docker-compose)

Root `docker-compose.yml` MUST always be kept up-to-date:

- `env_file: .env.local` for all services
- MUST include all infrastructure (PostgreSQL, PgBouncer, Redis, MinIO, etc.) and all application services (backend, frontend, etc.)
- New service or dependency → update `docker-compose.yml` in the same commit
- Each stateful service MUST have a dedicated named volume (`postgres_data`, `redis_data`, `minio_data`). Shared volumes — PROHIBITED

### CI/CD & Production Builds

**GitLab CI:**

- Single root `.gitlab-ci.yml` for all pipeline stages and jobs
- Deployment pipelines MUST NOT include infrastructure (PostgreSQL, S3/MinIO, Redis) — managed services in dev/stage/prod
- Connection parameters MUST be passed via CI/CD variables, never hardcoded

**Production image builds (Kaniko):**

- All images built via **Kaniko** (`gcr.io/kaniko-project/executor`) inside GitLab CI
- Each service has its own CI job. Build context: repository root (allows `COPY` from `packages/`)
- Layer caching: `--cache=true --cache-repo=<registry>/<project>/cache`

## Default Principles

**IMPORTANT:** When creating or updating a constitution, a Principles section MUST be present. ALL requirements from each principle MUST be transferred in full — wording and style may be adapted, but no requirement may be dropped or weakened. The user may confirm, partially override, or fully replace individual principles.

When creating a new constitution (no existing `.apeekkit/memory/constitution.md`), you MUST propose the default principles below to the user alongside the tech stack and **explicitly ask for confirmation** before applying them. The user may:
- **Confirm** all principles as-is.
- **Partially override** — modify, remove, or add individual principles.
- **Fully override** — provide a completely custom set of principles.

If updating an existing constitution, respect the principles already defined there unless the user explicitly requests changes.

### Principle 1: Adaptive & Responsive Design

The application MUST be fully adaptive and responsive across three device categories:

| Device   | Viewport         | Navigation               |
| -------- | ---------------- | ------------------------ |
| Desktop  | ≥ 1024px         | Sidebar menu (left side), fully expanded |
| Tablet   | 768px – 1023px   | Sidebar collapsed to icons only (icon-only mode) with ability to expand on user action (toggle button or swipe). When expanded, sidebar overlays content (does not push layout) |
| Mobile   | < 768px          | Bottom navigation bar    |

Non-negotiable rules:
- Every page and component MUST render correctly on all three breakpoints without horizontal scroll.
- Navigation pattern MUST follow the device-specific layout: **desktop = full sidebar**, **tablet = icon-only collapsible sidebar**, **mobile = bottom bar**.
- Touch targets on mobile and tablet MUST be at least 44×44 px (WCAG 2.1 / Apple HIG).
- Layout MUST use a mobile-first CSS approach with progressive enhancement for larger viewports.
- Critical user flows MUST be tested on all three breakpoints (automated viewport tests or manual QA checklist).

### Principle 2: Code Quality

All code MUST adhere to the following quality standards:

- **Linting & Formatting (TypeScript):** Enforced via ESLint + Prettier. CI MUST fail on lint errors.
- **Linting & Formatting (Python):** When Python is used, enforce **Ruff** (linter + formatter) with strict config. Type checking via **mypy** (`strict` mode). CI MUST fail on lint/type errors.
- **Type Safety:** TypeScript strict mode (`strict: true`) MUST be enabled for all TypeScript code. No `any` type without explicit justification comment.
- **Code Review:** All changes MUST go through merge request review before merging to protected branches.
- **Static Analysis (optional):** SonarQube, CodeClimate, or equivalent MAY be integrated into CI pipeline when project complexity warrants it.
- **Naming Conventions:** Follow language-idiomatic conventions (camelCase for TypeScript variables/functions, PascalCase for components/classes, SCREAMING_SNAKE_CASE for constants).
- **Dead Code:** Unused imports, variables, and functions MUST be removed before merge. No commented-out code in production branches.
- **Dependency Hygiene:** Dependencies MUST be kept up-to-date. Security vulnerabilities (npm audit / equivalent) MUST be resolved within SLA: critical — 24h, high — 7 days, medium — 30 days.

### Principle 3: Testing Standards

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

### Principle 4: User Experience Consistency

All user-facing interfaces MUST maintain visual and behavioral consistency:

- **Design System:** All UI components MUST use the project's design system (see Tech Stack). Custom components only when design system doesn't cover the use case — with justification.
- **Loading States:** Every async operation MUST show a loading indicator. No blank screens during data fetching.
- **Error Handling:** User-facing errors MUST be human-readable and actionable. No raw error codes, stack traces, or technical jargon shown to end users.
- **Empty States:** Every list/table/collection view MUST handle the empty state with appropriate messaging and call-to-action.
- **Accessibility:** WCAG 2.1 Level AA compliance MUST be maintained. Semantic HTML, ARIA labels, keyboard navigation, and sufficient color contrast are mandatory.
- **Animations & Transitions:** MUST be subtle, purposeful (< 300ms for micro-interactions), and respect `prefers-reduced-motion` user preference.
- **Internationalization:** If i18n is required, all user-facing strings MUST go through the i18n system from day one. No hardcoded strings in components.

### Principle 5: Performance Requirements

The application MUST meet the following performance targets:

| Metric                          | Target          | Measurement Tool      |
| ------------------------------- | --------------- | --------------------- |
| **Largest Contentful Paint**    | ≤ 2.5s          | Lighthouse / Web Vitals |
| **First Input Delay**           | ≤ 100ms         | Lighthouse / Web Vitals |
| **Cumulative Layout Shift**     | ≤ 0.1           | Lighthouse / Web Vitals |
| **Time to Interactive**         | ≤ 3.5s          | Lighthouse             |
| **API response (p95)**          | ≤ 500ms         | APM / monitoring       |
| **API response (p99)**          | ≤ 1000ms        | APM / monitoring       |
| **Concurrent users**            | ≥ 1000          | Load testing (k6/Artillery) |
| **JS bundle size (initial)**    | ≤ 200KB gzipped | Build analysis         |

Non-negotiable rules:
- **Clustering & connection pooling:** per Tech Stack (Runtime & Backend, PgBouncer sections)
- **Lazy loading:** Routes and heavy components MUST be code-split and lazily loaded.
- **Image optimization:** All images MUST use modern formats (WebP/AVIF) with responsive `srcset`. No unoptimized images > 200KB.
- **Database queries:** N+1 queries are prohibited. All list endpoints MUST use pagination.
- **Caching strategy:** Define and document caching layers (browser cache, CDN, Redis, application-level) for each major data flow. TanStack Query MUST be used for API response caching on the frontend.
- **Performance budgets:** CI MUST include bundle size checks. Regressions exceeding 10% MUST fail the build.
- **Load testing:** Application MUST pass load tests with 1000 concurrent users before production release (k6 or Artillery).
- **Monitoring:** Production MUST have Real User Monitoring (RUM) for Core Web Vitals tracking.

### Principle 6: Governance & Technical Decision-Making

These principles guide all technical decisions and implementation choices:

- **Principle Priority:** When principles conflict, priority order is: Security > Data Integrity > Performance > UX Consistency > Code Quality > Convenience.
- **ADR (Architecture Decision Records):** All significant technical decisions (new dependency, architecture change, pattern deviation) MUST be documented as ADR in `specs/` or `docs/adr/`.
- **Deviation Process:** Any deviation from constitution principles MUST be:
  1. Documented with rationale.
  2. Approved by tech lead or through team review.
  3. Time-boxed with a remediation plan (technical debt ticket created).
- **Compliance Verification:** `/apeekkit.verify` MUST check adherence to constitution principles for critical and high-risk tasks.

## Bootstrap Rule (001-* features)

**IMPORTANT:** When creating or updating a constitution, a Bootstrap Rule section MUST be present. ALL requirements from this section MUST be transferred in full — wording and style may be adapted, but no requirement may be dropped or weakened.

When the feature being created has a `001-*` prefix (the very first feature in the project), the following rules MUST be enforced automatically — even if the user did not explicitly mention them in their request:

### Mandatory Requirements for 001-*

0. **Reserved name `001-app-init`**: The first spec in any project MUST always be named `001-app-init`. This name is assigned automatically by `/apeekkit.specify` when the feature number is 1, regardless of the user's description. The `001-app-init` spec covers complete application initialization and project setup.

1. **Project scaffolding**: The specification, plan, and tasks MUST include creation of the correct project directory structure as defined in the constitution's Tech Stack (monorepo layout, frontend/backend separation, config files, etc.). All files MUST be placed in their proper directories from the start.

2. **Default Stack Reference enforcement**: ALL items from the "Default Stack Reference" section of the constitution MUST be reflected in the plan and tasks. This includes: runtime, framework, ORM, sessions, auth, rate limiting, frontend stack (including shadcn/ui initialization via preset command), data storage (PostgreSQL, Redis, PgBouncer, S3), environment variables setup, multi-stage Docker builds, etc.

3. **Default Principles enforcement**: ALL principles from the "Default Principles" section MUST be checked and incorporated:
   - Adaptive & Responsive Design — layout breakpoints and navigation patterns
   - Code Quality — linting, type safety, naming conventions
   - Testing Standards — test pyramid, coverage targets, testing framework setup
   - UX Consistency — design system, loading/error/empty states
   - Performance Requirements — clustering, connection pooling, lazy loading, caching
   - Governance — ADR structure, deviation process

4. **Docker & Docker Compose as final phase**: Docker setup MUST be the LAST phase — first implement all application code, then create Docker artifacts when all services are known. On completion of 001-*: every application service in `apps/` and `services/` MUST have its own Dockerfile (multi-stage, per Tech Stack rules), and root `docker-compose.yml` MUST include both application services and infrastructure services (PostgreSQL, PgBouncer, Redis, MinIO, etc.). Commands `/apeekkit.specify`, `/apeekkit.plan`, and `/apeekkit.tasks` MUST automatically inject Docker-related requirements into their outputs so that the local environment is ready to run after implementation. Verification: `docker compose up` MUST start all services without errors.

### How commands use this rule

- `/apeekkit.specify` — When generating spec for 001-*, MUST include infrastructure and project setup requirements in the specification scope.
- `/apeekkit.plan` — When planning 001-*, MUST load constitution and ensure all Default Stack Reference items and Default Principles are reflected in the technical plan. Docker phase MUST be last.
- `/apeekkit.tasks` — When generating tasks for 001-*, MUST include setup tasks for project scaffolding, shadcn/ui init, and Docker/docker-compose as the final phase. MUST verify all constitution requirements are covered by tasks.