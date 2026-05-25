# Reverse Proxy (nginx)

- **`location /api/`** — proxy to backend service (`proxy_pass http://<container_name>:PORT/`), where `<container_name>` is the Docker Compose service name of the backend container
- **Headers:** `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto` MUST be forwarded to backend
- **Express `trust proxy`:** MUST be enabled (`app.set('trust proxy', 1)`) — required for correct client IP detection by rate limiter and session behind nginx