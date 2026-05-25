# Local Development (docker-compose)

Root `docker-compose.yml` MUST always be kept up-to-date:

- `env_file: .env.local` for all services
- MUST include all infrastructure (PostgreSQL, PgBouncer, Redis, MinIO, etc.) and all application services (backend, frontend, etc.)
- New service or dependency → MUST update `docker-compose.yml` in the same commit
- Each stateful service MUST have a dedicated named volume (`postgres_data`, `redis_data`, `minio_data`). Shared volumes MUST NOT be used
