# Auth (demo mode)

- **Login & Registration screens** MUST be present — standard UI with email/password fields
- **No real backend:** credentials are hardcoded in `.env.local` and checked client-side
- **Login logic:** compare form input against `import.meta.env.VITE_DEMO_EMAIL` / `VITE_DEMO_PASSWORD`. On match — set auth state (Zustand store + `localStorage`), redirect to app. On mismatch — show error
- **Registration:** UI-only form (no actual account creation). On submit — show success message and redirect to login
- **Auth state:** persisted in `localStorage`, checked on app load via `useAuth` hook. Protected routes redirect to login when unauthenticated
- **Logout:** clear auth state from store and `localStorage`, redirect to login