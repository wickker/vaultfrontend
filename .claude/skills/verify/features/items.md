# Items

The dashboard lists the signed-in user's items (for example a site or an account) as tiles with a category badge and created date. Users add, rename, re-categorise and delete items, search by name, sort, and filter by category.

Unit tests: `src/utils/functions/items.test.ts` (sorting, searching, filtering, the item path) and `src/utils/functions/rows.test.ts` (sealing). End to end: `journeys/smoke.sh`.

## Sub-features

- `items-list` shows the user's items, or "No items yet!" when there are none.
- `items-add` adds an item through the `+` button and the Add Item modal.
- `items-edit` renames or re-categorises an item through the tile's edit icon (Update Item modal).
- `items-delete` deletes an item from the Update Item modal's trash icon, or by swiping a tile, then confirms.
- `items-search` filters by name through the header search icon.
- `items-sort` and `items-filter` sort with the `Sort` chip and filter with the category chip (`All`).
- `items-open` opens an item: clicking a tile goes to `/items/<base64 id>`.
- `items-encrypted` seals the name in the browser (see "Encryption" below).

## How to get to it (user POV)

- Sign in. The dashboard at `/` is the home screen (footer home icon).

## Driving it with agent-browser

Preconditions:

- Signed in as A (`scripts/signin.sh a`, which also finishes key setup), with the dashboard ready (`wait_js "$JS_DASHBOARD_READY"`).

- **Add.** Run `ab find role button click --name 'Add item'`. The dialog `Add Item` opens. Run `ab find label Name fill fe-verify-<epoch>` and `ab find role button click --name Save --exact`, or press Enter in the field. The path returns to `/`, the tile shows the name, and `ab network requests --filter /protected/items` shows `POST ... 201`, `PUT /protected/items/<id> 200`, then a `GET /protected/items?order_by=name_asc` refetch.
- **Edit.** Click the tile's edit icon, `ab find role button click --name 'Edit <item name>' --exact`. (The tile's other button, named by the item's name, opens the item page.) `Update Item` opens with the name filled in. Change it and Save. Expect `PUT /protected/items/<id> 200`, and the tile shows the new name after `ab reload` and `scripts/unlock.sh a`.
- **Delete (trash).** In Update Item, click the trash icon (`ab find role button click --name 'Delete <item name>' --exact`), wait for `Are you sure?`, then `ab find role button click --name Delete --exact`. Expect `DELETE /protected/items/<id> 204`, the tile gone at once, and `deleted_at` set on the item row. `smoke.sh` checks these. To check it after a reload too, run `ab reload` and `scripts/unlock.sh a`.
- **Delete (swipe).** Drag the tile left more than 140 px with `ab mouse move <center>`, `ab mouse down`, a few `ab mouse move` steps to about 220 px left, `ab mouse up`. `Are you sure?` opens about 500 ms later, unless you drag back under 140 px first. Confirm as above, with the same request and result.
- **Search.** Click the header search icon (`ab find role button click --name Search`), type part of a name, and wait more than 1 second (the debounce is 1000 ms). Only matching tiles remain. A miss shows `No search results found for <phrase>`.
- **Delete after a wait.** Start a HAR (`ab network har start`), open the delete confirm by swiping, wait 70 s (Clerk's dev tokens last 60 s), then click Delete and stop the HAR. Expect `DELETE /protected/items/<id> 204`. Decode the middle part of the `Authorization` JWT (base64url JSON): its `iat` is after the moment the confirm opened and at most 60 s before the click. Before PR 4 the token was taken when the tile rendered, so this sent an expired token and got 401.
- **Proof.** Screenshot before and after each step, plus a DB read: `docker exec vault-verify-pg psql -U vault -d vault -c "select id,enc_version,category_id,deleted_at from items where clerk_user_id='<A>'"`. Names are ciphertext, so filter by owner, not by name.

## Encryption

- Every create and edit sends `enc_version: 2` and a `name` sealed with the in-memory vault key (`src/utils/functions/rows.ts`). The DB column holds ciphertext, never the typed name.
- A create is two requests. `POST /protected/items` carries the name sealed for row `pending`, then `PUT /protected/items/<id>` carries it sealed for the real id. The UI reports success only after the PUT. If the PUT fails, an error toast says "Not fully saved. Find “Couldn't decrypt” in the list, open it and save again." and the tile reads "Couldn't decrypt". Clicking that tile opens its page with the `h1` "Couldn't decrypt". Its edit icon opens Update Item with an empty name, and saving it again fixes it.
- Reads decrypt version 2 rows in the browser. A version 1 row, whose name is plaintext, fails to unseal and shows as "Couldn't decrypt" like any other row that won't open. Production holds none, and the API answers 409 to a version 1 write. `src/utils/functions/rows.test.ts` covers the unreadable case.
- Search, sort and the category filter run on the decrypted list in the browser. They send no request, so a check for them is "no `/protected/items` line after the action".
- `journeys/smoke.sh` drives all of this except the version 1 row and opening the unreadable tile's page, including the failed second step (`ab network route '**/protected/items/*' --abort`), the unreadable tile's edit icon and deleting an item from Update Item.

## Gotchas

- Driven by `journeys/smoke.sh`: add, edit, search, sort, filter, the failed second step and delete from the trash icon. The journey also swipes a tile with a finger: back within 500 ms, Cancel, then Delete. The 70 s delete and opening an unreadable tile's page are hand drives (SKILL.md's Known baseline).
- Every tile has a "Delete" label behind it (the swipe background). It is `aria-hidden`, so it is not in the accessibility tree and no role locator finds it, but `find text Delete` still matches the DOM text. Use `find role button click --name Delete --exact`, which only matches the dialog's button.
- The Sort and category chips are buttons (`find role button click --name Sort --exact`) with `aria-haspopup=dialog` and `aria-expanded`. Their menu is a dialog named `Sort` or `Category` holding a listbox, and its options are `role=option` (`find role option click --name 'Name (desc)' --exact`), not buttons. Wait for the menu's `[role=dialog]` before clicking an option, as `chip` in `lib.sh` does. The browser runs with reduced motion, so no sleep is needed.
- The Update Item modal's `history.state.usr` is `{ previousLocation: { pathname, search, hash }, modal: { kind: 'edit', id } }`. The modal reads the item from the query cache by id. A modal entry whose item isn't cached, or whose `modal` doesn't parse, closes to the page under it instead of showing an empty form. One whose `previousLocation` doesn't parse shows "Page not found". Add Item's `modal` is `{ kind: 'create', categoryId }`, and both read the category list from the cache.
- A new item takes the category the dashboard filter is on. With the filter on `All` it takes the user's category named "Default", or the first category when there is none by that name. Every user has a real "Default" after setup (see [Categories](./categories.md)). To pick another category, click the modal's select, a button named `Category <value>` (`click_part button Category`), and then the category's `option` by name, as `pick_category` in `smoke.sh` does.
- The `+` button bounces while the list is scrolled to its bottom, within 1 px, so a zoomed page also counts.
- The `+` button is disabled while items or categories are fetching, a background refetch included, and while the user has no category. Search and both chips are disabled while either list is fetching, but not for having no category. Wait for `$JS_DASHBOARD_READY` before clicking.
