# Rate Limiting

`express-rate-limit` + Redis store. Each limit MUST be a separate middleware instance.

| Endpoint | Limit | Window |
| --- | --- | --- |
| Auth (login, register) | 5 attempts | 15 min |
| Password reset | 3 requests | 60 min |

- **Scope:** per-IP only (protects against credential stuffing from single source)
- **429 response:** MUST include `Retry-After` header
- **Configuration:** all rate limit values (limits and windows) MUST be configurable via environment variables, read once at container startup. Defaults from the table above SHOULD apply when variables are not set
- **Logging:** all rate limit events MUST be logged for security monitoring
