# Vault Frontend verification map

This directory is the maintained source for verifying what a user of the Vault PWA can do and see. Read this index before you drive the app, then use the matching feature file as the recipe.

## Baseline preconditions

- `up.sh` has printed `up: app=http://localhost:5173 ...` and `doctor.sh` exits 0.
- The vault API runs against the throwaway `vault-verify-pg` database, which starts empty on each vault `up.sh`. A reused API may already hold rows from other runs, so name what you create uniquely (`fe-verify-<epoch>`) and assert on that name.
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

- [Sign in and sign out](./auth.md): Clerk email-code sign-in, Logout from Profile, auth-only routes.
- [Cross-user isolation](./cross-user-isolation.md): one user never sees another user's items, including across a sign-out and sign-in in one tab. Proven by `journeys/cross-user.sh`.
- [Items](./items.md): dashboard list, add, edit, delete, search, sort, category filter.
- [Records](./records.md): an item's secrets: add, show or hide, copy, edit, delete, generate password.
- [Categories](./categories.md): list, add, edit and delete categories from Profile. Every user owns a real "Default", created at setup. Proven by `journeys/default-category.sh`.
- [Key setup](./keys-setup.md): a new user sets a master password and confirms a recovery key before the dashboard opens. Proven by `journeys/keys-setup.sh`.
- [Key unlock](./keys-unlock.md): after sign-in the master password unlocks the vault, and the key lives in memory only. Reload, sign-out and idle time lock it again. Proven by `journeys/keys-unlock.sh` and `journeys/keys-autolock.sh`.
- [Key recovery](./keys-recover.md): a user who forgot the master password enters the recovery key at `/recover` and sets a new one, with a new salt and no re-encryption. Proven by `journeys/keys-recover.sh`.
- [Migration](./migration.md): after unlock the browser re-encrypts the user's version 1 rows as version 2, one row at a time, and can resume. Proven by `journeys/migration.sh`.
- [Vault key module](./crypto.md): bundle creation and unwrap, field encryption, wire check against `POST /keys`, and unwrap timing under CPU throttling. Proven by `journeys/crypto.sh`.
- [PWA update](./pwa-update.md): an open or resumed PWA checks for a new release hourly and on resume, and applies it only when no typed input would be lost. Proven by `journeys/pwa-update.sh`.
