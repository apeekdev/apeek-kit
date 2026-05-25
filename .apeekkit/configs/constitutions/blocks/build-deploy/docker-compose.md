# Docker Compose

`docker-compose.yml` **MUST** reside in the project root. `.env.local` **MUST** exist alongside it with all required environment variables.

## Services

### Infrastructure

External dependencies (PostgreSQL, PgBouncer, Redis, MinIO, etc.) **MUST** be defined in `docker-compose.yml`. Each new external dependency **MUST** be added in the same commit.

- Use official images
- Stateful services **MUST** use dedicated named volumes (`postgres_data`, `redis_data`, `minio_data`)
- Shared volumes **MUST NOT** be used

### Applications

Application services **MUST** also be defined in `docker-compose.yml`.

- **MUST** reference a `Dockerfile` from the corresponding directory (`build.context` + `build.dockerfile`)
- **MUST** be stateless
- `env_file: .env.local`

## Startup Order

Infrastructure services **MUST** start before application services. Use `depends_on` with `condition: service_healthy` where applicable.

## Root Configuration (`.env.local`)

A single `.env.local` in the project root — central configuration for `docker-compose`.

- MUST contain all environment variables for the full stack, grouped by service
- MUST be committed — local defaults only, no secrets
- MUST enable zero-config startup: `git clone` → `docker compose up`
