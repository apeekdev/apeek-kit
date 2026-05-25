# CORS

`cors` middleware on Express.js:

- **Allowed origins:** MUST be configured via env variable (`CORS_ALLOWED_ORIGINS`); MUST NOT be hardcoded
- **Credentials:** MUST set `credentials: true` (session cookie transmission)
- **Production:** MUST allow only required HTTP methods and headers; MUST NOT use wildcard `*`
