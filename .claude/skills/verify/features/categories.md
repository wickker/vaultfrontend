# Categories

Users group items into coloured categories. Every user owns a real "Default" category, created in the browser by `EnsureDefaultCategory` the first time an unlocked user with no live category opens a signed-in route, which is just after setup. The Categories page lists it with the user's own categories. Users add, rename, recolour and delete them, and the dashboard's filter chip and item badges use them.

Unit tests: `src/utils/functions/defaultCategory.test.ts` and `src/utils/functions/rows.test.ts`. End to end: `journeys/smoke.sh`.

## Sub-features

- `categories-list` lists the user's categories, which include their own "Default".
- `categories-default` creates one real "Default" (yellow, version 2) for a user who has no live category, just after setup and on any later load. See "Default category" below.
- `categories-add` adds a category through `+` and the Add Category modal (Name, Color).
- `categories-edit` and `categories-delete` work through the Update Category modal.
- `categories-on-dashboard` puts a new category in the dashboard's category chip and item modal select.
- `categories-encrypted` seals the name in the browser (see "Encryption" below).

## How to get to it (user POV)

- Footer profile icon → `Categories` → `/categories`.

## Driving it with agent-browser

Preconditions:

- Signed in as A, on `/profile`.

- **Open.** Run `ab find role button click --name Categories`. The path becomes `/categories` and `Default` is listed once.
- **Add.** Click `+` with `ab find role button click --name 'Add category'`. `Add Category` opens. Fill Name (`ab find label Name fill fe-verify-cat-<epoch> --exact`, `fill_label` in `lib.sh`), pick a colour, and Save (`--exact`). Enter doesn't save, because this modal has no form. Expect `POST /protected/categories 201`, `PUT /protected/categories/<id> 200`, then a `GET /protected/categories` refetch, and the row is listed.
- **Edit.** The row's edit button is named `Edit <category name>` (`ab find role button click --name 'Edit <name>' --exact`, which is what `click_edit_for` in `journeys/smoke.sh` runs). Rename and Save. Expect one `PUT /protected/categories/<id> 200` and no refetch.
- **Delete.** Click the row's edit button, and in Update Category click the trash icon (`ab find role button click --name 'Delete <name>' --exact`), wait for `Are you sure?`, then `ab find role button click --name Delete --exact`. An empty category gets `DELETE /protected/categories/<id> 204` and no refetch, and both the dialog and the modal close. A category with a live item gets 409, the toast reads "category still has items associated with it", and the dialog stays open. Its `Cancel` has the same name as the modal's `Cancel` behind it, so click it inside `#modal-confirm-delete`.
- **Used on dashboard.** Go home, open the `All` chip, and confirm the new category is an option.
- **Other user.** Sign out, sign in as B, and open `/categories`. Only B's own `Default` (and B's other categories) are listed.
- **Proof.** Screenshots plus `docker exec vault-verify-pg psql -U vault -d vault -c "select id,name,color,clerk_user_id from categories"`.

## Encryption

- Create and edit send `enc_version: 2` and a `name` sealed by the browser. The colour stays plain. The API stores any colour string, so `WireCategorySchema` shows a stored colour outside `CategoryColor` as the default yellow instead of failing the whole list (`src/services/responses.test.ts`). A create is `POST /protected/categories` sealed for row `pending`, then `PUT /protected/categories/<id>` sealed for the real id, and the modal closes after the PUT.
- A category that fails to decrypt is listed as "Couldn't decrypt", and its dashboard badge reads `?`. Opening it shows an empty name, and saving it again fixes it.
- A version 1 category fails to unseal and shows as "Couldn't decrypt", like any other category that won't open.
- `journeys/smoke.sh` drives create, edit, delete, reload and unlock.

## Default category

- `EnsureDefaultCategory` (`src/components/commons/KeysRequired/`) runs when an unlocked user opens any signed-in route. `ensureDefaultCategory` (`src/utils/functions/defaultCategory.ts`) reads `GET /protected/categories` fresh, creates nothing when the list has a row, and otherwise creates one "Default" through the normal create path (POST for row `pending`, then PUT). One creation runs at a time per tab, so a re-render or a second mount joins it. Two tabs can still race in the window between the read and the POST.
- `journeys/smoke.sh` drives it: after setup A has one live category (version 2, `#F4C578`, name ciphertext), saves an item to it, and after two reloads still has one. B gets its own. Every item request carries a category id the sender owns.
- The dashboard's `+` stays disabled until the user has a category. `$JS_DASHBOARD_READY` includes that, so a script that waits for it never clicks a disabled button.

## Gotchas

- Driven by `journeys/smoke.sh`: add, edit, delete of an empty category, read-back. The 409 for a category that still has an item is a hand drive (SKILL.md's Known baseline).
- "Default" is an ordinary category row. It can be renamed or deleted like any other. A user who deletes every category gets a new "Default" the next time the dashboard or any modal opens, or on a reload. Moving between `/categories` and `/profile` doesn't create it, because they share one layout route.
- The colour picker is a `group` named `Color`. Each swatch is a button named for its colour (`Purple`, `Red`, `Orange`, `Yellow`, `Lime`, `Green`, `Aqua`, `Indigo`) with `aria-pressed` for the chosen one.
- The Update Category modal's `history.state.usr` is `{ previousLocation: { pathname, search, hash }, modal: { kind: 'edit', id } }`. The modal reads the category from the query cache by id. A modal entry whose category isn't cached, or whose `modal` doesn't parse, closes to the page under it instead of showing an empty form. One whose `previousLocation` doesn't parse shows "Page not found".
- The list keeps the API's order, which sorts by the stored name, and that is ciphertext (`ORDER BY name` in `../vault/db/queries/categories.sql`). Rows are not alphabetical, and a refetch can reorder them. An edit updates its row in place. Find a row by its name, never by its position.
- During any refetch, such as the one after an Add, the page swaps the rows for a spinner and disables `Add category`. Wait for `$JS_CATEGORIES_READY`, not only for the text.
- Every modal open sends one `GET /protected/categories`, because the modal route mounts `KeysRequired` and with it `EnsureDefaultCategory`. Expect it in the network log before the modal's own requests.
