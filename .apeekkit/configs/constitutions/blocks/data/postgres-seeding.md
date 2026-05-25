# DB Seed & Startup

- **Seed:** runs in master process only, MUST be idempotent
- **Connection:** via PgBouncer (`DATABASE_URL`) — standard DML, compatible with transaction pooling
- **Startup order:** migrations (direct PG) → seed (PgBouncer) → fork workers
- **Superadmin init:** idempotent create/update via seed, credentials from env variables