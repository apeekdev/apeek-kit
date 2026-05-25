# Docker Images & Builds

## Alpine Base Images

- ALL Docker images MUST use Alpine-based stable versions
  - Application: `node:lts-alpine`, `python:X.Y-alpine`
  - Infrastructure: `postgres:X-alpine`, `redis:X-alpine`, `minio/minio` (Alpine by default)
- Non-Alpine variants (`-slim`, `-bookworm`, `-bullseye`) — MUST NOT be used unless Alpine is unavailable
- **Known exception:** `pgvector/pgvector:pg<version>` — no Alpine variant. Reason MUST be documented in Dockerfile

## Containers

- Each service in `apps/` and `services/` MUST have its own Dockerfile
- Infrastructure services MUST run as pre-built Alpine-based Docker containers
- Local dev: `docker compose up` or `pnpm dev` (app services) + Docker (infra)
- Application containers MUST be stateless — all persistent data in external services (PostgreSQL, Redis, S3)

## No Source Code in Images

- Final images MUST contain only compiled JS (`dist/`), production `node_modules`, static assets
- MUST NOT contain: source files (`.ts`, `.tsx`), `devDependencies`, tests, docs, build tooling
- `.dockerignore` MUST exclude source, dev artifacts, and secrets

## Multi-Stage Builds

All application Dockerfiles MUST use multi-stage builds. Default target stage: `production`.

### TypeScript Apps (`apps/*`)

MUST use `pnpm deploy` for isolated bundles:

- **`.npmrc` MUST contain `inject-workspace-packages=true`** — required by pnpm v10 for `pnpm deploy` to work with workspace dependencies
- Stage 1 `deps` — copy `pnpm-workspace.yaml`, `pnpm-lock.yaml`, `package.json`, `.npmrc` + all relevant `package.json` files → `pnpm install --frozen-lockfile`
- Stage 2 `builder` — copy source, build workspace packages (`pnpm --filter './packages/*' build`), compile app TypeScript → `pnpm --filter <app> deploy /app/deploy-output --prod`
- Stage 3 `production` — `node:lts-alpine`, copy only `/app/deploy-output`
- No manual Dockerfile updates when adding `packages/*` — `pnpm deploy` resolves workspace deps automatically

### Frontend Docker Image (nginx)

- Stages: (1) `deps` + `builder` → build workspace packages (`pnpm --filter './packages/*' build`) → `vite build`, (2) `production` → `nginx:alpine` + `dist/` + `nginx.conf`
- Nginx MUST set cache headers + `try_files $uri $uri/ /index.html` for SPA routing

### Production Build Optimization

- Only production dependencies in final image (`pnpm deploy --prod`)
- Backend: `tsc` or `esbuild`

### Python Services

- Stage 1 `builder` — build deps and wheels
- Stage 2 `production` — `python:X.Y-alpine`, install only pre-built wheels. MUST NOT contain build tools, tests, docs
