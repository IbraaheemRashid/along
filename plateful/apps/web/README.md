# Along web landing, preview & legal pages

React + Vite companion site for Along, the Daybook peptide protocol tracker for iPhone.

Run `pnpm install`, then `pnpm dev`. `pnpm build`, `pnpm check` and `pnpm test` verify the bundle, protocol preview model, waitlist fail-closed behavior, and legal/support routing. Node 22.12+ is supported by the selected Vite release.

## Routes

- `/` — Responsive Daybook landing page and in-memory interactive preview.
- `/?demo=1` — Standalone portrait preview frame.
- `/privacy` (also `/legal/privacy`, `#/privacy`) — Privacy Policy.
- `/terms` (also `/legal/terms`, `#/terms`) — Terms of Service (non-medical boundaries, manual Vault, auto-renewing yearly/monthly membership with no free trial).
- `/eula` (also `/legal/eula`, `#/eula`) — Apple App Store End-User License Agreement.
- `/support` (also `#/support`) — Support & FAQ (membership restore/cancel, backups, account deletion).

`public/_redirects` provides a Cloudflare Pages SPA fallback (`/* /index.html 200`) so direct requests to `/privacy`, `/terms`, `/eula`, `/support`, and `/legal/*` serve the React app cleanly, while hash routes also work on plain static hosting.

## Privacy & waitlist posture

- Preview entries exist only in React memory and clear on refresh. There are no cookies, browser storage, external requests, analytics, AI calls, or remote health-data submission.
- The visible waitlist is intentionally disabled and collects no email address. `src/waitlist.mjs` remains a fail-closed preparatory adapter requiring HTTPS API/privacy URLs, Turnstile site key, and `VITE_WAITLIST_ENABLED=true`.
- No checkout, payment, or free trial is active on this site.
