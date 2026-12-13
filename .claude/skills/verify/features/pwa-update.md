# PWA update

An installed Vault PWA that stays open or resumes from the background picks up a new release. A stale client would keep sending version 1 writes, which the API now answers with 409 for every user. The service worker is registered at module level in `src/main.tsx` with `registerType: 'autoUpdate'`, as on main. `src/utils/functions/pwaUpdate.ts` holds the check timing, and `src/utils/functions/pwaUpdate.test.ts` proves it: a check every hour and on becoming visible, a hide starts no check, none while an input holds text, and one that fails does not stop the next. `journeys/pwa-update.sh` drives it end to end in a real browser.

## Sub-features

- `pwa-update-check`: `registration.update()` runs every `VITE_UPDATE_CHECK_SECONDS` (default 3600) and on each `visibilitychange` to visible.
- `pwa-update-gate`: a check is skipped while any text input or textarea holds text. The next tick or resume tries again.
- `pwa-update-apply`: `autoUpdate` skips waiting and claims clients, so a found release takes over and the page reloads shortly after. A plain reload reaches the new code too, as it does on main.
- `pwa-update-lock`: a reload drops the in-memory vault key, so the user unlocks again.

## Limits

The gate sits on this tab's own checks only. A tab that loads a release (a reload, a new tab, or a tab with no typed text whose check finds it) activates the new worker, and every other open tab reloads, typed text included. Main does the same. This is not fixed here.

## How to get to it (user POV)

- Keep the installed app open, or switch away from it, while a new release is deployed.
- Return to it. It reloads into the new build, then asks for the master password.

## Driving it with agent-browser

Needs no API, no sign-in and no `up.sh`. It picks a free port, so `:5173` and any running verify stack are untouched. It keeps its own state dir (`.verify/state-pwa`, removed when it ends) and its own browser session, and writes its own evidence folder named `..._pwa-update`. So it runs beside a stack from `up.sh`, which neither reads nor writes `.verify/state/`, and a `down.sh` during the run stops nothing it uses.

```bash
.claude/skills/verify/scripts/journeys/pwa-update.sh
```

It builds v1 and v2 of this branch in parallel with `VITE_BUILD_MARKER` and a 2 s `VITE_UPDATE_CHECK_SECONDS` (process env at build time, never written to a file), and copies one into the served dir whenever the check needs a new release. It serves the dir with `vite preview` through `scripts/pwa/preview.config.mjs`, and writes `pwa-update.txt`, `pwa-requests.log` (one line per request, so `GET /sw.js` is a check), `pwa-NN-*.png` from its own `vaultfe-pwa` session, and the two build logs (`pwa-build-v1.log`, `pwa-build-v2.log`) and `pwa-preview.log` to the evidence folder. The marker is read from the entry script the page loaded.

- **Typed input.** v1 is open and controlled. With text in the email field, v2 is published, and 6.5 s of ticks (2 s each), a hide and show, then 2 s more send no `GET /sw.js`. The page, its sentinel and its text stay. With the field emptied, a hide and show finds v2 and reloads into it.

## Gotchas

- The harness can't hide a tab, so `hide` and `show` override `document.visibilityState` and dispatch `visibilitychange`. The listener, `registration.update()` and the reload are real.
- The page must be under service worker control for the reload to fire. The journey reloads once before it starts, as an installed app would have.
- The journey no longer drives the one-time rollout from `c0eff9f`, a client from before the explicit `registerSW` call, or the two-tab reload that the Limits section describes. The plan dropped the first, and the second is main's behavior, not a rule. A hand drive of two tabs needs a third build, which the journey no longer makes (`VITE_BUILD_MARKER=v3 VITE_UPDATE_CHECK_SECONDS=2 node_modules/.bin/vite build --mode pwa-verify --outDir <dir>`): publish it, load it in a second tab while the first holds typed text, and the first reloads and loses it.
- `publish` copies with `cp`. macOS's `rsync` skips a file whose size and second of mtime match, and two builds made together can match, so `sw.js` stayed the old one and no update ever landed.
- A tab with no typed text reloads when an update lands, for example when it stays visible for hours. The idle lock drops the key after `VITE_AUTO_LOCK_SECONDS` of the same inactivity.
