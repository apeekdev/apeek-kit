# Nginx (Frontend Container)

Nginx runs **inside the frontend Docker container** to serve the compiled frontend and proxy API requests to the backend.

## Static Files

- Serves compiled frontend build output (HTML, JS, CSS, assets)
- Root points to the build output directory

## API Reverse Proxy (local only)

Nginx proxies `/api/` requests to the backend **only in local Docker environment**. On dev/stage/prod this is handled by Traefik.

- **`location /api/`** — proxies to backend service (`proxy_pass http://<container_name>:PORT/`), where `<container_name>` is the Docker network name of the backend container
- **Headers:** `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto` MUST be forwarded to backend
- **Express `trust proxy`:** MUST be enabled (`app.set('trust proxy', 1)`) — required for correct client IP detection by rate limiter and session behind nginx/Traefik
