# CI/CD & Production Builds

## GitLab CI

- Single root `.gitlab-ci.yml` for all pipeline stages and jobs
- Secrets MUST NOT be stored in the file — only non-secret variables; secrets come from GitLab CI/CD Settings
- Connection parameters MUST be passed via CI/CD variables, never hardcoded

## Pipeline Stages (sequential, strict order)

All jobs execute **sequentially** — avoid parallel jobs.

1. **build** — build Docker images via Kaniko
2. **deploy** — deploy infrastructure crontainers first (Redis, etc.), then application containers
3. Additional stages (if needed) are added after deploy

Deploy order within stage:

1. Infrastructure services (Redis, databases) — deployed first
2. Application services (API, Node, Frontend) — deployed after infrastructure is ready

## Extends Pattern

Each job is defined as a **template** (`.job-name`) and extended per environment:

```yaml
.build-api:          # template with shared logic
build-api-dev:       # extends .build-api, env-specific variables
build-api-stage:     # extends .build-api
build-api-prod:      # extends .build-api
```

- Template (`.dot-prefix`) contains the script, image, and shared config
- Environment-specific jobs override only `variables`, `rules`, and `needs`

## Variables

- **Top-level variables** — shared across all environments (image names, versions)
- **Job-level variables** — environment-specific overrides (tags, URLs, container names)
- Naming convention: `{PRODUCT}_{VARIABLE_NAME}` (e.g., `APEEKFLOW_REDIS_URL`)

## Branch & Tag Naming for Rules


| Environment | Branch rule                       | Tag rule                                 | Image tag format                        |
| ----------- | --------------------------------- | ---------------------------------------- | --------------------------------------- |
| dev         | `$CI_COMMIT_BRANCH =~ /^dev.*/`   | `$CI_COMMIT_TAG =~ /^build-*-dev.*/`     | `dev-{service}-{CI_COMMIT_SHORT_SHA}`   |
| stage       | `$CI_COMMIT_BRANCH =~ /^stage.*/` | —                                        | `stage-{service}-{CI_COMMIT_SHORT_SHA}` |
| prod        | `$CI_COMMIT_BRANCH == "master"`   | `$CI_COMMIT_TAG =~ /^v\d+\.\d+\.\d+.*$/` | `prod-{service}-{CI_COMMIT_TAG}`        |


- **dev/stage**: image tagged with `CI_COMMIT_SHORT_SHA` (commit hash)
- **prod**: image tagged with `CI_COMMIT_TAG` (semantic version)

## Production Image Builds (Kaniko)

- All images built via **Kaniko** (`gcr.io/kaniko-project/executor:debug`) inside GitLab CI
- `entrypoint: [""]` — required for GitLab CI runner compatibility
- Each service has its own CI job with a named Dockerfile target (`--target`)
- Build context: repository root (allows `COPY` from `packages/`)
- `--skip-unused-stages` — only build the target stage and its dependencies
- Layer caching: `--cache=true --cache-repo=<registry>/<project>/cache`

## Job Dependencies (needs)

Jobs are chained sequentially via `needs`:

```
build-api → build-frontend → build-node → deploy-redis → deploy-api → deploy-node → deploy-frontend
```

Build jobs complete before any deploy begins. Infrastructure deploys before application deploys.

## Service Publishing (Traefik)

Application containers (frontend, backend, etc.) are published via **Traefik** reverse proxy using Docker labels:

- Containers MUST be connected to both the project network and the Traefik network (`--network ${TRAEFIK_NETWORK}`)
- Traefik labels on each application container configure routing, TLS, and certificate auto-issuance:

```yaml
--label traefik.enable=true
--label traefik.http.routers.${NAME}.entrypoints=https
--label traefik.http.routers.${NAME}.rule=Host(`${HOST}`) && PathPrefix(`/api`)
--label traefik.http.routers.${NAME}.tls=true
--label traefik.http.routers.${NAME}.tls.certresolver=prod
--label traefik.http.services.${NAME}.loadbalancer.server.port=${PORT}
```

- TLS certificates are issued and renewed **automatically** by Traefik's certresolver
- No manual certificate management or nginx TLS configuration required

**Infrastructure containers** (PostgreSQL, Redis, MinIO, etc.) are NOT published through Traefik — they are accessible only within the Docker network and MUST NOT be exposed externally.