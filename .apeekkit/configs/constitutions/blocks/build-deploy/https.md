# HTTPS/TLS

- **Production/Stage/Dev:** TLS termination handled externally by Traefik reverse proxy — no additional configuration needed per service
- **Application containers:** MUST listen on HTTP only; MUST NOT terminate TLS themselves
- **Local development:** HTTPS is not required — all services run over plain HTTP
- **Secure cookies:** `secure: true` MUST be set in non-local environments (where Traefik provides TLS)
