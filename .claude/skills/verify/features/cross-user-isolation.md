# Cross-user isolation

Each user sees only their own items, records and categories. This must still hold when one user signs out and another signs in on the same device without a reload, because the SPA's query cache survives that switch.

Unit tests: `src/utils/functions/rows.test.ts` (a row opens only with the vault key and row id it was sealed for) `src/utils/functions/defaultCategory.test.ts`, and `src/services/tokenInterceptor.test.ts` (each request reads its token as it goes out). End to end: `journeys/smoke.sh`: A's DB owner and category checks after A's first item, then everything from A's own API listing and Bearer report on.

## Sub-features

- `iso-own-items` shows a user the items they created.
- `iso-other-items-hidden` hides those items from another user, both while the dashboard loads and after it settles.
- `iso-api` gives B's own API listing none of A's rows.
- `iso-records`, `iso-categories` and `iso-record-types` give the same guarantee for records, categories and record types. `smoke.sh` checks that B's `GET /record-types` is `[]` and B's Type list holds no type of A's, that B gets its own "Default" and that none of B's item requests carry A's category. B opening A's `/items/<id>` (a 404 and `No records yet!`) is a hand drive in SKILL.md's Known baseline.
- `iso-token`: every non-`OPTIONS` `/protected` request carries a Bearer token whose `sub` is the signed-in user's.

## How to get to it (user POV)

- A signs in, adds an item, and sees it on the dashboard.
- A goes to Profile → Logout. B signs in on the same tab and looks at the dashboard.

## Driving it with agent-browser

Preconditions:

- `doctor.sh` exits 0 and the browser is on `/`, on a fresh API database (`reset.sh`).

- **Run the journey.** Run `scripts/journeys/smoke.sh`. Exit 0 and a last line of `== result: PASS` mean every check passed.
- **What it does.** A signs in and finishes key setup (`signin.sh` runs `setup.sh`), A clicks `Add item`, types `fe-a-item-<epoch>-verify`, opens and closes the Category menu by keyboard and presses Enter in Name to save, with the modal's preselected "Default". B's item is saved with the mouse through `add_item`. The Category control's accessible name is its label plus its value, so the journey waits for `button "Category Default"` in `snapshot -i`, which proves the modal preselected Default. `smoke.sh` then runs its records, search, sort, filter and delete steps. It checks the DB row's `clerk_user_id` is A's id and its category is A's own version 2 "Default", and after two reloads and unlocks A still sees the item. Logout, then B signs in in the same tab (and finishes its own setup) while the script samples the page text every 0.2s, and at least 5 frames must have been sampled. A's names must never appear, the settled dashboard must not show them, A's rows in the DB must be unchanged, and `api.sh a good GET '/items?order_by=name_asc'` returns A's rows with no plaintext name while B's returns `[]` until B adds its own.
- **Proof.** `<evidence>/smoke.txt`, `smoke-a.har`, `smoke-b.har`, `smoke-a-bearer.txt` and `smoke-b-bearer.txt` (one `<status> <sub>` line per request, the `iso-token` evidence), `a-storage.json` and the `smoke-*.png` screenshots. A `smoke-b-LEAK-frame-<n>.png` appears only when a sampled frame showed A's names. `smoke-b-02-dashboard.png` shows "No items yet!" when B has no items.

## Gotchas

- Signing B in with a fresh `ab open` would reload the page and empty the query cache, hiding exactly the leak this journey exists to catch. Keep `signin.sh`'s no-reload behavior, and keep the tab on the same page between A signing out and B signing in.
- Items and categories use one query key each (`['items']`, `['categories']`). The browser filters, sorts and searches the full decrypted list, so the key no longer carries a search phrase. Records are keyed by item id, and record types have one key (`['record-types']`). Each key in `src/utils/constants/queryKeys.ts` is built with `queryOptions`, so `getQueryData` and `setQueryData` are typed, and the mutation hooks in `src/hooks/queries/` make every cache update. Locking or signing out clears these queries (`src/contexts/useVaultKeyContext/`), so B never sees A's decrypted rows in the cache. Because every browser row is ciphertext until the vault key opens it, an A row on B's screen would also need A's key.
- Every user gets a real "Default" category when setup finishes (see [Categories](./categories.md)), so the journey saves to it without creating one. The key-bundle query is keyed by Clerk user id, so B never inherits A's "has keys" answer from the cache.
- Every `/protected` request carries the signed-in user's token, read when the request is sent (`installTokenInterceptor` in `src/services/index.ts`, installed by `src/hooks/useTokenInterceptor.ts`). No component or hook holds a token, so a request can't send the previous user's. `smoke.sh` checks it from its HARs (`bearer_report` in the script): A's HAR is started before sign-in and B's before B signs in. Every non-`OPTIONS` `/protected` entry must carry `Authorization: Bearer ...`, the first `GET /protected/keys` included, and the `sub` in each JWT's middle segment (base64url JSON) must be the signed-in user's id from `../vault/.claude/skills/verify/scripts/token.sh ensure-users`, never the other's. No entry gets 401. `OPTIONS` preflights carry no token, by design, and agent-browser's HAR may not list them.
- Frame sampling is best effort: a flash shorter than about 0.2s can slip between samples. The settled-dashboard and API checks are the hard assertions.
- The DB and API checks count rows: A and B start with none. On a reused API with older rows for A or B they fail, so run `reset.sh` first (`run-all.sh` does).
