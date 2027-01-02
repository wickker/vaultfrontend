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

## Design spec

For a change that affects a screen's look or behaviour, the owner approves and signs off its hifis frames before the work starts. A plan's frames live in Brain at `../../../Wiki/Personal/Projects/Vault/<plan>-hifis.html` from the repo root (see `CLAUDE.md`, "Plans and design files").

Treat those frames as the source of truth when you verify the change. Compare each new or changed screen and state with its frame. Where the app and a frame differ, report the difference instead of choosing one. The fix is new code or a new frame the owner approves.

Screens with no frame keep their current look as the reference. `scripts/screens/capture.sh` and `screens/pngdiff.mjs` show what moved against the base branch.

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
4. Starts `node_modules/.bin/vite --port 5173 --strictPort` and waits for a page that loads `/@vite/client`. With `VERIFY_BUILD=1` it runs `vite build --mode verify` into `.verify/state/dist` and serves that with `vite preview` instead. That mode reads `.env.local` and not `.env.production`, and `up.sh` refuses a build that doesn't point at `localhost:9000`.
5. Opens a fresh browser session on `/` with reduced motion and a 390x844 viewport, and waits for the Clerk sign-in form (`input[name=identifier]`).

Ready when it prints `up: app=http://localhost:5173 api=http://localhost:9000 browser-session=vaultfe-verify vite-pid=... vault-owned=yes|no evidence=<dir>`. A cold run takes about 10 seconds.

Vite hot-reloads source changes, so you don't need to restart after editing `src/`. Restart (`down.sh` then `up.sh`) after changing `.env.local`, `vite.config.ts` or dependencies. To run with a `VITE_*` value, put it in front: `VITE_AUTO_LOCK_SECONDS=5 up.sh <feature>`.

## Doctor

```bash
.claude/skills/verify/scripts/doctor.sh
```

Read-only. Checks that the vite pid is alive and owns 5173, the page serves the vite client or a build, `.env.local` points at the local API with a dev key, and the browser session is on the app. Then it runs vault's own doctor: API pid and port, Postgres and schema, fresh binary, Clerk users, and a good token getting 200. Drive only when it exits 0.

## Drive

`agent-browser --session vaultfe-verify <command>` is the harness. `lib.sh` wraps it as `ab` and exports `AGENT_BROWSER_DEFAULT_TIMEOUT=5000`. A call by hand needs the same variable in front, or agent-browser starts a new browser on `about:blank` and the page and its sign-in are gone. `agent-browser snapshot -i -c` shows the interactive tree with refs when a selector below stops matching.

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

Modals are routes that need `location.state`. Opening `/modal` by URL does nothing useful, so always open them by clicking. Each modal, menu and the delete confirm is a `[role=dialog]` with `aria-modal`, named by its title (`Add Item`, `Update Record`) or, for a menu, by what it picks (`Category`, `Type`, `Sort`, `Generate password`), except the `New Type` and `Update Type` sheets, which are named by their titles. Focus moves into it, Tab stays inside, Escape closes the newest one, and focus returns to the opener. A menu's options are `role=option` in a `role=listbox` (your own record types belong to it only through `aria-owns`), so click them with `find role option`. `ab snapshot -i` lists every control with its name. Update Type has no `Close`: its `Delete <type>` sits there.

Run every journey in the documented order with one command:

```bash
.claude/skills/verify/scripts/run-all.sh [result-file]
```

It tests a production build (`VERIFY_BUILD=1`), because the dev server can hide a bug: `StrictMode` mounts everything twice there. Set `VERIFY_BUILD=0` to run it on the dev server, which is the one that prints React's warnings. It runs `up.sh all` once and starts `pwa-update` beside the others at once, then runs `reset.sh` and a journey, twice: `smoke`, then `auth`. `auth` is last because it leaves vite on its 5 s limit (`VERIFY_KEEP_SHORT_LOCK=1`). `down.sh` runs at the end. It prints one line per journey (exit code, `ok` and `FAIL` counts, seconds) and the total, and exits 1 if any journey exits non-zero. `reset.sh` deletes both test users' records, record types, items, categories and key bundles with `psql` in the throwaway `vault-verify-pg` container, drops the saved recovery keys and reloads the page. It takes about a second, so every journey that needs "a fresh API database" gets one without a restart. A journey sets what it needs itself: `auth` restarts vite with `VITE_AUTO_LOCK_SECONDS=5` as process env for its last phase, opens a fresh browser session, and restores both when it ends.

`net_fail_start <METHOD> <path> <log>` in `lib.sh` fails one kind of request from the app tab. A path that ends in `*` matches by prefix, and a fourth argument, in ms, holds the requests that long instead.

Each journey needs a fresh API database, so run `reset.sh` before it when you run one alone. Evidence goes to one folder per run, and a screenshot is named for its journey (`smoke-a-08-add-category.png`).

The journeys and what each proves. `coverage.md` says where each check of the eleven journeys they replaced went, and `node scripts/coverage.mjs verify` fails if a row is missing, or a destination lost its text, holds it only in a comment, or holds it twice (so one copy could go unnoticed). Give every check its own title. Each feature file names its unit tests and its journey.

- `journeys/auth.sh` (see `features/keys-setup.md`, `keys-unlock.md`, `keys-recover.md` and `crypto.md`) drives, as A and B on real screens: sign-in, the `/setup` gate and the three setup steps, unlock (wrong and right password, deep link, sign-out and in), the verifier backfill with the aborted `PUT`, the failed-load screen on `/setup`, `/unlock`, `/recover` and `/` (it fails `GET /protected/keys` from the browser with `net_fail_start` and never stops the API, which other sessions share), B's 409 from a second tab, recovery with the recovery key, and the idle lock at the end. It checks the secrets three ways: the storage dump, the console and URL, and the HARs, against the vault key, the derived key, both passwords and the recovery key in every form (`crypto/needles.ts`).
- `journeys/smoke.sh` (see `features/items.md`, `records.md`, `categories.md`, `cross-user-isolation.md` and the Dialog and IconButton notes in `CLAUDE.md`) signs A in and drives the keyboard and screen-reader checks (landmarks, dialog names, focus in and out, Escape, Tab containment, listbox keys, the Switch, the toast region), A's real "Default", create, edit, search, sort, filter and delete of a category, an item and a record, a forced failed second step, a reload and unlock, then A's own record types (the name checks, each failed and slow step, and a record that keeps its type), then B in the same tab. It checks the DB rows and A's rows after B, the HAR, console and storage for plaintext, and that every non-`OPTIONS` `/protected` request carries a Bearer token whose `sub` is the signed-in user's, for A and for B. A journey that clicks `Add item` waits for `$JS_DASHBOARD_READY`, which includes the button being enabled, because a new user's "Default" is created just after the dashboard first renders.
- `journeys/pwa-update.sh` (see `features/pwa-update.md`) needs no API and no sign-in. It uses its own state dir (`.verify/state-pwa`), evidence folder and browser session `vaultfe-pwa`, and a free port, so it runs beside `up.sh`'s stack or without it. It builds v1 and v2 of this branch in parallel, each with a marker, and serves one dir with `vite preview` through `scripts/pwa/preview.config.mjs`, which logs requests to the evidence folder.

How the journeys wait and find things:

- A control is found by `find role <role> click --name <name> --exact` or `find label`, never by a class or the tree shape. `lib.sh` wraps these as `click`, `click_part`, `click_first`, `click_last` and `fill_label`. A page expression reads a role, an accessible name, text or state, such as `$JS_DASHBOARD_READY`, `$JS_CATEGORIES_READY`, `$JS_ITEM_READY`, `$JS_DIALOGS` and `$JS_EDIT_NAMES`, and `has_control <role> <name>` reads `snapshot -i`.
- A wait is `wait_js`, which is `agent-browser wait --fn`, so the browser polls and the script does not sleep: `wait_text`, `wait_gone`, `wait_path`, `wait_dialogs`, `wait_control`. A sleep is left only where the proof is that something does not happen, or where real time must pass (idle lock, update ticks).
- The browser runs with reduced motion, so a modal is usable as soon as its `role=dialog` is in the tree.
- `wait_js` wraps the expression in `!!(...)`, because `wait --fn` fails when the expression returns an element. It sets no timeout per call: `lib.sh` exports `AGENT_BROWSER_DEFAULT_TIMEOUT=5000` once, and `wait_js` repeats a 5 s wait until its own limit. Changing that variable between calls makes agent-browser start a new browser, which drops the page and its sign-in.
- `signin.sh <user>` signs in only when that user is not already signed in: the same user skips the form, another user is signed out first. So a journey does not sign out at its start or end, and the next journey reuses the Clerk session (`reset.sh` empties the database, not the session). `auth.sh` still signs out first, to test the form.
- `find` has no `focus` action. `focus_button <name>` and `focus_label <label>` in `lib.sh` call `focus()` in the page.

The pixel proof runs with `screens/capture.sh <dir>`, which takes 51 numbered screenshots of every reachable screen and state at 390x844 with reduced motion and the volatile pixels pinned, and saves `snapshot -i` of each one next to it (`names.txt` lists unnamed controls). Run it on the base branch and on yours against fresh databases, then `node screens/pngdiff.mjs <base-dir> <new-dir>` prints `same` or the differing box per screenshot and exits 1 on any difference. It finds every control by role and name, so the base must be at PR 9 or later. It fails `GET /protected/keys` with `net_fail_start` for the failed-load shot, so the API keeps running.

The focus-ring proof runs with `screens/focus.sh <dir>`. It needs a fresh API database and a branch with accessible names. It seeds two items and two records, then presses Tab through the dashboard, the item page, the categories page, and the Add Item, Add Record, Update Record, Add Category and delete-confirm dialogs and their menus, plus the toast's Dismiss button. At each stop it shoots the page twice, as drawn (`ring/`) and with the focused element's outline and box-shadow switched off (`none/`). A stop whose two shots are pixel-identical has its indicator clipped or missing, and the script exits 1. `base0/dashboard-00.png` is the dashboard before the first Tab, to diff against a focused tile.

`scripts/capture-fixtures.sh` saves one real response for each API call whose body the app parses (16 files, not the DELETEs or `PUT /keys/verifier`) into `src/@types/fixtures/`, as test user A on a fresh API database. `src/services/responses.test.ts` parses them. Rerun it after an API shape changes. A rerun with no shape change rewrites only ids, timestamps and ciphertext, so `git checkout src/@types/fixtures` if you only wanted to check it.

To call the API directly as a test user, or read the DB, use vault's helpers:

```bash
../vault/.claude/skills/verify/scripts/api.sh a good GET '/items?order_by=name_asc'
docker exec vault-verify-pg psql -U vault -d vault -c 'select id, name, clerk_user_id, deleted_at from items'
```

## Evidence

Each run writes to `.verify/evidence/<YYYY-MM-DD_HHMM>_<branch>_<feature>/` in this repo (gitignored; `down.sh` keeps it). The branch names the PR, and `<feature>` is the argument to `up.sh`. A journey run without `up.sh` uses its own name as `<feature>`:

- `vite.log` is the output of the dev server or the preview server, and `vite.log.build` is the build's.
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

Keep this section true. The three journey results and the `screens/capture.sh` and `screens/focus.sh` results are from a production build of `refactor/react-19-cleanup` (React 19.3, React Compiler, Vite 8.4), with vault at `origin/main`, on 2027-01-01. The other results are from `release/fe-cleanup` at `8db33c5` and the phase 3 sync on it, on 2026-12-14. The journeys ran from `scripts/run-all.sh`: one `up.sh all`, then `reset.sh` before each of `smoke` and `auth`, with `pwa-update` beside them, then `down.sh`. The whole set takes about 435 seconds. Run the hand drives below on the database a journey left.

- `journeys/auth.sh` passes (133 checks, about 109 s). `/`, `/profile` and `/categories` land on `/setup` before setup. `password1` and a mismatched confirmation are refused, a wrong recovery key retype is refused with no `POST`, and the lowercase dashless retype opens the dashboard with no unlock prompt. A reload and `/setup` both end on `/unlock`. `user_keys` holds A's row (bundle version 1, 16-byte salt, two 60-byte copies). The `POST /protected/keys` body has a `verifier` matching `^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$`, `GET /keys` returns the bundle that was sent with `has_verifier: true` and no hash field, and `verifier_hash` is the SHA-256 of the value sent. A wrong password shows "Wrong master password." with no request to `/protected`. `localStorage` (only Clerk's `__clerk_environment`), `sessionStorage`, IndexedDB and cookies hold no vault key, derived key, password or recovery key, locked or unlocked. A deep link returns to its path after unlock, and sign-out then sign-in ends on `/unlock`. A bundle with `verifier_hash` NULL gets one `PUT /protected/keys/verifier` (204) at the next password unlock. An aborted `PUT` (seen in the interception log) still opens the dashboard and leaves the hash NULL, and a later unlock sends nothing. With `GET /protected/keys` failing from the browser (the API pid on 9000 is unchanged), `/setup`, `/unlock`, `/recover` and `/` each show the toast and then `Couldn't load your keys` at 390x844, Retry shows it again while the request fails and loads the screen once it works, and Sign out signs out. B's 409 from a second tab ends on `/unlock` with the note and no toast. Wrong recovery keys show "That recovery key doesn't open this vault." with no `/protected` request. The right key and a strong new password send one `PUT /protected/keys/password` (200) with body `kdf_params,kdf_salt,verifier,wrapped_key_password`. `kdf_salt` and `wrapped_key_password` change, and `wrapped_key_recovery`, `verifier_hash` and the row digest don't. `keys-recover/check-rows.ts` opens every row with the new password and with the old recovery key. The old password fails and the new one unlocks. The HARs, console, URL and storage hold none of the needles (the vault key and derived key in four encodings, both passwords and the recovery key in five forms). The idle lock, with vite on a 5 s limit, keeps the vault open at 6 s after a key press at 3 s, shows "Vault locked" with "Locked after 5 seconds without activity. You're still signed in." about 5 s after that key press, and unlocking returns to `/profile`.
- `journeys/smoke.sh` passes (233 checks, about 313 s, on a production build of `fix/type-form-close-goes-back` on 2027-01-02, like `auth` and `pwa-update`, which pass with the counts here). A's own record types: the Type list with none and with some, Name focused when New Type opens, the five name messages and `Use Pin`, a failed `POST` that keeps the sheet and the name after its toast is closed, three taps on `Add type` sending one `POST`, Enter adding a type without sending the record form, Value focused after, Cancel, `Close`, Escape and a press outside each going back to the list, a hidden and a shown type on the item page, reuse on a second item, long names at 390 px, the loading and failed list with Retry, a failed `PUT` leaving an unpickable "Couldn't decrypt" row, a record that won't decrypt keeping its type, and a deleted type staying on its record. Then Update Type: its duplicate check, the same ways back to the list (a finger tap too), a failed save, a rename that sends one `PUT` under repeated taps and reloads only the open item, Hide value off and on with a value revealed, the delete dialog's three counts against `psql`, one `DELETE` under repeated taps, a new record going back to Password, a half-saved type repaired, New type off during a create, eight types in a scrolling list, and swipes on a type with a finger and a mouse. An item tile swipe dragged back raises no dialog, Cancel leaves it pixel-identical, and Delete removes it. B sees none of A's types. The keyboard and screen-reader checks (the old `a11y` journey's 49) hold: focus enters each dialog, returns to its opener on Escape, Cancel and the browser Back button, Tab and Shift+Tab stay inside, Escape closes only the newest dialog, Save with an empty Name puts focus back on the field, arrow keys, Home and End move through a menu's options, and Space toggles the Generate switches. After setup A has one live category, version 2, `#F4C578`, name ciphertext, the Category control reads `Category Default`, and an item saved to it is A's with `enc_version` 2. Every browser POST and PUT of a category, item or record has `enc_version` 2 and no plaintext, and the rows hold ciphertext. A create is a POST then a PUT. Reload plus unlock shows the plaintext, and search, sort and the category filter send no `/protected/items` request. With `PUT /protected/items/*` aborted, a create shows the "Not fully saved" toast and a "Couldn't decrypt" tile, and saving it again fixes it. A record, an item and an empty category each delete with a `DELETE` (204), leave the page at once, and get `deleted_at`. A record tile has the buttons `Password`, `Show Password` and `Copy Password`, Show reveals the value, and Copy toasts "Content copied". The HAR, console and storage hold none of the needles. In A's HAR every non-`OPTIONS` `/protected` request carries a Bearer token whose `sub` is A's, and in B's HAR (after Logout and B's sign-in in the same tab) every one carries B's, with no 401. None of the sampled frames showed A's items, B's dashboard reads "No items yet!", B's API listing is `[]` until B saves its own, B's own "Default" is not A's, B's item requests carry only B's category, and A's rows are unchanged.
- `journeys/pwa-update.sh` passes (9 checks, about 19 s beside the others). With text in the email field, timer ticks and a hide and show send no `GET /sw.js`, and the page, its marker and its text stay. With the field empty a hide and show finds v2 and reloads into it. Hide and show are simulated through `visibilityState` and `visibilitychange`. Its screenshots come from its own browser session. The one-time rollout from `c0eff9f` and the two-tab reload are not driven.
- `screens/capture.sh` on the branch matches the base: `pngdiff.mjs` finds 49 of 51 identical, and the two with a toast (`item-copy-toast`, `record-unreadable-toast`) differ by at most 1 in 255 per colour channel. The base shots are from the dev server and the branch's from a production build. `screens/focus.sh` passes all 72 Tab stops (the 72nd is `New type`, checked on `feat/record-type-add`, before your types had edit buttons). `snapshot -i` finds no unnamed control on either. `agent-browser a11y` (axe) reports no serious finding that is new: the remaining ones are colour contrast on grey text and the `region` and `page-has-heading-one` notes for headings outside `<main>`.
- `scripts/capture-fixtures.sh` rewrites the fixtures with new ids, timestamps and ciphertext only, and `src/services/responses.test.ts` passes on them.
- Enter submits Add Item, Add Record, setup steps 1 and 3, the unlock password and both recover steps. Add Category has no form, so Enter there does nothing.
- Add Item, Add Record and Add Category each send a POST (201), a PUT for the real id (200), then one GET of the list. Editing a category sends one PUT and no GET. Every modal open also sends one `GET /protected/categories`, because the modal route mounts `EnsureDefaultCategory` again.
- Deletes that no journey drives. An item delete from a left swipe on the tile sends `DELETE /protected/items/<id>` (204) like the trash icon does (`smoke.sh` drives the swipe and the trash icon). A category with a live item gets 409, the toast "category still has items associated with it", and the dialog stays open. A delete confirmed 70 s after its confirm opened sends a token read at the click, whose `iat` is after the confirm opened, and gets 204. Clerk may refresh its cached token during the wait, so the `iat` is not always the click time.
- Records. A revealed Password stays shown after a Pin record is saved. Generate, then Autofill, fills Value. With `PUT /protected/records/*` aborted, a create with a built-in type shows the "Not fully saved" toast and a red "Couldn't decrypt" tile with no buttons, and saving it again fixes it.
- An unreadable item's tile opens its page with the `h1` "Couldn't decrypt". Its edit icon opens Update Item with an empty name.
- Modal state. Every Update modal's `history.state.usr` is `{ previousLocation: { pathname, search, hash }, modal: { kind: 'edit', id } }`. After a reload locks the vault, walking back through all 33 history entries finds no name or value the app wrote. A crafted entry with a missing row, a malformed `modal` or the old `{ previousLocation, record }` shape closes to the page under it. One whose `previousLocation` doesn't parse shows "Page not found", not a blank page.
- Auth. Signed out, `/profile`, `/categories` and `/items/<id>` land on `/` with "Sign in to Vault". `signout.sh` signs out from `/items/<id>` and from `/categories`. On a locked vault, `/categories` and `/items/<id>` go to `/unlock?next=...` and come back after unlock. With no bundle, `/items/<id>` lands on `/setup`.
- Tokens and isolation. In a HAR across B's sign-in after A's sign-out, every `/protected` request (4 when B only signs in and loads the dashboard) carries a Bearer token whose `sub` is B's, the first `GET /protected/keys` included, and none gets 401. B opening A's `/items/<id>` gets a 404 for its records and sees `No records yet!` with none of A's names or values.
- With `PUT /protected/keys/password` aborted, recover step 2 shows one toast, "Couldn't save your new password. Try again.", and stays on step 2.
- PR 7's verifier also showed, on 2026-12-13, that a copy still writes and toasts when `navigator.permissions.query` rejects (as in Safari), that `+` bounces at the list bottom at 110% and 125% zoom, and that a new toast renders only `ToastProvider`, `Toast` and the new tile. The script is in PR 7's evidence comment.
- A version 1 row (inserted with `psql`, because the API answers 409 to a version 1 write) shows "Couldn't decrypt" on the dashboard, the categories page and the item page, with no console error and no write. PR 42's verifier drove this on 2026-12-13 with a one-off script that is not part of this skill.
- The verify scripts `crypto/needles.ts` and `keys-recover/check-rows.ts` parse what they read with zod, so a malformed bundle or row fails at the parse. `tsconfig.node.json` type-checks them, and `yarn eslint .` lints them.
- Clerk's sign-in sometimes stalls at "You need to send a verification code before attempting to verify." after a vite restart in the same browser session. Reload the page (`ab open $APP/`) and rerun.
