# Key unlock

After Clerk sign-in, a user with a key bundle must type the master password before any signed-in route opens. The browser unwraps the vault key and keeps it in React state only. The same unwrap yields the key verifier, which goes straight into `PUT /keys/verifier` and is never stored. A reload, a sign-out and `VITE_AUTO_LOCK_SECONDS` seconds without input all drop it, and the app returns to `/unlock`. The spec for every handle below is the hifis frames in `../../../Wiki/Personal/Projects/Vault/security-redesign-hifis.html` (from the repo root).

## Sub-features

- `keys-unlock-gate`: while the key isn't in memory, `/`, `/profile`, `/categories` and `/items/:id` redirect to `/unlock?next=<path>`. Unlocking returns to `next`. `/setup` with a bundle also ends on `/unlock`.
- `keys-unlock-password`: a wrong password shows the alert and sends nothing to the server. The right one opens the route.
- `keys-unlock-after-setup`: setup hands its new vault key to memory, so a user who just finished it isn't asked to unlock.
- `keys-unlock-409`: a `POST /keys` that returns 409 (a bundle made in another tab) sends the user to `/unlock` with a note and no toast. The password typed at setup is not saved.
- `keys-unlock-autolock`: after `VITE_AUTO_LOCK_SECONDS` of no input the screen reads "Vault locked", with a banner, and unlocking goes back to the route.
- `keys-unlock-storage`: the vault key reaches no storage area.
- `keys-unlock-verifier`: when `GET /keys` says `has_verifier: false`, a successful password unlock fires one `PUT /protected/keys/verifier` without waiting for it. A failed `PUT` neither blocks nor undoes the unlock, shows the server's message in the global toast, and the next unlock tries again. Once `has_verifier` is true no unlock sends it.
- `keys-load-failed`: when `GET /keys` fails (not 404), the screen is the shared failed-load screen (hifi L-3) on `/setup`, `/unlock`, `/recover` and every route under `KeysRequired`, shown at once, with the global toast over it for the first 5 seconds (hifi L-4).

## How to get to it (user POV)

- Sign in as a user who has finished setup. The app opens `/unlock`.
- Reload any signed-in page.
- Stop typing and clicking for `VITE_AUTO_LOCK_SECONDS` (default 900).

## Driving it with agent-browser

Preconditions:

- `up.sh` printed `up:` on a fresh API database (`down.sh`, then `up.sh`), `doctor.sh` exits 0, and A and B have no `user_keys` row.

```bash
.claude/skills/verify/scripts/journeys/keys-unlock.sh
```

It exits 0 when every check passes, and writes `keys-unlock.txt`, `a-storage-locked.json`, `a-storage-unlocked.json` and `a-NN-*.png` to the evidence folder. Handles it drives:

| Handle                 | Value                                                                                                                                                                                                    |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Route                  | `/unlock?next=<path>`, with no `next` for `/`                                                                                                                                                            |
| Heading (`h1`)         | `Unlock your vault`, or `Vault locked` after an idle lock                                                                                                                                                |
| Banner (`role=status`) | idle: `Locked after N minutes without activity. You're still signed in.` (`N seconds` when the limit isn't a whole minute); 409: `This account already has a vault, probably set up in another tab. ...` |
| Input                  | `find label "Master password" fill --exact`                                                                                                                                                              |
| Buttons                | `Unlock`, `Forgot master password?`, `Sign out`, with `find role button click --name <n> --exact`                                                                                                        |
| Error (`role=alert`)   | `Wrong master password.`. Any other failure is a toast in `#modal-toasts`: `Couldn't unlock your vault. Reload the page and try again.`                                                                  |
| Ready                  | `$JS_DASHBOARD_READY` in `lib.sh`, for a `next` of `/`                                                                                                                                                   |
| Helper                 | `scripts/unlock.sh <a\|b> [password]` types the throwaway master password through these handles. `signin.sh` runs it                                                                                     |

Steps the journey runs:

- **After setup.** A signs in, finishes setup and is on the dashboard with no unlock prompt.
- **Reload.** `/unlock` shows `Unlock your vault` and A's email, with no banner and no dashboard header.
- **Wrong password.** The alert reads `Wrong master password.`, the path stays `/unlock`, and `ab network requests --filter /protected` lists nothing after the click.
- **Right password.** The dashboard opens.
- **Storage.** `a-storage-*.json` holds `localStorage`, `sessionStorage`, every IndexedDB database with its stores' keys and values, and `document.cookie`, taken while locked and while unlocked. `scripts/crypto/needles.ts` unwraps A's bundle in node with the password and prints the vault key and the derived key as hex, base64, base64url and a byte list. The journey greps both dumps for those, the master password and A's recovery key, and for `"kty"`, `"k":` and `CryptoKey`. A planted copy of the password proves the grep matches.
- **Deep link.** `ab open /profile` lands on `/unlock?next=%2Fprofile`, and unlocking ends on `/profile`.
- **Sign-out.** Signing out and in again in one tab ends on `/unlock`.
- **409.** B reaches step 3 and types the key. A second tab (`ab tab new`) finishes setup for B. Back in tab 1, Finish setup gets a `POST /protected/keys` 409, and the app shows `Unlock your vault` with the note, an empty `#modal-toasts`, and still one `user_keys` row for B. B unlocks with the master password.

The verifier backfill and the failed-load screen run with `journeys/keys-verifier.sh`. Run it after `keys-setup.sh` on the same fresh database, because it needs A with a bundle that has a verifier and B with none. It sets A's `verifier_hash` to NULL, aborts `PUT /protected/keys/verifier` and unlocks (the dashboard opens and the hash stays NULL), then unlocks again (one `PUT`, 204, `has_verifier: true`, a 32-byte hash) and once more (no new `PUT`). With the API stopped it opens `/setup`, `/unlock`, `/recover` and `/` at 390x844, and per route checks the toast, then the screen, then the boxes, then Retry with the API back. Handles for the failed-load screen:

| Handle   | Value                                                                                                                                                                              |
| -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Screen   | `Couldn't load your keys` as the `h1` (y 64 to 96), `Retry` (y 112 to 152, full width), `Sign out` (y 788 to 828, centred). `document.body.innerText` is exactly those three lines |
| Buttons  | `find role button click --name Retry --exact`, `--name "Sign out" --exact`                                                                                                         |
| Retry    | refetches `GET /keys`. The spinner shows while it runs, then the screen or this one again with a fresh toast                                                                       |
| Sign out | the same handler as the unlock screen's, but `signout.sh` uses it only on `/setup` and `/unlock`. On `/` click `Sign out` directly                                                                                |
| Toast    | `#modal-toasts` holds `Network Error` for the first 5 s                                                                                                                            |

The journey also compares L-3's `Sign out` with the unlock screen's and `Retry` with Setup step 2's `Continue` (classes, size, colour, icon). A restarted API takes a few seconds to fetch Clerk's keys, so it warms the API with one call before it presses Retry. Without that a 401 from `GET /keys` also shows the failed-load screen.

Idle lock needs a short limit, which is a second run:

```bash
echo 'VITE_AUTO_LOCK_SECONDS=5' >> .env.local   # the file ends without a newline, so add one first if needed
# restart vite (down.sh then up.sh, then keys-unlock.sh for A's bundle), or restart only vite
.claude/skills/verify/scripts/journeys/keys-autolock.sh
git checkout .env.local
```

`keys-autolock.sh` refuses unless vite serves a limit of 30 or less. It unlocks A on `/profile`, presses Shift at half the limit and checks the vault is still open after the full limit, then waits `N + 1` seconds with no input. Pass when the heading is `Vault locked`, the banner reads `Locked after 5 seconds without activity. You're still signed in.`, Clerk still has A, `next` is `/profile`, and unlocking returns to `/profile`.

## Gotchas

- `ab open <url>` is a full reload, so it locks the vault. To visit a page without locking, click through the app.
- `signout.sh` clicks the footer profile icon, which isn't found on `/categories`. It works from the dashboard, `/profile`, `/setup` and `/unlock`.
- `keys-unlock.sh` leaves a real bundle for A and B, so run `keys-setup.sh` and `keys-unlock.sh` on separate fresh databases.
- `.env.local` is tracked and has no trailing newline. Add `VITE_AUTO_LOCK_SECONDS` on a new line and restore the file with `git checkout .env.local`. Never commit it.
- `Forgot master password?` goes to `/recover`, keeping `next` (see `keys-recover.md`).
- The vault key is a non-extractable `CryptoKey` in React state, so no eval can read its bytes. The storage check proves the bytes aren't written anywhere. It can't prove the key isn't in memory.
