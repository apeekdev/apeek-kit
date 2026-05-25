# User Sessions

`express-session` + `connect-redis`:

- **Store:** Redis (native TTL)
- **TTL:** 30 days (`maxAge: 30 * 24 * 60 * 60 * 1000`)
- **Revocation:** administrator MUST be able to revoke any session before TTL expiry
- **User block/delete:** ALL active sessions MUST be invalidated immediately
