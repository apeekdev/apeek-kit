# Environments

Every feature MUST be deployable to all environments. Environment-specific behavior MUST be controlled via environment variables, not code branches.

| Environment | Purpose                        |
|-------------|--------------------------------|
| `local`     | Local development              |
| `dev`       | Development and integration    |
| `stage`     | Staging (production data copy) |
| `prod`      | Production                     |
