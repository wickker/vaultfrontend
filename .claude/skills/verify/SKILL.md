---
name: verify
description: Drive the Vault React PWA in a real browser (agent-browser) against the local Vault API from ../vault's verify skill, signed in as the two Clerk test users through the real sign-in form, and capture screenshots, network and DB evidence. Use it to prove a frontend change works in the running app before you call it done or open a PR, and for anything touching sign-in, sign-out, the dashboard, items, records or categories, or what one user can see of another's data.
---

# Verify Vault Frontend

Vault Frontend is a React SPA served by vite on `http://localhost:5173`. It calls the Go API at `http://localhost:9000/protected/...` with a Clerk session JWT. The API only accepts tokens whose `azp` is `http://localhost:5173`, so the app must run on exactly that port.

The scripts in `.claude/skills/verify/scripts/` start three things and drive them:

- The API and its throwaway Postgres, through the vault repo's own verify skill (`../vault/.claude/skills/verify/scripts/`). Read that skill's SKILL.md for the API side.
- vite on 5173, from this checkout, with `.env.local` (points at `localhost:9000`, Clerk `pk_test_` key).
- An `agent-browser` session named `vaultfe-verify`, fresh on each `up.sh`, so no Clerk cookie or service worker survives from earlier runs.

Run every script from any directory. They are bash; call them by path, do not `source` them from zsh.

## Isolation

One instance at a time. Port 5173 is fixed by the API's allowed origin, and port 9000 is fixed in the API's `main.go`.

- If something this skill did not start holds 5173 (often the owner's `yarn dev`), `up.sh` stops. Do not kill it. Ask the owner.
- The vault API instance is shared with any session using vault's verify skill. Its state lives in `../vault/.verify/state/`, and a `down.sh` from either repo stops whatever pid is recorded there. Before you start, check for other Claude sessions working on vault (`ListAgents`) and tell them you are using port 9000. If the API dies mid-run (the browser shows a `Network Error` toast, or a save hangs), run `doctor.sh` before you blame the frontend.
- `up.sh` reuses a vault instance that passes vault's doctor, and records that it did not start it. Then `down.sh` leaves it running.

## Launch

```bash
.claude/skills/verify/scripts/up.sh <feature>
```

`<feature>` names what you are verifying, such as `keys-unlock`. `up.sh` refuses to start without it.

Steps, in order:

1. Refuses unless `.env.local` has `VITE_BE_BASE_URL=http://localhost:9000` and a `pk_test_` Clerk key, `agent-browser` is installed, and `../vault`'s verify skill exists.
2. Refuses if 5173 is held by a process it did not start.
3. Reuses a healthy vault API, or runs vault's `up.sh` (fresh Postgres, schema, `go build`, Clerk test users).
4. Starts `node_modules/.bin/vite --port 5173 --strictPort` and waits for `ready in` plus a page that loads `/@vite/client`.
5. Opens a fresh browser session on `/` and waits for the Clerk sign-in form (`input[name=identifier]`).

Ready when it prints `up: app=http://localhost:5173 api=http://localhost:9000 browser-session=vaultfe-verify vite-pid=... vault-owned=yes|no evidence=<dir>`. A cold run takes about 15 seconds.

Vite hot-reloads source changes, so you don't need to restart after editing `src/`. Restart (`down.sh` then `up.sh`) after changing `.env.local`, `vite.config.ts` or dependencies.

## Doctor

```bash
.claude/skills/verify/scripts/doctor.sh
```

Read-only. Checks that the vite pid is alive and owns 5173, the page serves the vite client, `.env.local` points at the local API with a dev key, and the browser session is on the app. Then it runs vault's own doctor: API pid and port, Postgres and schema, fresh binary, Clerk users, and a good token getting 200. Drive only when it exits 0.

## Drive

`agent-browser --session vaultfe-verify <command>` is the harness. `lib.sh` wraps it as `ab`. `agent-browser snapshot -i -c` shows the interactive tree with refs when a selector below stops matching.

Sign in and out, as a user does:

```bash
S=.claude/skills/verify/scripts
$S/signin.sh a      # or b; add --no-setup to stop at /setup or /unlock
$S/unlock.sh a      # only when you stopped there, or after a reload or idle lock
$S/signout.sh
```

`signin.sh` types `vault-verify-<a|b>+clerk_test@example.com` into the Clerk form, presses `Continue`, and types the fixed test code `424242`. It returns when `window.Clerk.user` has that email. A user with no key bundle then lands on `/setup`, and `signin.sh` runs `setup.sh`, which finishes the setup screens with a throwaway master password and saves the recovery key to `.verify/state/recovery-<user>.txt`, so the user ends on the dashboard. A user with a bundle lands on `/unlock`, and `signin.sh` runs `unlock.sh`, which types the same throwaway master password into the real screen. `signout.sh` clicks that screen's `Sign out` when it is on `/setup` or `/unlock`. Clerk sends no real email for `+clerk_test` addresses. It only reloads the page if the browser isn't on the app, so switching users after `signout.sh` happens inside one SPA lifetime, the same way a user switches accounts. `signout.sh` clicks the footer profile icon, then `Logout`, and waits for the sign-in form.

Handles that work today (icon buttons have no test ids, and only the key screens' Back button has an ARIA label):

| Target                        | Handle                                                                                                                                 |
| ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| Sign-in email field           | `input[name=identifier]`, then `find role button click --name Continue --exact` (plain `Continue` also matches "Continue with Google") |
| Verification code             | `find label "Enter verification code" click`, then `keyboard type 424242`                                                              |
| Setup screens                 | handles in `features/keys-setup.md` (labels, roles, `data-testid=recovery-key`)                                                        |
| Unlock screen                 | handles in `features/keys-unlock.md` (label `Master password`, button `Unlock`, `[role=alert]`, `[role=status]`)                       |
| Failed-load screen            | handles in `features/keys-unlock.md` (h1 `Couldn't load your keys`, buttons `Retry` and `Sign out`)                                    |
| Recover screens               | handles in `features/keys-recover.md` (labels `Recovery key`, `New master password`, buttons `Continue`, `Save and unlock`)            |
| Dashboard ready               | `h1` reads `Vault`, no `.animate-spin`, path `/` (`$JS_DASHBOARD_READY` in `lib.sh`)                                                   |
| Add item (+) on dashboard     | `button.rounded-full` (only one on the dashboard)                                                                                      |
| Item modal name field / save  | `form input`, `find role button click --name Save --exact`                                                                             |
| Footer profile icon           | `div.grid > div:last-child > button:last-child`                                                                                        |
| Logout                        | `find role button click --name Logout`                                                                                                 |
| Back (round chevron, no text) | key screens only: `find role button click --name Back --exact`, from `aria-label`. Elsewhere (`/categories`, `/items/<id>`) it has no label: use `button.rounded-full` |
| Item tile                     | the item's name as text; clicking it goes to `/items/<base64 id>`                                                                      |

Modals are routes that need `location.state`. Opening `/modal` by URL does nothing useful, so always open them by clicking.

The journey runs the full cross-user proof and exits 0 when every check passes:

```bash
.claude/skills/verify/scripts/journeys/cross-user.sh
```

The setup screens run with `journeys/keys-setup.sh` (see `features/keys-setup.md`). It needs a fresh API database, as does `journeys/crypto.sh`, so run each after `down.sh` and `up.sh`.

The verifier backfill and the failed-load screen run with `journeys/keys-verifier.sh` (see `features/keys-unlock.md`), after `keys-setup.sh` on the same fresh database. It stops and restarts the API process (not Postgres) to fail `GET /keys`.

The unlock screen runs with `journeys/keys-unlock.sh`, and idle lock with `journeys/keys-autolock.sh` (see `features/keys-unlock.md`). The first needs a fresh API database. The second needs `VITE_AUTO_LOCK_SECONDS=5` in `.env.local` and a vite restart, and an A who has a bundle.

The records journey (`journeys/records.sh`, see `features/items.md`, `records.md` and `categories.md`) needs a fresh API database too. It creates, edits and searches as A, inserts version 1 rows with `psql` before A's setup (the API answers 409 to every version 1 write, with or without a key bundle, so `api.sh` can't seed them), forces a failed second step of a create, and checks the HAR, console and storage for plaintext. Perf: `scripts/perf/dashboard.sh <label> <tiles>` times dashboard open to first tile at 4x CPU throttle, `scripts/perf/decrypt.mjs <cdp-port>` times opening 200 items alone, and `scripts/records/seed-v2.ts` (`npx vite-node`) moves a user's items to version 2.

The Default category runs with `journeys/default-category.sh` (see `features/categories.md`). It needs a fresh API database. A and B each finish setup, save an item to their own real "Default", and the journey checks the DB rows, a reload and unlock, and that every item request carries a category the sender owns. A journey that clicks `+` waits for `$JS_DASHBOARD_READY`, which includes the button being enabled, because a new user's "Default" is created just after the dashboard first renders.

Recovery for a user who still has version 1 rows runs with `journeys/keys-recover-v1.sh` (see `features/keys-recover.md`). It needs a fresh API database. It inserts 13 version 1 rows for A with `psql`, reloads partway through `/migrate`, recovers from `/unlock`, and checks the run finishes.

The recover screen runs with `journeys/keys-recover.sh` (see `features/keys-recover.md`). It needs a fresh API database. A finishes setup and saves an item and a record, then recovers with the saved recovery key from the unlock screen. The journey checks the refusals, the one `PUT`, the DB's new salt and unchanged recovery copy and rows, decryption with the new password and the old recovery key, the old password failing, and the HAR, console and storage for secrets.

The migration runs with `journeys/migration.sh [clean|resume|lock]` (see `features/migration.md`). It needs a fresh API database. It seeds version 1 rows for A (`clean`) or B (`resume`) with `psql` before setup (the API refuses every version 1 write), finishes setup with `setup.sh <user> --no-wait`, and watches `/migrate`. `resume` reloads partway, forces one record's local compare to fail, then retries it at the next unlock. `lock` needs `VITE_AUTO_LOCK_SECONDS=5` in `.env.local` and a vite restart, runs on A alone, and checks that the idle lock stops the writes. `scripts/migration/check-rows.ts` (`vite-node`) opens every row with the vault key from the saved recovery key and compares it with the seed. A user with version 1 rows reaches the dashboard only after `/migrate`, so `setup.sh` and `unlock.sh` wait longer for it.

The PWA update runs with `journeys/pwa-update.sh` (see `features/pwa-update.md`). It needs no API and no sign-in, and uses its own browser session `vaultfe-pwa` and a free port, so it runs beside or without `up.sh`. It builds main's `c0eff9f` (from `git archive`) and then v1, v2 and v3 of this branch, each with a marker, into one scratch dir and serves it with `vite preview` through `scripts/pwa/preview.config.mjs`, which logs requests to the evidence folder.

The crypto module's wire check and timing run with `journeys/crypto.sh` (see `features/crypto.md`). It needs a fresh API database.

To call the API directly as a test user, or read the DB, use vault's helpers:

```bash
../vault/.claude/skills/verify/scripts/api.sh a good GET '/items?order_by=name_asc'
docker exec vault-verify-pg psql -U vault -d vault -c 'select id, name, clerk_user_id, deleted_at from items'
```

## Evidence

Each run writes to `.verify/evidence/<YYYY-MM-DD_HHMM>_<branch>_<feature>/` in this repo (gitignored; `down.sh` keeps it). The branch names the PR, and `<feature>` is the argument to `up.sh`. A journey run without `up.sh` uses its own name as `<feature>`:

- `vite.log` is the dev server's output.
- `<journey>.txt` holds every step, the browser's network lines for `/protected/items`, the DB row, and the API cross-check.
- `*.png` are screenshots named `<user>-<nn>-<state>.png`. A `b-LEAK-frame-*.png` only appears when another user's data rendered.
- The API's own `server.log` and `calls.log` are in vault's evidence folder, which `up.sh` prints.

Proof rules:

- Drive the UI the way a user does: the Clerk form, clicks, typing. Don't call `window.Clerk` methods to sign in, set React state, or open modals by URL. Reading `window.Clerk.user` to confirm who is signed in is fine.
- Capture the action and the result: a screenshot before and after, plus the network line showing the request and its status.
- Check side effects outside the browser: the DB row and its `clerk_user_id`, and the owner's own API read.
- A reload or a second user's view is the read-back. Text still on screen from the cache is not proof that the data persisted.
- In a PR, quote lines from the evidence files.

## Cleanup

```bash
.claude/skills/verify/scripts/down.sh
```

Closes the `vaultfe-verify` browser session and stops the vite pid that `up.sh` recorded. Runs vault's `down.sh` only if this run started the API. Deletes `.verify/state/` and prints the evidence path it kept. It never kills by process name. Data created in the throwaway DB goes away with the container. The Clerk test users stay for the next run.

## Feature map

`features/README.md` indexes the user-facing features. Each file gives the steps and the end state that proves the feature works. When you change a feature, drive its file. When you add one, add a file.

## Known baseline

Keep this section true. These results are from `sec/pr18-verify-sync` (on `sec/pr17-pwa-update`, the top of the frontend stack), with vault on `sec/pr18-verify-sync` (on `sec/pr14-default-category`), on 2026-12-04. The results marked 2026-12-08 were re-run on `feat/key-verifier-and-retry` (PR 19b) with vault at `70dc498`. Each journey ran on a fresh API database unless noted:

- `journeys/keys-setup.sh` passes. `/`, `/profile` and `/categories` land on `/setup` before setup. `password1` and a mismatched confirmation are refused, a wrong recovery key retype is refused with no `POST`, and the lowercase dashless retype opens the dashboard with no unlock prompt. A reload and `/setup` both end on `/unlock`, and `unlock.sh` opens the dashboard. `user_keys` holds A's row (version 1, 16-byte salt, two 60-byte copies). The HAR holds one `POST /protected/keys`, and no password or recovery key in any of five forms, including through the unlock.
- `journeys/keys-unlock.sh` passes. A wrong password shows "Wrong master password." with no request to `/protected`. The right one opens the dashboard. `localStorage` (only Clerk's `__clerk_environment`), `sessionStorage` (empty), IndexedDB (no databases) and cookies (Clerk's only) hold no vault key, derived key, password or recovery key, locked or unlocked. `/profile` returns to `/profile` after unlock. Sign-out then sign-in ends on `/unlock`. B's 409 from a second tab ends on `/unlock` with the note and no toast.
- `journeys/keys-autolock.sh` passes with `VITE_AUTO_LOCK_SECONDS=5` in `.env.local`, run on that database after `keys-unlock.sh`. A key press at 3 s keeps the vault open at 6 s, and 6 s idle shows "Vault locked" with "Locked after 5 seconds without activity. You're still signed in." Unlocking returns to `/profile`.
- `journeys/cross-user.sh` passes. A and B finish setup or unlock through the real screens, and A unlocks after each reload. A saves an item to the preselected "Default", and its category row is A's own, `enc_version` 2, name sealed. A's item shows on A's dashboard and survives a reload. A's one row is A's, `enc_version` 2, with no plaintext name in the DB or in A's API listing. After Logout and B's sign-in in the same tab, none of the frames sampled (23 on 2026-12-08) showed it, B's dashboard reads "No items yet!", and B's API listing is `[]`.
- Clerk's sign-in sometimes stalls at "You need to send a verification code before attempting to verify." after a vite restart in the same browser session. Reload the page (`ab open $APP/`) and rerun.
- `journeys/records.sh` passes on a fresh database (head of `sec/pr12-records`). Every browser POST and PUT of a category, item or record has `enc_version` 2 and no plaintext, and the rows hold ciphertext. A create is a POST then a PUT. Reload plus unlock shows the plaintext, and search, sort and the category filter send no `/protected/items` request. Version 1 rows inserted with `psql` are version 2 after setup (migrated), display, and open in the modals with their stored values. With `PUT /protected/items/*` aborted, a create shows the "Not fully saved" toast and a "Couldn't decrypt" tile, and saving it again fixes it. The HAR, console and storage hold none of the 11 needles.
- `journeys/default-category.sh` passes. After setup A has one live category, version 2, `#F4C578`, name ciphertext, and an item saved to it is A's with `enc_version` 2. Two reloads and unlocks leave one category, the filter and the Categories page list "Default" once, and A's item requests carry only A's category id (1). B on the same tab gets its own (id 2), B's item requests carry only 2, and A's rows are unchanged.
- `journeys/migration.sh` passes (`clean` on A, `resume` on B, one fresh database). A's 15 version 1 rows (including a version 1 "Default" that `v5.sql` made) all end `enc_version` 2 with no row added or removed, the status total falls to 0, the dashboard and item pages show the seeded names and values, and `check-rows.ts` opens every row with the vault key to the seeded name and value. The HAR holds one `PUT` per row, no `POST`, and no seeded token in any write body, console, storage or URL. B reloads partway (4 rows version 2, 28 left), the next unlock finishes the rest, a record whose local compare is forced to fail is listed in `skipped-rows` and left version 1 and unchanged with no `PUT` sent, and the unlock after that upgrades it. No row was written twice. `lock` (A, 26 rows, `VITE_AUTO_LOCK_SECONDS=5`, separate fresh database): the idle lock came with 9 rows version 2, the count rose by one in-flight write (9 to 10) and then held for 24 s with the screen on "Vault locked", and after unlocking the run finished at status 0 with every value byte-identical and 26 distinct `PUT`s.
- `journeys/keys-recover.sh` passes. A finishes setup, saves an item and a Username record, and signs in again. `/profile` lands on `/unlock?next=%2Fprofile`, and `Forgot master password?` opens `/recover`. `K7QF-2M9X` and `0000-0000-0000-0000-0000-00` show "That recovery key doesn't open this vault." with no `/protected` request. The right key opens step 2 (no status until the new password is accepted, then "Strong password."), `password1` and a mistyped confirmation are refused, and a strong matching password sends one `PUT /protected/keys/password` (200) and lands on `/profile`. `kdf_salt` and `wrapped_key_password` change, `wrapped_key_recovery` and the row digest don't, and `check-rows.ts` opens every row with the new password and with the old recovery key. After a reload the old password shows "Wrong master password." and the new one unlocks. The HAR, console and storage hold none of the 7 needles. The `keys-recover-v1.sh` journey below covers a user with version 1 rows left.
- `journeys/keys-recover-v1.sh` passes. A has 13 version 1 rows (1 category, 3 items, 9 records) and no bundle. After setup the tab reloads on `/migrate` with 2 rows version 2 and 11 left, and A lands on `/unlock`. `Forgot master password?`, the saved recovery key and a strong new password send one `PUT /protected/keys/password` (200). `kdf_salt` and `wrapped_key_password` change and `wrapped_key_recovery` doesn't. A goes back to `/migrate`, and the run ends on the dashboard with 0 version 1 rows and 13 version 2 rows, and `/migration/status` reads total 0. `check-rows.ts` opens every row with the new password and with the old recovery key. The old password shows "Wrong master password.", and the HAR, console and storage hold none of the 5 needles.
- `journeys/crypto.sh` ran and its medians were 18 ms unthrottled and 73 ms at 4x CPU, under the 3000 ms limit.
- `journeys/pwa-update.sh` passes. (a) A client built from main (`c0eff9f`) reaches this branch's build on one plain reload. (b) With text in the email field and a 5 s check, 16 s of timer ticks and a hide and show send no `GET /sw.js`, the page, its sentinel and its text stay, and v2 is not found. With the field empty a hide and show finds v2 and reloads into it. (c) A tab B that loads v3 reloads tab A and its typed text is lost. Main does the same, so it is recorded, not blocked. Hide and show are simulated through `visibilityState` and `visibilitychange`.
- 2026-12-08, PR 19b: `journeys/keys-setup.sh` now also checks that the `POST /protected/keys` body has `verifier` (matching `^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$`), that `GET /keys` reports `has_verifier: true` with no hash field, and that `verifier_hash` is the SHA-256 of the value sent. `journeys/keys-recover.sh` checks the `PUT /protected/keys/password` body is `kdf_params,kdf_salt,verifier,wrapped_key_password` and `verifier_hash` is unchanged. `journeys/crypto.sh` sends the verifier and reads `has_verifier: true` back. `journeys/keys-verifier.sh` passes: a bundle with `verifier_hash` NULL gets one `PUT /protected/keys/verifier` (204) at the next password unlock, an aborted `PUT` still lets the unlock open the dashboard and leaves the hash NULL, a later unlock sends nothing. With the API stopped, `/setup`, `/unlock`, `/recover` and `/` each show the toast and then `Couldn't load your keys` with h1 y 64-96, Retry y 112-152 and Sign out y 788-828 at 390x844. Retry with the API still down shows it again, and with the API back loads the screen. Sign out signs out. L-3's Sign out matches the unlock screen's, and Retry matches Setup step 2's Continue. Also passing on 2026-12-08: `cross-user`, `records`, `default-category`, `migration` (`clean`, `resume`, `lock`), `keys-recover`, `keys-recover-v1`, `keys-unlock`, `keys-autolock`, `crypto`, `pwa-update`. `check-rows.ts`, `seed-v2.ts` and `wire.ts` read `vaultKey` from the unwrap result.
- 2026-12-08, end of the security redesign (frontend `3056b0d`, vault `ee2691b`, whose code equals vault main): every journey above passes again on a fresh database each, `keys-unlock` and `keys-autolock` with `VITE_AUTO_LOCK_SECONDS=5`, `migration` as `clean`, `resume` (one database each) and `lock`. Before this sync `records`, `migration` and `keys-recover-v1` failed at their seed step, because they seeded version 1 rows through `api.sh` and the API now answers 409 to every version 1 write. They insert those rows with `psql` now, as vault's own migration journey does.
- Items, records and categories delete, and the other-user view of records, have not been re-driven.
