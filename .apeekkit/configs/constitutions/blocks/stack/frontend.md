# Frontend

- **Bundler:** Vite
- **Framework:** React.js
- **Rendering mode:** MUST use CSR only — pure SPA, static files via nginx. SSR/SSG MUST NOT be used
- **Routing:** MUST use React Router v7 (framework mode), `ssr: false` in `react-router.config.ts` for SPA mode. SSR adapters (`@react-router/express`, `@react-router/node`) MUST NOT be used
- **Server state:** TanStack Query
- **Client state:** Zustand
- **Forms:** React Hook Form + Zod (schema validation)
- **Path aliases:** MUST use `@` as alias. MUST NOT use `~`
- **Auth context:** React Context + TanStack Query (`useAuth` hook)