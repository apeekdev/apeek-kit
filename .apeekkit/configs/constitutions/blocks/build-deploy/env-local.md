# Environment Variables (`.env.local`)

## Per-Service `.env.local`

- Each service MUST have `.env.local` with descriptions of ALL its env variables
- Format: `VAR_NAME=default_or_empty # Description of the variable`
- MUST be kept in sync — add/remove/rename variable → update `.env.local` in the same commit
- MUST be committed to git. Actual `.env` files (without `.local`) MUST NOT be committed
- `NODE_ENV`: `development` for local, `production` for dev/stage/prod
- `PG_POOL_SIZE_PER_WORKER` (default: `20`) — maximum number of outgoing PostgreSQL connections per `node:cluster` worker (to PgBouncer)

## Root `.env.local`

- Project root MUST contain `.env.local` with all variables for local docker-compose and `pnpm dev`
- MUST be committed — contains only local defaults, no secrets
- Goal: `git clone` + `docker compose up` (or `pnpm dev`) MUST work immediately
