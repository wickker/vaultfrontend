# Key setup

A signed-in user with no key bundle can't reach the dashboard. Every signed-in route sends them to `/setup`, where they pick a master password, save a recovery key, type the key back, and only then reach the dashboard. The browser builds the bundle and sends it with one `POST /protected/keys`, which carries the key verifier (HKDF of the vault key, base64), so `GET /keys` then reports `has_verifier: true`. The spec for every handle below is the hifis frames in `../../../Wiki/Personal/Projects/Vault/security-redesign-hifis.html` (from the repo root).

## Sub-features

- `keys-setup-gate`: while `GET /keys` is 404, `/`, `/profile`, `/categories` and `/items/:id` redirect to `/setup`. With a bundle, `/setup` redirects to `/`, which goes on to `/unlock` while the vault is locked.
- `keys-setup-password`: step 1 of 3. Continue needs a zxcvbn-ts score of 3 or more and two matching fields. An accepted password shows `Strong password.` as `role=status`. Steps 1 and 3 are forms, so Enter submits them. Step 2 is not.
- `keys-setup-recovery-key`: step 2 of 3. Shows the key once, with Copy and Download .txt.
- `keys-setup-confirm`: step 3 of 3. The retype must match, then `POST /protected/keys` returns 201 and the app goes to `/`.
- `keys-setup-load-failed`: when `GET /keys` fails (not 404), `/setup` shows the failed-load screen instead of the spinner (hifi L-3): `h1` `Couldn't load your keys`, buttons `Retry` and `Sign out`, nothing else. Retry refetches. The full handle table is in `keys-unlock.md`.

## How to get to it (user POV)

- Sign up or sign in as a user with no key bundle. The app opens `/setup`.
- Sign out from the top right of any setup step.

## Driving it with agent-browser

Proven by unit tests: `src/components/Keys/Setup/strength.test.ts` (which passwords score 3 or more), `src/components/Keys/Setup/confirm.test.ts` (the retype rule) and `src/crypto/crypto.test.ts` (the bundle's shape, the verifier and the recovery key's format). Driven end to end by `journeys/auth.sh`: phase 1 (the setup screens), the start of phase 2, phase 4 (the failed load on `/setup`) and phase 5 (the 409 from a second tab).

Preconditions:

- `up.sh` printed `up:` on a fresh API database (`reset.sh`), `doctor.sh` exits 0, and A and B have no `user_keys` row (`auth.sh` refuses to start otherwise).

```bash
.claude/skills/verify/scripts/journeys/auth.sh
```

It exits 0 when every check passes, and writes `auth.txt`, `auth-setup.har` and `auth-a-NN-*.png` to the evidence folder. Handles it drives:

| Handle                  | Value                                                                                                                                                                                                        |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Route                   | `/setup`                                                                                                                                                                                                     |
| Heading (`h1`)          | `Create a master password`, `Save your recovery key`, `Confirm your recovery key`                                                                                                                            |
| Step text               | `Step N of 3`                                                                                                                                                                                                |
| Inputs                  | `find label "Master password" fill`, `"Confirm master password"`, `"Recovery key"`, all with `--exact`                                                                                                       |
| Strength                | `[role=meter][aria-label="Password strength"]`, `aria-valuenow` 0 to 4                                                                                                                                       |
| Recovery key            | `[data-testid=recovery-key]`, 26 characters in groups of 4 joined by `-`                                                                                                                                     |
| Checkbox                | `find label "I've saved my recovery key" check --exact`                                                                                                                                                      |
| Buttons                 | `Continue`, `Copy`, `Download .txt`, `Back` (the round chevron on step 3, named by its aria-label), `Finish setup`, `Sign out`, with `find role button click --name <n> --exact`                             |
| Alerts (`[role=alert]`) | `Too weak. Add more words or characters.`, `Passwords don't match.`, `That doesn't match. Go back to see the key again.`. A failed save is a toast in `#modal-toasts`: `Couldn't save your keys. Try again.` |

Steps `auth.sh` runs for setup:

- **Unreachable.** Signed in as A with `signin.sh a --no-setup`, it opens `/`, `/profile` and `/categories`. Each ends on `/setup`.
- **Weak.** `password1` gives a meter below 3, the "Too weak" alert, and a disabled Continue.
- **Mismatch.** A strong password with a different confirmation gives the "Passwords don't match." alert and a disabled Continue.
- **Key shown.** Continue on step 2 stays disabled until the box is ticked.
- **Wrong retype.** Changing the first character gives the "That doesn't match" alert, no `POST /protected/keys`, and no `user_keys` row.
- **Finish.** After Back (same key), the key typed in lowercase without dashes opens the dashboard with no unlock prompt. `user_keys` has one row for A (version 1, 16-byte salt, two 60-byte copies), a reload shows `/unlock`, `/setup` ends on `/unlock`, and `unlock.sh` opens the dashboard.
- **No leak.** A HAR taken from before the first password is typed holds exactly one `POST /protected/keys`, whose body has only the bundle fields and `verifier`. `verifier` matches `^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$`, `GET /keys` reports `has_verifier: true` with no hash field, and the DB's `verifier_hash` is the SHA-256 of the value sent. It contains neither the master password nor the recovery key in raw, dashless, lowercase or lowercase-dashless form, nor the wrong retype or `password1`.

To finish setup for any journey that needs a user on the dashboard, run `scripts/signin.sh <a|b>`. It runs `scripts/setup.sh` when the user lands on `/setup` and `scripts/unlock.sh` when the user lands on `/unlock`. `setup.sh` types a throwaway master password (`VERIFY_THROWAWAY_MASTER_PASSWORD` in `lib.sh`) and saves the recovery key to `.verify/state/recovery-<user>.txt`.

## Gotchas

- A second run needs a fresh database, because A and B keep their bundles. `reset.sh` deletes both test users' rows in a second, without restarting the API, Postgres or vite.
- Setup puts the new vault key in memory, so the user reaches the dashboard without unlocking. A reload locks it (see `keys-unlock.md`), which `auth.sh`'s reload and `/setup` steps unlock through.
- A 409 from `POST /keys` (a bundle made in another tab) sends the user to `/unlock` with a note. `auth.sh` drives it (`keys-unlock.md`).
- If `GET /keys` fails (not 404), `/setup` shows the global error toast, then the failed-load screen with Retry and Sign out (`keys-unlock.md`). `doctor.sh` tells you whether the API is up.
- `Copy` and `Download .txt` aren't driven. Their effects are the clipboard and a file download.
