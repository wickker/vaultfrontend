# Vault Frontend verification map

This directory is the maintained source for verifying what a user of the Vault PWA can do and see. Read this index before you drive the app, then use the matching feature file as the recipe.

## Baseline preconditions

- `up.sh` has printed `up: app=http://localhost:5173 ...` and `doctor.sh` exits 0.
- The vault API runs against the throwaway `vault-verify-pg` database, which starts empty on each vault `up.sh`. `scripts/reset.sh` puts it back to that state for both test users without restarting anything, and `scripts/run-all.sh` runs it before `smoke` and `auth`. `pwa-update` needs no database. `../coverage.md` says where each of the old eleven journeys' checks lives now. A reused API may hold rows from other runs, so name what you create uniquely (`fe-verify-<epoch>`) and assert on that name.
- Test users: A is `vault-verify-a+clerk_test@example.com`, B is `vault-verify-b+clerk_test@example.com`. The verification code is always `424242`.
- The browser starts signed out on `/`.
- A user with no key bundle lands on `/setup` after sign-in, and one with a bundle lands on `/unlock`. `scripts/signin.sh` finishes setup or unlocks through the real screens, unless it gets `--no-setup`.

## Driving conventions

- Run browser actions through `agent-browser --session vaultfe-verify` (the `ab` function in `scripts/lib.sh`).
- Sign in and out only through `scripts/signin.sh` and `scripts/signout.sh`, which use the real Clerk form and the Profile page's Logout.
- Open modals by clicking. They are routes that need router state, so a direct URL does not open them.
- Use the handles in SKILL.md's Drive table. When one stops matching, run `ab snapshot -i -c` and update the table in the same change.

## Proof and skip reporting

- Screenshot before and after each action into the evidence folder.
- For a mutation, show the network line (`ab network requests --filter /protected/...`), the DB row, and a read-back after reload or as the other user.
- Report an entry point you could not reach with the command you tried and the precondition that was missing. Don't report it as verified through another path.

## Feature entry contract

Each feature file starts with an H1 and one paragraph on the user-visible behavior, then four H2s in this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with agent-browser`, `Gotchas`.

## Features

- [Sign in and sign out](./auth.md): Clerk email-code sign-in, Logout from Profile, auth-only routes. No unit test covers Clerk sign-in. Driven by `journeys/auth.sh` and `journeys/smoke.sh`.
- [Cross-user isolation](./cross-user-isolation.md): one user never sees another user's items, including across a sign-out and sign-in in one tab. Unit tests in `rows.test.ts` and `defaultCategory.test.ts`. Driven by `journeys/smoke.sh`.
- [Items](./items.md): dashboard list, add, edit, delete, search, sort, category filter. Unit tests in `items.test.ts` and `rows.test.ts`. Driven by `journeys/smoke.sh`.
- [Records](./records.md): an item's secrets: add, show or hide, copy, edit, delete, generate password. Unit tests in `rows.test.ts`. Driven by `journeys/smoke.sh`.
- [Record types](./record-types.md): name your own types from the record form's Type list. Unit tests in `recordTypeName.test.ts` and `rows.test.ts`. Driven by `journeys/smoke.sh`.
- [Categories](./categories.md): list, add, edit and delete categories from Profile. Every user owns a real "Default", created on the first signed-in route after setup. Unit tests in `defaultCategory.test.ts`. Driven by `journeys/smoke.sh`.
- [Key setup](./keys-setup.md): a new user sets a master password and confirms a recovery key before the dashboard opens. Unit tests in `strength.test.ts` and `confirm.test.ts`. Driven by `journeys/auth.sh`.
- [Key unlock](./keys-unlock.md): after sign-in the master password unlocks the vault, and the key lives in memory only. Reload, sign-out and idle time lock it again. Unit tests in `next.test.ts`, `idle.test.ts` and `crypto.test.ts`. Driven by `journeys/auth.sh`.
- [Key recovery](./keys-recover.md): a user who forgot the master password enters the recovery key at `/recover` and sets a new one, with a new salt and no re-encryption. Unit tests in `recoveryKey.test.ts`. Driven by `journeys/auth.sh`.
- [Vault key module](./crypto.md): bundle creation and unwrap, field encryption, the wire check against `POST /keys` and unwrap timing under CPU throttling. Unit tests in `crypto.test.ts`, the wire check in `journeys/auth.sh`, timing by hand with `scripts/crypto/perf.mjs`.
- [PWA update](./pwa-update.md): an open or resumed PWA checks for a new release hourly and on resume, and skips the check while an input holds text. Unit tests in `pwaUpdate.test.ts`. Driven by `journeys/pwa-update.sh`.
