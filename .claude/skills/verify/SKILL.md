---
name: verify
description: Drive the Vault React PWA in a real browser (agent-browser) against the local Vault API from ../vault's verify skill, signed in as the two Clerk test users through the real sign-in form, and capture screenshots, network and DB evidence. Use it to prove a frontend change works in the running app before you call it done or open a PR, and for anything touching sign-in, sign-out, the dashboard, items, records or categories, or what one user can see of another's data.
---

# Verify Vault Frontend

Vault Frontend is a React SPA served by vite on `http://localhost:5173`. It calls the Go API at `http://localhost:9000/protected/...` with a Clerk session JWT. The API only accepts tokens whose `azp` is `http://localhost:5173`, so the app must run on exactly that port.

The scripts in `.claude/skills/verify/scripts/` start three things and drive them:

- The API and its throwaway Postgres, through the vault repo's own verify skill (`../vault/.claude/skills/verify/scripts/`). Read that skill's SKILL.md for the API side.
- vite on 5173, from this checkout, with `.env.local` (points at `localhost:9000`, Clerk `pk_test_` key). A `VITE_*` value a run needs is passed as process env, which beats `.env.local`, so no script edits that tracked file.
- An `agent-browser` session named `vaultfe-verify`, fresh on each `up.sh`, with reduced motion on at 390x844, so no Clerk cookie or service worker survives from earlier runs.

Run every script from any directory. They are bash; call them by path, do not `source` them from zsh.

## Isolation

One instance at a time. Port 5173 is fixed by the API's allowed origin, and port 9000 is fixed in the API's `main.go`.

- If something this skill did not start holds 5173 (often the owner's `yarn dev`), `up.sh` stops. Do not kill it. Ask the owner.
- The vault API instance is shared with any session using vault's verify skill. Its state lives in `../vault/.verify/state/`, and a `down.sh` from either repo stops whatever pid is recorded there. Before you start, check for other Claude sessions working on vault (`ListAgents`) and tell them you are using port 9000. If the API dies mid-run (the browser shows a `Network Error` toast, or a save hangs), run `doctor.sh` before you blame the frontend.
- `up.sh` reuses a vault instance that passes vault's doctor, and records that it did not start it. Then `down.sh` leaves it running, and its database keeps every row. A journey that needs a fresh API database runs `reset.sh`, which clears the two test users' rows in the `vault-verify-pg` container whether or not this run started the API, and touches no other user's rows.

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
5. Opens a fresh browser session on `/` with reduced motion and a 390x844 viewport, and waits for the Clerk sign-in form (`input[name=identifier]`).

Ready when it prints `up: app=http://localhost:5173 api=http://localhost:9000 browser-session=vaultfe-verify vite-pid=... vault-owned=yes|no evidence=<dir>`. A cold run takes about 10 seconds.

Vite hot-reloads source changes, so you don't need to restart after editing `src/`. Restart (`down.sh` then `up.sh`) after changing `.env.local`, `vite.config.ts` or dependencies. To run with a `VITE_*` value, put it in front: `VITE_AUTO_LOCK_SECONDS=5 up.sh <feature>`.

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

`signin.sh` types `vault-verify-<a|b>+clerk_test@example.com` into the Clerk form, presses `Continue`, and types the fixed test code `424242`. It returns when `window.Clerk.user` has that email. A user with no key bundle then lands on `/setup`, and `signin.sh` runs `setup.sh`, which finishes the setup screens with a throwaway master password and saves the recovery key to `.verify/state/recovery-<user>.txt`, so the user ends on the dashboard. A user with a bundle lands on `/unlock`, and `signin.sh` runs `unlock.sh`, which types the same throwaway master password into the real screen. `signout.sh` clicks that screen's `Sign out` when it is on `/setup` or `/unlock`. Clerk sends no real email for `+clerk_test` addresses. It only reloads the page if the browser isn't on the app, so switching users after `signout.sh` happens inside one SPA lifetime, the same way a user switches accounts. `signout.sh` clicks the footer profile icon, then `Logout`, and waits for the sign-in form. On `/items/<id>` and `/categories`, which have no footer, it waits for any toast to clear and presses Back first.

Handles that work today. Every button, link and input has an accessible name, so prefer `find role <role> click --name <name> --exact` to a class selector:

| Target                       | Handle                                                                                                                                                                 |
| ---------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sign-in email field          | `input[name=identifier]`, then `find role button click --name Continue --exact` (plain `Continue` also matches "Continue with Google")                                 |
| Verification code            | `find label "Enter verification code" click`, then `keyboard type 424242`                                                                                              |
| Setup screens                | handles in `features/keys-setup.md` (labels, roles, `data-testid=recovery-key`)                                                                                        |
| Unlock screen                | handles in `features/keys-unlock.md` (label `Master password`, button `Unlock`, `[role=alert]`, `[role=status]`)                                                       |
| Failed-load screen           | handles in `features/keys-unlock.md` (h1 `Couldn't load your keys`, buttons `Retry` and `Sign out`)                                                                    |
| Recover screens              | handles in `features/keys-recover.md` (labels `Recovery key`, `New master password`, buttons `Continue`, `Save and unlock`)                                            |
| Dashboard ready              | `h1` reads `Vault` and the `Search` and `Add item` buttons are enabled (`$JS_DASHBOARD_READY` in `lib.sh`)                                                             |
| Add item (+) on dashboard    | `find role button click --name 'Add item'`. The item page's is `Add record`, and `/categories`' is `Add category`                                                      |
| Item modal name field / save | `find label Name fill <text>`, `find role button click --name Save --exact`                                                                                            |
| Footer Home and Profile      | `find role button click --name Profile --exact` (or `Home`). `/items/<id>` and `/categories` have no footer: press `Back` first                                        |
| Logout                       | `find role button click --name Logout`                                                                                                                                 |
| Back (round chevron)         | `find role button click --name Back --exact` on every screen that has one                                                                                              |
| Item tile                    | the item's name is a button (`find role button click --name '<name>' --exact`) that goes to `/items/<base64 id>`. Its edit icon is `Edit <name>`                       |
| Trash icon (Update modals)   | `find role button click --name 'Delete <row name>' --exact`. `Close` is the X on Add modals, menus and the delete confirm                                              |
| Delete confirm               | wait for `Are you sure?`, then `find role button click --name Delete --exact`. Its `Cancel` shares a name with the modal's, so click it inside `#modal-confirm-delete` |

Modals are routes that need `location.state`. Opening `/modal` by URL does nothing useful, so always open them by clicking. Each modal, menu and the delete confirm is a `[role=dialog]` with `aria-modal`, named by its title (`Add Item`, `Update Record`) or, for a menu, by what it picks (`Category`, `Type`, `Sort`, `Generate password`). Focus moves into it, Tab stays inside, Escape closes the newest one, and focus returns to the opener. A menu's options are `role=option` inside a `role=listbox`, so click them with `find role option`. `ab snapshot -i` lists every control with its name.

Run every journey in the documented order with one command:

```bash
.claude/skills/verify/scripts/run-all.sh [result-file]
```

It runs `up.sh all` once, then `reset.sh` before each journey, in this order: `a11y`, `keys-setup`, `keys-verifier`, `keys-unlock`, `cross-user`, `records`, `default-category`, `keys-recover`, `crypto`, `keys-autolock`. `pwa-update` runs beside them from the moment `a11y` ends, and `down.sh` runs at the end. `keys-autolock` is last because it leaves vite on its 5 s limit (`VERIFY_KEEP_SHORT_LOCK=1`). It prints one line per journey (exit code, `ok` and `FAIL` counts, seconds) and the total, and exits 1 if any journey exits non-zero. `reset.sh` deletes both test users' records, items, categories and key bundles with `psql` in the throwaway `vault-verify-pg` container, drops the saved recovery keys and reloads the page. It takes about a second, so every journey that needs "a fresh API database" gets one without a restart. A journey sets what it needs itself: `keys-verifier` signs A in (which finishes setup) before it clears A's verifier, and `keys-autolock` restarts vite with `VITE_AUTO_LOCK_SECONDS=5` as process env, opens a fresh browser session, and restores both when it ends.

Each journey needs a fresh API database, so run `reset.sh` before it when you run one alone. Evidence goes to one folder per run, and a screenshot is named for its journey (`records-a-03-add-category.png`).

The journeys and what each proves:

- `journeys/cross-user.sh` runs the full cross-user proof (see `features/cross-user-isolation.md`).
- `journeys/keys-setup.sh` drives the setup screens (see `features/keys-setup.md`). `journeys/crypto.sh` runs the crypto module's wire check and timing (see `features/crypto.md`).
- `journeys/keys-verifier.sh` drives the verifier backfill and the failed-load screen (see `features/keys-unlock.md`). It fails `GET /protected/keys` from the browser with `net_fail_start` and never stops the API, which other sessions share.
- `journeys/keys-unlock.sh` drives the unlock screen, and `journeys/keys-autolock.sh` idle lock (see `features/keys-unlock.md`).
- `journeys/records.sh` (see `features/items.md`, `records.md` and `categories.md`) creates, edits and searches as A, forces a failed second step of a create, and checks the HAR, console and storage for plaintext.
- `journeys/default-category.sh` (see `features/categories.md`): A and B each finish setup, save an item to their own real "Default", and the journey checks the DB rows, a reload and unlock, and that every item request carries a category the sender owns. A journey that clicks `Add item` waits for `$JS_DASHBOARD_READY`, which includes the button being enabled, because a new user's "Default" is created just after the dashboard first renders.
- `journeys/keys-recover.sh` drives the recover screen (see `features/keys-recover.md`): A finishes setup and saves an item and a record, then recovers with the saved recovery key from the unlock screen. It checks the refusals, the one `PUT`, the DB's new salt and unchanged recovery copy and rows, decryption with the new password and the old recovery key, the old password failing, and the HAR, console and storage for secrets.
- `journeys/a11y.sh` is the keyboard and screen-reader journey (see the Dialog and IconButton notes in `CLAUDE.md`): landmarks, dialog names, focus in and out, Escape, Tab containment, the listbox keys, the Switch and the toast region.
- `journeys/pwa-update.sh` (see `features/pwa-update.md`) needs no API and no sign-in. It uses its own state dir (`.verify/state-pwa`), evidence folder and browser session `vaultfe-pwa`, and a free port, so it runs beside `up.sh`'s stack or without it. It builds `c0eff9f`, an older client (once, cached under `.verify/cache`), and v1, v2 and v3 of this branch in parallel, each with a marker, and serves one dir with `vite preview` through `scripts/pwa/preview.config.mjs`, which logs requests to the evidence folder.

How the journeys wait and find things:

- A control is found by `find role <role> click --name <name> --exact` or `find label`, never by a class or the tree shape. `lib.sh` wraps these as `click`, `click_part`, `click_first`, `click_last` and `fill_label`. A page expression reads a role, an accessible name, text or state, such as `$JS_DASHBOARD_READY`, `$JS_CATEGORIES_READY`, `$JS_ITEM_READY`, `$JS_DIALOGS` and `$JS_EDIT_NAMES`, and `has_control <role> <name>` reads `snapshot -i`.
- A wait is `wait_js`, which is `agent-browser wait --fn`, so the browser polls and the script does not sleep: `wait_text`, `wait_gone`, `wait_path`, `wait_dialogs`, `wait_control`. A sleep is left only where the proof is that something does not happen, or where real time must pass (idle lock, update ticks).
- The browser runs with reduced motion, so a modal is usable as soon as its `role=dialog` is in the tree.
- `wait_js` wraps the expression in `!!(...)`, because `wait --fn` fails when the expression returns an element. It sets no timeout per call: `lib.sh` exports `AGENT_BROWSER_DEFAULT_TIMEOUT=5000` once, and `wait_js` repeats a 5 s wait until its own limit. Changing that variable between calls makes agent-browser start a new browser, which drops the page and its sign-in.
- `signin.sh <user>` signs in only when that user is not already signed in: the same user skips the form, another user is signed out first. So a journey does not sign out at its start or end, and the next journey reuses the Clerk session (`reset.sh` empties the database, not the session). `keys-setup.sh` still signs out first, to test the form.
- `find` has no `focus` action. `focus_button <name>` and `focus_label <label>` in `lib.sh` call `focus()` in the page.

The pixel proof runs with `screens/capture.sh <dir>`, which takes 51 numbered screenshots of every reachable screen and state at 390x844 with reduced motion and the volatile pixels pinned, and saves `snapshot -i` of each one next to it (`names.txt` lists unnamed controls). Run it on the base branch and on yours against fresh databases, then `node screens/pngdiff.mjs <base-dir> <new-dir>` prints `same` or the differing box per screenshot and exits 1 on any difference. It finds every control by role and name, so the base must be at PR 9 or later. It fails `GET /protected/keys` with `net_fail_start` for the failed-load shot, so the API keeps running.

The focus-ring proof runs with `screens/focus.sh <dir>`. It needs a fresh API database and a branch with accessible names. It seeds two items and two records, then presses Tab through the dashboard, the item page, the categories page, and the Add Item, Add Record, Update Record, Add Category and delete-confirm dialogs and their menus, plus the toast's Dismiss button. At each stop it shoots the page twice, as drawn (`ring/`) and with the focused element's outline and box-shadow switched off (`none/`). A stop whose two shots are pixel-identical has its indicator clipped or missing, and the script exits 1. `base0/dashboard-00.png` is the dashboard before the first Tab, to diff against a focused tile.

`scripts/capture-fixtures.sh` saves one real response for each API call whose body the app parses (13 files, not the DELETEs or `PUT /keys/verifier`) into `src/@types/fixtures/`, as test user A on a fresh API database. `src/services/responses.test.ts` parses them. Rerun it after an API shape changes. A rerun with no shape change rewrites only ids, timestamps and ciphertext, so `git checkout src/@types/fixtures` if you only wanted to check it.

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

Keep this section true. These results are from `chore/verify-harness` (on `release/fe-cleanup` at `0c9e17f`), with vault at `origin/main`, on 2026-12-14, from `scripts/run-all.sh`: one `up.sh all`, then `reset.sh` before each journey, then `down.sh`. The whole set takes about 280 seconds (three runs: 280.6, 281.3 and 282.1 s). The same journeys at `0c9e17f`, each group on its own `down.sh` and `up.sh`, took 583.1, 584.1 and 593.6 s. Check counts are the same, except as noted for `keys-verifier` and `cross-user`. Run the hand drives below on the database a journey left.

- `journeys/keys-setup.sh` passes (38 checks). `/`, `/profile` and `/categories` land on `/setup` before setup. `password1` and a mismatched confirmation are refused, a wrong recovery key retype is refused with no `POST`, and the lowercase dashless retype opens the dashboard with no unlock prompt. A reload and `/setup` both end on `/unlock`, and `unlock.sh` opens the dashboard. `user_keys` holds A's row (bundle version 1, 16-byte salt, two 60-byte copies). The `POST /protected/keys` body has a `verifier` matching `^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$`, `GET /keys` reports `has_verifier: true` with no hash field, and `verifier_hash` is the SHA-256 of the value sent. The HAR holds one `POST /protected/keys`, and no password or recovery key in any of five forms, including through the unlock.
- `journeys/keys-verifier.sh` passes (41 checks: the earlier 32 plus, for each of the 4 routes, one check that the interception failed only `GET /protected/keys` and one that the API process on 9000 is unchanged and answers A with 200, plus one that the aborted `PUT /protected/keys/verifier` was sent). A bundle with `verifier_hash` NULL gets one `PUT /protected/keys/verifier` (204) at the next password unlock. An aborted `PUT` (seen in the interception log) still lets the unlock open the dashboard and leaves the hash NULL, and a later unlock sends nothing. With `GET /protected/keys` failing from the browser (the API keeps running), `/setup`, `/unlock`, `/recover` and `/` each show the toast and then `Couldn't load your keys` at 390x844. Retry while the request still fails shows it again, and once it works loads the screen. Sign out signs out.
- `journeys/keys-unlock.sh` passes (20 checks). A wrong password shows "Wrong master password." with no request to `/protected`. The right one opens the dashboard. `localStorage` (only Clerk's `__clerk_environment`), `sessionStorage` (empty), IndexedDB (no databases) and cookies (Clerk's only) hold no vault key, derived key, password or recovery key, locked or unlocked. `/profile` returns to `/profile` after unlock. Sign-out then sign-in ends on `/unlock`. B's 409 from a second tab ends on `/unlock` with the note and no toast.
- `journeys/keys-autolock.sh` passes (8 checks). A key press at 3 s keeps the vault open at 6 s, and 6 s idle shows "Vault locked" with "Locked after 5 seconds without activity. You're still signed in." Unlocking returns to `/profile`.
- `journeys/cross-user.sh` passes (8 checks, one more than before: the Category control reads `Category Default`). A saves an item to the preselected "Default", whose row is A's own, `enc_version` 2, name sealed. A's item survives a reload and unlock. A's API listing is one ciphertext row. After Logout and B's sign-in in the same tab, none of the sampled frames (17) showed it, B's dashboard reads "No items yet!", and B's API listing is `[]`.
- `journeys/records.sh` passes (42 checks). Every browser POST and PUT of a category, item or record has `enc_version` 2 and no plaintext, and the rows hold ciphertext. A create is a POST then a PUT. Reload plus unlock shows the plaintext, and search, sort and the category filter send no `/protected/items` request. With `PUT /protected/items/*` aborted, a create shows the "Not fully saved" toast and a "Couldn't decrypt" tile, and saving it again fixes it. The HAR, console and storage hold none of the 9 needles.
- `journeys/default-category.sh` passes (18 checks). After setup A has one live category, version 2, `#F4C578`, name ciphertext, and an item saved to it is A's with `enc_version` 2. Two reloads and unlocks leave one category, and A's item requests carry only A's category id. B on the same tab gets its own, and A's rows are unchanged.
- `journeys/keys-recover.sh` passes (27 checks). Wrong recovery keys show "That recovery key doesn't open this vault." with no `/protected` request. The right key and a strong new password send one `PUT /protected/keys/password` (200) with body `kdf_params,kdf_salt,verifier,wrapped_key_password` and land on `/profile`. `kdf_salt` and `wrapped_key_password` change, and `wrapped_key_recovery`, `verifier_hash` and the row digest don't. `keys-recover/check-rows.ts` opens every row (all version 2) with the new password and with the old recovery key. After a reload the old password fails and the new one unlocks. The HAR, console and storage hold none of the 7 needles.
- `journeys/crypto.sh` passes its wire check: the POST gets 201, the GET equals the bundle sent with `has_verifier: true`, and both unwraps decrypt a field sealed before the POST. Its medians were 19 ms unthrottled and 79 ms at 4x CPU, under the 3000 ms limit.
- `journeys/pwa-update.sh` passes (13 checks). (a) A `c0eff9f` client reaches this branch's build on one plain reload. (b) With text in the email field, timer ticks and a hide and show send no `GET /sw.js`, and the page and its text stay. With the field empty a hide and show finds v2 and reloads into it. (c) A tab that loads v3 reloads the other tab, and its typed text is lost. Main does the same, so it is recorded, not blocked. Hide and show are simulated through `visibilityState` and `visibilitychange`. Its screenshots come from its own browser session.
- `journeys/a11y.sh` passes (49 checks). Focus enters each dialog, returns to its opener on Escape, Cancel and the browser Back button, and Tab and Shift+Tab stay inside. Escape closes only the newest dialog. Arrow keys, Home and End move through a menu's options. Space toggles the Generate switches.
- `screens/capture.sh` on the branch matches the base screenshot for screenshot (51 of 51 identical with `pngdiff.mjs`). `snapshot -i` finds 265 unnamed controls on the base and 0 on the branch. `agent-browser a11y` (axe) reports no serious finding that is new: the remaining ones are colour contrast on grey text and the `region` and `page-has-heading-one` notes for headings outside `<main>`.
- `scripts/capture-fixtures.sh` rewrites the 13 fixtures with new ids, timestamps and ciphertext only (31 lines changed), and `src/services/responses.test.ts` passes on them.
- Enter submits Add Item, Add Record, setup steps 1 and 3, the unlock password and both recover steps. Add Category has no form, so Enter there does nothing.
- Add Item, Add Record and Add Category each send a POST (201), a PUT for the real id (200), then one GET of the list. Editing a category sends one PUT and no GET. Every modal open also sends one `GET /protected/categories`, because the modal route mounts `EnsureDefaultCategory` again.
- Deletes, which no journey drives. A record delete sends `DELETE /protected/records/<id>` (204) and no refetch, and the modal closes. An item delete sends `DELETE /protected/items/<id>` (204) from the Update Item trash icon and from a left swipe on the tile, and the item row gets `deleted_at`. An empty category's delete gets 204 and no refetch. A category with a live item gets 409, the toast "category still has items associated with it", and the dialog stays open. A delete confirmed 70 s after its confirm opened sends a token read at the click, whose `iat` is after the confirm opened, and gets 204. Clerk may refresh its cached token during the wait, so the `iat` is not always the click time.
- Records. A revealed Password stays shown after a Pin record is saved. Copy toasts "Content copied to clipboard!". Generate, then Autofill, fills Value. With `PUT /protected/records/*` aborted, a create shows the "Not fully saved" toast and a red "Couldn't decrypt" tile with no buttons, and saving it again fixes it.
- An unreadable item's tile opens its page with the `h1` "Couldn't decrypt". Its edit icon opens Update Item with an empty name.
- Modal state. Every Update modal's `history.state.usr` is `{ previousLocation: { pathname, search, hash }, modal: { kind: 'edit', id } }`. After a reload locks the vault, walking back through all 33 history entries finds no name or value the app wrote. A crafted entry with a missing row, a malformed `modal` or the old `{ previousLocation, record }` shape closes to the page under it. One whose `previousLocation` doesn't parse shows "Page not found", not a blank page.
- Auth. Signed out, `/profile`, `/categories` and `/items/<id>` land on `/` with "Sign in to Vault". `signout.sh` signs out from `/items/<id>` and from `/categories`. On a locked vault, `/categories` and `/items/<id>` go to `/unlock?next=...` and come back after unlock. With no bundle, `/items/<id>` lands on `/setup`.
- Tokens and isolation. In a HAR across B's sign-in after A's sign-out, every `/protected` request (4 when B only signs in and loads the dashboard) carries a Bearer token whose `sub` is B's, the first `GET /protected/keys` included, and none gets 401. B opening A's `/items/<id>` gets a 404 for its records and sees `No records yet!` with none of A's names or values.
- With `PUT /protected/keys/password` aborted, recover step 2 shows one toast, "Couldn't save your new password. Try again.", and stays on step 2.
- PR 7's verifier also showed, on 2026-12-13, that a copy still writes and toasts when `navigator.permissions.query` rejects (as in Safari), that `+` bounces at the list bottom at 110% and 125% zoom, and that a new toast renders only `ToastProvider`, `Toast` and the new tile. The script is in PR 7's evidence comment.
- A version 1 row (inserted with `psql`, because the API answers 409 to a version 1 write) shows "Couldn't decrypt" on the dashboard, the categories page and the item page, with no console error and no write. PR 42's verifier drove this on 2026-12-13 with a one-off script that is not part of this skill.
- The verify scripts `crypto/needles.ts`, `crypto/wire.ts` and `keys-recover/check-rows.ts` parse what they read with zod, so a malformed bundle or row fails at the parse. `tsconfig.node.json` type-checks them, and `yarn eslint .` lints them.
- Clerk's sign-in sometimes stalls at "You need to send a verification code before attempting to verify." after a vite restart in the same browser session. Reload the page (`ab open $APP/`) and rerun.
