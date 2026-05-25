# HTTPS/TLS

- **Termination:** MUST be handled externally via centralized Traefik reverse proxy (outside project scope)
- **Application services:** MUST listen on HTTP only; MUST NOT terminate TLS themselves
- **Secure cookies:** `secure: true` MUST be set in non-local environments where Traefik provides TLS
