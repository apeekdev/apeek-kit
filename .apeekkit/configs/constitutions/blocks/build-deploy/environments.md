# Project Environment

Every feature MUST be deployable to all four environments. Environment-specific behavior MUST be controlled via environment variables, not code branches.

## Environments

| Environment | Purpose | Deploy |
| --- | --- | --- |
| `local` | Local development | docker-compose |
| `dev` | Development | GitLab CI/CD |
| `stage` | Staging (production data copy) | GitLab CI/CD |
| `prod` | Production | GitLab CI/CD |
