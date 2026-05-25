# Performance Requirements

The application MUST meet the following performance targets:

| Metric                          | Target          | Measurement Tool      |
| ------------------------------- | --------------- | --------------------- |
| **Largest Contentful Paint**    | ≤ 2.5s          | Lighthouse / Web Vitals |
| **First Input Delay**           | ≤ 100ms         | Lighthouse / Web Vitals |
| **Cumulative Layout Shift**     | ≤ 0.1           | Lighthouse / Web Vitals |
| **Time to Interactive**         | ≤ 3.5s          | Lighthouse             |
| **API response (p95)**          | ≤ 500ms         | APM / monitoring       |
| **API response (p99)**          | ≤ 1000ms        | APM / monitoring       |
| **Concurrent users**            | ≥ 1000          | Load testing (k6/Artillery) |
| **JS bundle size (initial)**    | ≤ 200KB gzipped | Build analysis         |

Non-negotiable rules:
- **Clustering & connection pooling:** per Tech Stack (Runtime & Backend, PgBouncer sections)
- **Lazy loading:** Routes and heavy components MUST be code-split and lazily loaded.
- **Image optimization:** All images MUST use modern formats (WebP/AVIF) with responsive `srcset`. No unoptimized images > 200KB.
- **Database queries:** N+1 queries are prohibited. All list endpoints MUST use pagination.
- **Caching strategy:** Define and document caching layers (browser cache, CDN, Redis, application-level) for each major data flow. TanStack Query MUST be used for API response caching on the frontend.
- **Performance budgets:** CI MUST include bundle size checks. Regressions exceeding 10% MUST fail the build.
- **Load testing:** Application MUST pass load tests with 1000 concurrent users before production release (k6 or Artillery).
- **Monitoring:** Production MUST have Real User Monitoring (RUM) for Core Web Vitals tracking.