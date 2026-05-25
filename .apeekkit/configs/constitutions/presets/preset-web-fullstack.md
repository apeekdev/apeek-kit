# Constitution Template: Web Services

Default constitution template for web service projects. Used by `/apeekkit.constitution` as the base configuration when creating a constitution for projects built on web technologies (frontend + backend + infrastructure). Contains the default tech stack, development principles, and bootstrap rules for initial project setup (001-*).

## Default Tech Stack

**IMPORTANT:** When creating or updating a constitution, a Tech Stack section MUST be present. ALL requirements from this section MUST be transferred in full — wording and style may be adapted, but no requirement may be dropped or weakened. The user may confirm, partially override, or fully replace individual items.

### Target Load

- **1000 concurrent users** — baseline for architecture, infrastructure sizing, and load testing targets.

## Blocks

| Category | Block |
| --- | --- |
| stack | [target-versions.md](../blocks/stack/target-versions.md) |
| stack | [backend-node.md](../blocks/stack/backend-node.md) |
| stack | [frontend.md](../blocks/stack/frontend.md) |
| stack | [frontend-pwa.md](../blocks/stack/frontend-pwa.md) |
| stack | [files-structure.md](../blocks/stack/files-structure.md) |
| stack | [llm.md](../blocks/stack/llm.md) |
| data | [postgres.md](../blocks/data/postgres.md) |
| data | [postgres-migrations.md](../blocks/data/postgres-migrations.md) |
| data | [postgres-pgbouncer.md](../blocks/data/postgres-pgbouncer.md) |
| data | [postgres-seeding.md](../blocks/data/postgres-seeding.md) |
| data | [redis.md](../blocks/data/redis.md) |
| data | [s3.md](../blocks/data/s3.md) |
| developing | [mcp-servers.md](../blocks/developing/mcp-servers.md) |
| security | [cors.md](../blocks/security/cors.md) |
| security | [password-policy.md](../blocks/security/password-policy.md) |
| security | [rate-limiting.md](../blocks/security/rate-limiting.md) |
| security | [user-sessions.md](../blocks/security/user-sessions.md) |
| ux-ui | [shadcn.md](../blocks/ux-ui/shadcn.md) |
| ux-ui | [tailwind.md](../blocks/ux-ui/tailwind.md) |
| ux-ui | [adaptive.md](../blocks/ux-ui/adaptive.md) |
| ux-ui | [ux.md](../blocks/ux-ui/ux.md) |
| ux-ui | [surface-tokens.md](../blocks/ux-ui/surface-tokens.md) |
| ux-ui | [charts.md](../blocks/ux-ui/charts.md) |
| ux-ui | [indigo.md](../blocks/ux-ui/colors/indigo.md) |
| ux-ui | [medium.md](../blocks/ux-ui/density/medium.md) |
| principles | [code-quality.md](../blocks/principles/code-quality.md) |
| principles | [testing.md](../blocks/principles/testing.md) |
| principles | [performance.md](../blocks/principles/performance.md) |
| principles | [governance.md](../blocks/principles/governance.md) |
| build-deploy | [nginx-reverse.md](../blocks/build-deploy/nginx-reverse.md) |
| build-deploy | [environments.md](../blocks/build-deploy/environments.md) |
| build-deploy | [env-local.md](../blocks/build-deploy/env-local.md) |
| build-deploy | [docker.md](../blocks/build-deploy/docker.md) |
| build-deploy | [docker-compose.md](../blocks/build-deploy/docker-compose.md) |
| build-deploy | [https.md](../blocks/build-deploy/https.md) |
| build-deploy | [gitlabci.md](../blocks/build-deploy/gitlabci.md) |
| bootstrap | [bootstrap-rules.md](../blocks/bootstrap/bootstrap-rules.md) |

