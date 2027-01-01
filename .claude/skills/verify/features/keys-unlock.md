# Key unlock

After Clerk sign-in, a user with a key bundle must type the master password before any signed-in route opens. The browser unwraps the vault key and keeps it in React state only. The same unwrap yields the key verifier, which goes straight into `PUT /keys/verifier` and is never stored. A reload, a sign-out and `VITE_AUTO_LOCK_SECONDS` seconds without input all drop it, and the app returns to `/unlock`. The spec for every handle below is the hifis frames in `../../../Wiki/Personal/Projects/Vault/security-redesign-hifis.html` (from the repo root).

## Sub-features

- `keys-unlock-gate`: while the key isn't in memory, `/`, `/profile`, `/categories` and `/items/:id` redirect to `/unlock?next=<path>`. Unlocking returns to `next`. Under a modal route, `next` is the page under the modal. `/setup` with a bundle also ends on `/unlock`.
- `keys-unlock-password`: a wrong password shows the alert and sends nothing to the server. The right one opens the route. Enter in the field submits.
- `keys-unlock-after-setup`: setup hands its new vault key to memory, so a user who just finished it isn't asked to unlock.
- `keys-unlock-409`: a `POST /keys` that returns 409 (a bundle made in another tab) sends the user to `/unlock` with a note and no toast. The password typed at setup is not saved.
- `keys-unlock-autolock`: after `VITE_AUTO_LOCK_SECONDS` of no input the screen reads "Vault locked", with a banner, and unlocking goes back to the route.
- `keys-unlock-storage`: the vault key reaches no storage area.
- `keys-unlock-verifier`: when `GET /keys` says `has_verifier: false`, a successful password unlock fires one `PUT /protected/keys/verifier` without waiting for it. A failed `PUT` neither blocks nor undoes the unlock, shows the global error toast (with the server's message, or `Network Error` when the request never reached it), and the next unlock tries again. `auth.sh` reloads before that retry, so a retry in the same page is not driven. Once `has_verifier` is true no unlock sends it.
- `keys-load-failed`: when `GET /keys` fails (not 404), the screen is the shared failed-load screen (hifi L-3) on `/setup`, `/unlock`, `/recover` and every route under `KeysRequired`, shown at once, with the global toast over it for the first 5 seconds (hifi L-4).

## How to get to it (user POV)

- Sign in as a user who has finished setup. The app opens `/unlock`.
- Reload any signed-in page.
- Stop typing and clicking for `VITE_AUTO_LOCK_SECONDS` (default 900).

## Driving it with agent-browser

Proven by unit tests: `src/components/Keys/Unlock/next.test.ts` (which `next` is safe, and the unlock and recover paths), `src/contexts/useVaultKeyContext/idle.test.ts` (the idle limit and the timer) and `src/crypto/crypto.test.ts` (a wrong password fails to unwrap). Driven end to end by `journeys/auth.sh`: phase 2 (unlock), phase 3 (the verifier), phase 4 (the failed load), phase 5 (the 409) and phase 7 (idle lock).

Preconditions:

- `up.sh` printed `up:` on a fresh API database (`reset.sh`), `doctor.sh` exits 0, and A and B have no `user_keys` row.

```bash
.claude/skills/verify/scripts/journeys/auth.sh
```

It exits 0 when every check passes, and writes `auth.txt`, `auth-setup.har`, `auth-recover.har`, `a-storage-locked.json`, `a-storage-unlocked.json`, `net-fail-N.log` (one per interception), `vite-autolock.log` and `auth-a-NN-*.png`, `auth-b-NN-*.png` and `auth-L3-*.png` to the evidence folder. Handles it drives:

| Handle                                      | Value                                                                                                                                                                                                    |
| ------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Route                                       | `/unlock?next=<path>`, with no `next` for `/`                                                                                                                                                            |
| Heading (`h1`)                              | `Unlock your vault`, or `Vault locked` after an idle lock                                                                                                                                                |
| Banner (`role=status`, not `#modal-toasts`) | idle: `Locked after N minutes without activity. You're still signed in.` (`N seconds` when the limit isn't a whole minute); 409: `This account already has a vault, probably set up in another tab. ...` |
| Input                                       | `find label "Master password" fill --exact`                                                                                                                                                              |
| Buttons                                     | `Unlock`, `Forgot master password?`, `Sign out`, with `find role button click --name <n> --exact`                                                                                                        |
| Error (`role=alert`)                        | `Wrong master password.`. Any other failure is a toast in `#modal-toasts`: `Couldn't unlock your vault. Reload the page and try again.`                                                                  |
| Ready                                       | `$JS_DASHBOARD_READY` in `lib.sh`, for a `next` of `/`                                                                                                                                                   |
| Helper                                      | `scripts/unlock.sh <a\|b> [password]` types the throwaway master password through these handles. `signin.sh` runs it                                                                                     |

Steps `auth.sh` runs for unlock (phase 2, plus the end of phase 1 and phase 5):

- **After setup.** A finishes setup (phase 1) and is on the dashboard with no unlock prompt.
- **Reload.** `/unlock` shows `Unlock your vault` and A's email, with no banner and no dashboard header. `/setup` with a bundle also ends on `/unlock`.
- **Wrong password.** The alert reads `Wrong master password.`, the path stays `/unlock`, and `ab network requests --filter /protected` lists nothing after the click.
- **Right password.** The dashboard opens.
- **Storage.** `a-storage-*.json` holds `localStorage`, `sessionStorage`, every IndexedDB database with its stores' keys and values, and `document.cookie`, taken while locked and while unlocked. `scripts/crypto/needles.ts` unwraps A's bundle in node with the password and prints the vault key and the derived key as hex, base64, base64url and a byte list. The journey greps both dumps for those, the master password and A's recovery key, and for `"kty"`, `"k":` and `CryptoKey`. A planted copy of the password proves the grep matches.
- **Deep link.** `ab open /profile` lands on `/unlock?next=%2Fprofile`, and unlocking ends on `/profile`.
- **Sign-out.** Signing out and in again in one tab ends on `/unlock`.
- **409.** B reaches step 3 and types the key. A second tab (`ab tab new`) finishes setup for B. Back in tab 1, Finish setup gets a `POST /protected/keys` 409, and the app shows `Unlock your vault` with the note, an empty `#modal-toasts`, and still one `user_keys` row for B. B unlocks with the master password.

The verifier backfill and the failed-load screen are phases 3 and 4 of `auth.sh`. A has finished setup by then (which saved a verifier), and B has no bundle. It sets A's `verifier_hash` to NULL and then reloads, so the `GET /protected/keys` the unlock screen reads says `has_verifier: false` (the app caches that answer, so a NULL set after the reload makes the unlock send no `PUT`). It fails `PUT /protected/keys/verifier` with the same interception, unlocks, and checks the log shows that `PUT` was sent and aborted (the dashboard opens and the hash stays NULL), then unlocks again (one `PUT`, 204, `has_verifier: true`, a 32-byte hash) and once more (no new `PUT`). With `GET /protected/keys` failing it opens `/setup`, `/unlock`, `/recover` and `/` at 390x844, and per route checks the toast, then the screen, then the boxes, then Retry once the request works. The failure is `lib.sh`'s `net_fail_start GET /protected/keys <log>`, which runs `cdp/fail-requests.mjs` against the page over CDP: it bypasses the service worker and answers that one request with `net::ERR_CONNECTION_REFUSED`, like a stopped API, and continues every other request. `ab network route` can't do it, because the app's service worker sends each GET itself while it controls the page, so the route misses it. The API on port 9000 never stops, so a session sharing it is unaffected. `auth.sh` proves it per route: the interception log lists only `fail GET http://localhost:9000/protected/keys`, the API pid on 9000 is the one that was running, and A's own API call still gets 200. Handles for the failed-load screen:

| Handle   | Value                                                                                                                                                                              |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Screen   | `Couldn't load your keys` as the `h1` (y 64 to 96), `Retry` (y 112 to 152, full width), `Sign out` (y 788 to 828, centred). `document.body.innerText` is exactly those three lines |
| Buttons  | `find role button click --name Retry --exact`, `--name "Sign out" --exact`                                                                                                         |
| Retry    | refetches `GET /keys`. The spinner shows while it runs, then the screen or this one again with a fresh toast                                                                       |
| Sign out | the same handler as the unlock screen's, but `signout.sh` uses it only on `/setup` and `/unlock`. On `/` click `Sign out` directly                                                 |
| Toast    | `#modal-toasts` holds an `Error` tile reading `Network Error`, which fades out after 5 s                                                                                           |

`auth.sh` also compares, by computed style and not by class name, L-3's `Sign out` with the unlock screen's (size, colour, font, padding, icon) and `Retry` with Setup step 2's `Continue` (height, width, background, colour, radius, font).

Idle lock needs a short limit. It is the last phase of `auth.sh`, which restarts vite with `VITE_AUTO_LOCK_SECONDS=5` as process env (which beats `.env.local`, so the tracked file is never edited) and opens a fresh browser session. With `VERIFY_BUILD=1` the restart also rebuilds the app with that value. When it ends, even on failure, it restarts vite without the variable, unless `VERIFY_KEEP_SHORT_LOCK=1` (which `run-all.sh` sets, because `auth.sh` is its last journey). To hold the short limit for a hand drive, run `VITE_AUTO_LOCK_SECONDS=5 up.sh <feature>`. `auth.sh` refuses to go on unless vite serves a limit of 30 or less. It unlocks A on `/profile`, presses Shift at half the limit (rounded up, 3 s for 5) and checks the vault is still open at twice that, then waits up to `N + 3` seconds with no input. The idle timer counts from the last input, so the lock lands about `N` seconds after the Shift. Pass when the heading is `Vault locked`, the banner reads `Locked after 5 seconds without activity. You're still signed in.`, Clerk still has A, `next` is `/profile`, and unlocking returns to `/profile`.

## Gotchas

- `ab open <url>` is a full reload, so it locks the vault. To visit a page without locking, click through the app.
- `#modal-toasts`, the toast region, is also `role=status`. `status_text` in `lib.sh` skips it, so a hand drive that reads the banner with `find role status` must skip it too.
- `auth.sh` leaves a real bundle for A and B, so run `reset.sh` before the next run (`run-all.sh` does).
- `.env.local` is tracked. Don't edit it for a verify run: pass `VITE_*` values as process env (`VITE_AUTO_LOCK_SECONDS=5 up.sh <feature>`).
- `Forgot master password?` goes to `/recover`, keeping `next` (see `keys-recover.md`).
- The vault key is a non-extractable `CryptoKey` in React state, so no eval can read its bytes. The storage check proves the bytes aren't written anywhere. It can't prove the key isn't in memory.
