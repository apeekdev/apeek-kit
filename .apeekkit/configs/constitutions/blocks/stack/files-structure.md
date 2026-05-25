# Directory Structure (MANDATORY)

pnpm monorepo with strict directory conventions. Three top-level directories separate **TypeScript applications** (`apps/`), **shared library packages** (`packages/`), and **non-JS services** (`services/`):

```
project/
├── pnpm-workspace.yaml       # packages: ['apps/*', 'packages/*']
├── package.json               # workspace scripts: dev, build, lint, test
├── .npmrc                     # pnpm settings (shamefully-hoist=false, inject-workspace-packages=true)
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
- `packages/*` — shared TypeScript library packages, managed by pnpm workspace. NO Dockerfiles — consumed by `apps/*` as workspace dependencies. MUST be pre-built (compiled to `.js` + `.d.ts`) — Node.js does not support TypeScript type stripping for files in `node_modules`. Each package MUST have a `build` script and export compiled output via `exports` field in `package.json`
- `services/*` — non-JS services (Python, Go, etc.), NOT in `pnpm-workspace.yaml`. Own dependency management (`pyproject.toml`, `go.mod`) and Dockerfile

**API contracts:**

- Each service MUST keep its OpenAPI spec in its own `api/` directory (e.g., `apps/backend/api/openapi.yaml`)
- The service that implements the API owns its contract. Consumers generate typed clients from the producer's spec
- Shared TypeScript types (DTOs, enums) go into `packages/shared-types/`

**Commit rules:**

- Adding a new TypeScript app/package MUST update `pnpm-workspace.yaml` in the same commit
- Adding a new app or service MUST update root `docker-compose.yml` in the same commit
- `pnpm-workspace.yaml` MUST list: `['apps/*', 'packages/*']`