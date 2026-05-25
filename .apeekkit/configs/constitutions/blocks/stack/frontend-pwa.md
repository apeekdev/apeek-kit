# Progressive Web App (PWA)

The application MUST be installable as a Progressive Web App and support "Add to Home Screen" on mobile devices:

- **Web App Manifest:** A valid `manifest.json` MUST be present with `name`, `short_name`, `icons` (at least 192×192 and 512×512), `start_url`, `display: "standalone"`, `theme_color`, and `background_color`.
- **Service Worker:** A service worker MUST be registered to enable offline caching of the app shell (HTML, CSS, JS bundles). Use `vite-plugin-pwa` for integration with the Vite build pipeline.
- **Installability:** The app MUST pass Chrome's PWA installability criteria (valid manifest + registered service worker + served over HTTPS or localhost).
- **Mobile "Add to Home Screen":** The app MUST display correctly when launched from the home screen on iOS and Android — no browser chrome, standalone display mode, correct splash screen via manifest icons and `theme_color`.
- **Meta tags:** `<meta name="apple-mobile-web-app-capable" content="yes">`, `<meta name="apple-mobile-web-app-status-bar-style" content="default">`, and `<link rel="apple-touch-icon">` MUST be present for iOS support.