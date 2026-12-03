# PWA update

An installed Vault PWA that stays open or resumes from the background picks up a new release. A stale client would keep sending version 1 writes, which the API answers with 409 once a user has keys. The service worker is registered at module level in `src/main.tsx`, and `src/utils/functions/pwaUpdate.ts` holds the timing.

## Sub-features

- `pwa-update-check`: `registration.update()` runs every `VITE_UPDATE_CHECK_SECONDS` (default 3600) and on each `visibilitychange` to visible.
- `pwa-update-held`: a new worker waits (`registerType: 'prompt'`) until it is safe to apply. The page keeps running its old build.
- `pwa-update-apply`: the update is applied only on a visible tab, and only when no text input or textarea holds text. It applies when the update lands on a tab the user hasn't touched since it loaded or resumed, or at the next resume. Applying skips the waiting worker, and the page reloads once.
- `pwa-update-lock`: a reload drops the in-memory vault key, so the user unlocks again. That is the cost of applying, which is why a tab the user is using is never reloaded by the timed check.

## How to get to it (user POV)

- Keep the installed app open, or switch away from it, while a new release is deployed.
- Return to it. It reloads into the new build, then asks for the master password.

## Driving it with agent-browser

Needs no API, no sign-in and no `up.sh`. It picks a free port, so `:5173` and any running verify stack are untouched.

```bash
.claude/skills/verify/scripts/journeys/pwa-update.sh
```

It builds three versions into one scratch dir with `VITE_BUILD_MARKER` and a 5 s `VITE_UPDATE_CHECK_SECONDS` (process env at build time, never written to a file), serves it with `vite preview` through `scripts/pwa/preview.config.mjs`, and writes `pwa-update.txt`, `pwa-requests.log` (one line per request, so `GET /sw.js` is the update check) and `pwa-NN-*.png` to the evidence folder. The marker is read from the entry script the page loaded.

- **Held.** After v1 loads and a key press, v2 is built. The timed check fetches `sw.js` again, a v2 worker waits, and the page is still v1 with its sentinel alive.
- **Typed input.** With text in the email field, hide and show leaves the page on v1.
- **Resume.** With the field empty, hide and show reloads into v2 (new entry script, sentinel gone).
- **Resume again.** v3 lands on a hide and show alone.

## Gotchas

- The harness can't hide a tab, so `hide` and `show` override `document.visibilityState` and dispatch `visibilitychange`. The listener, `registration.update()` and the reload are real.
- The page must be under service worker control for the reload to fire. A fresh install is, because `clientsClaim` is on, and the journey reloads once anyway.
- A tab the user hasn't touched is reloaded when an update lands, for example when it stays visible for hours. The idle lock drops the key after `VITE_AUTO_LOCK_SECONDS` of the same inactivity.
