# Bootstrap Rule (001-* features)

**IMPORTANT:** When creating or updating a constitution, a Bootstrap Rule section MUST be present. ALL requirements from this section MUST be transferred in full — wording and style may be adapted, but no requirement may be dropped or weakened.

When the feature being created has a `001-*` prefix (the very first feature in the project), the following rules MUST be enforced automatically — even if the user did not explicitly mention them in their request:

## Mandatory Requirements for 001-*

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

## How commands use this rule

### /apeekkit.specify
When generating spec for 001-*, MUST include infrastructure and project setup requirements in the specification scope.

### /apeekkit.plan
When planning 001-*, MUST load constitution and ensure all Default Stack Reference items and Default Principles are reflected in the technical plan. Docker phase MUST be last.

### /apeekkit.tasks
When generating tasks for 001-*, MUST include setup tasks for project scaffolding, shadcn/ui init, and Docker/docker-compose as the final phase. MUST verify all constitution requirements are covered by tasks.
