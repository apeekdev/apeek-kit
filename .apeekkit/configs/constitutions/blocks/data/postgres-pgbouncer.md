# PgBouncer

Connection pooling proxy, ALL environments:

- App MUST connect to PgBouncer (`transaction` mode); MUST NOT connect directly to PostgreSQL (except migrations)
- `AUTH_TYPE=scram-sha-256` MUST be set. MD5/plain-text MUST NOT be used
- Ports: `6432` — PgBouncer (`DATABASE_URL`), `5432` — direct PostgreSQL (`DATABASE_MIGRATION_URL`, migrations only)