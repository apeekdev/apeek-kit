# CI/CD & Production Builds

## GitLab CI

- Single root `.gitlab-ci.yml` for all pipeline stages and jobs
- Deployment pipelines MUST NOT include infrastructure (PostgreSQL, S3/MinIO, Redis) — managed services in dev/stage/prod
- Connection parameters MUST be passed via CI/CD variables, never hardcoded

## Production Image Builds (Kaniko)

- All images built via **Kaniko** (`gcr.io/kaniko-project/executor`) inside GitLab CI
- Each service has its own CI job. Build context: repository root (allows `COPY` from `packages/`)
- Layer caching: `--cache=true --cache-repo=<registry>/<project>/cache`