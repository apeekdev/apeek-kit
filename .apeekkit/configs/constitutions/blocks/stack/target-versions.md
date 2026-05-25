# Target Versions (MANDATORY)

Target major versions for all stack components. All components MUST use stable LTS versions where available; when LTS is not applicable — latest stable release within the specified major. When creating or updating a constitution, both tables MUST be transferred in full. The user may override individual versions.

**Core (languages, runtimes, infrastructure images):**

| Category | Technology | Target Version | Notes |
| --- | --- | --- | --- |
| **Runtime** | Node.js | 24.x LTS | Active LTS "Krypton" |
| **Runtime** | pnpm | 10.x | |
| **Runtime** | TypeScript | 5.x | `strict: true`, latest 5.9.x |
| **Runtime** | Python | 3.13.x | When ML services needed |
| **Database** | PostgreSQL | 16.x | Alpine image |
| **Database** | pgvector | pg16 | When embeddings needed |
| **Database** | PgBouncer | 1.25.x | edoburu/pgbouncer, Alpine image |
| **Cache** | Redis | 8.x | RSALv2/SSPLv1/AGPLv3 license |
| **Infra** | nginx | 1.x | Alpine image, frontend |
| **Infra** | Docker Compose | 2.x | `docker compose` (v2) |