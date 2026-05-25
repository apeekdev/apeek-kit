# Redis

**Redis (LTS/stable)** — session store, rate limiter, cache.

- Local: MUST run as Docker container in docker-compose
- Dev/stage/prod: MUST use managed cloud service
- Application SHOULD use a single shared Redis instance for sessions, rate limiting, and caching unless load requires separation
