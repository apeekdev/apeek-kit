# Postgres Migrations

Managed via `drizzle-kit`:

- **Workflow:** schema change → `drizzle-kit generate` → commit migration SQL alongside schema. Migration files (`drizzle/` directory) MUST be committed to git — they are required at runtime
- **Initial setup:** after creating the schema, run `drizzle-kit generate` to create the initial migration before first deployment
- **Direct push:** PROHIBITED in dev/stage/prod (allowed only for local prototyping)
- **Cluster safety:** migrations run in master process only — workers wait until complete
- **Connection:** direct PostgreSQL (`DATABASE_MIGRATION_URL`), bypassing PgBouncer — DDL incompatible with transaction pooling
- **`DB_AUTO_MIGRATE`** (default: `true`) — auto-apply pending migrations on startup
- **`DB_MIGRATE_TARGET`** (optional) — migrate to specific version (up or down)