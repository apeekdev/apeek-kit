# Docker

## Base Images

All images **MUST** use Alpine-based stable variants.

| Type | Examples |
| --- | --- |
| Application | `node:lts-alpine`, `python:X.Y-alpine` |
| Infrastructure | `postgres:X-alpine`, `redis:X-alpine`, `minio/minio` |

Non-Alpine variants (`-slim`, `-bookworm`, `-bullseye`) **MUST NOT** be used unless Alpine is unavailable. Exception **MUST** be documented in the Dockerfile.

> **Known exception:** `pgvector/pgvector:pg<version>` — no Alpine variant.

## Dockerfiles

Each service in `apps/` and `services/` **MUST** have its own `Dockerfile`. Infrastructure services **MUST** use pre-built official images.

## Multi-Stage Builds

All application Dockerfiles **MUST** use multi-stage builds. Default target stage: `production`.

### TypeScript Apps (`apps/*`)

**MUST** use `pnpm deploy` for isolated bundles. `.npmrc` **MUST** contain `inject-workspace-packages=true`.

| Stage | Action |
| --- | --- |
| `deps` | Copy `pnpm-workspace.yaml`, `pnpm-lock.yaml`, `package.json`, `.npmrc` + all relevant `package.json` files → `pnpm install --frozen-lockfile` |
| `builder` | Copy source → `pnpm --filter './packages/*' build` → compile app → `pnpm --filter <app> deploy /app/deploy-output --prod` |
| `production` | `node:lts-alpine` — copy only `/app/deploy-output` |

No manual Dockerfile updates when adding `packages/*` — `pnpm deploy` resolves workspace deps automatically.

### Frontend (`nginx`)

| Stage | Action |
| --- | --- |
| `deps` + `builder` | Build workspace packages → `vite build` |
| `production` | `nginx:alpine` + `dist/` + `nginx.conf` |

Nginx **MUST** set cache headers and `try_files $uri $uri/ /index.html` for SPA routing.

### Python Services

| Stage | Action |
| --- | --- |
| `builder` | Build deps and wheels |
| `production` | `python:X.Y-alpine` — install only pre-built wheels |

## Final Image

Final images **MUST** contain only compiled output (`dist/`), production dependencies, and static assets.

**MUST NOT** contain: source files (`.ts`, `.tsx`), `devDependencies`, tests, docs, build tooling.

`.dockerignore` **MUST** exclude source, dev artifacts, and secrets.

## Per-Service Configuration (`.env.local`)

Each service in `apps/` or `services/` maintains its own `.env.local` alongside its `Dockerfile`.

- MUST list every variable the service consumes
- Format: `VAR_NAME=default_or_empty # Description`
- MUST stay in sync with code — variable changes require updating `.env.local` in the same commit
- MUST be committed to git

> Actual `.env` files (without `.local`) MUST NOT be committed — they may contain real credentials.

Services MAY use common runtime variables such as `NODE_ENV`, `PG_POOL_SIZE_PER_WORKER`, `LOG_LEVEL`, `PORT`. Declare and document them in `.env.local` following the same pattern.
