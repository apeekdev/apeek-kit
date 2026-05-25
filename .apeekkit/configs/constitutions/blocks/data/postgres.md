# PostgreSQL

## General

**PostgreSQL (Alpine)** — primary data store. Image MUST be `postgres:<version>-alpine`.

- Local: MUST run as Docker container in docker-compose
- Dev/stage/prod: MUST use managed cloud service (not in GitLab CI)
- **pgvector:** if embeddings are needed, MUST use `pgvector/pgvector:pg<version>` (non-Alpine, explicit exception)
