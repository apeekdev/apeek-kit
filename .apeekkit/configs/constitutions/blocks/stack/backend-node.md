# Runtime & Backend

- **Backend framework:** MUST use Express.js + `node:cluster` (all CPU cores); session and rate limiter state MUST be shared via Redis
- **ORM:** MUST use Drizzle ORM (types inferred from TS schema, no code generation)
