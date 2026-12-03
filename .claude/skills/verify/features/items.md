# Items

The dashboard lists the signed-in user's items (for example a site or an account) as tiles with a category badge and created date. Users add, rename, re-categorise and delete items, search by name, sort, and filter by category.

## Sub-features

- `items-list` shows the user's items, or "No items yet!" when there are none.
- `items-add` adds an item through the `+` button and the Add Item modal.
- `items-edit` renames or re-categorises an item through the tile's edit icon (Update Item modal).
- `items-delete` deletes an item from the Update Item modal's trash icon, or by swiping a tile, then confirms.
- `items-search` filters by name through the header search icon.
- `items-sort` and `items-filter` sort with the `Sort` chip and filter with the category chip (`All`).
- `items-open` opens an item: clicking a tile goes to `/items/<base64 id>`.

## How to get to it (user POV)

- Sign in. The dashboard at `/` is the home screen (footer home icon).

## Driving it with agent-browser

Preconditions:

- Signed in as A (`scripts/signin.sh a`, which also finishes key setup), with the dashboard ready (`wait_js "$JS_DASHBOARD_READY"`).

- **Add.** Run `ab click 'button.rounded-full'`. The heading `Add Item` and a `form input` appear. Run `ab fill 'form input' fe-verify-<epoch>` and `ab find role button click --name Save --exact`. The path returns to `/`, the tile shows the name, and `ab network requests --filter /protected/items` shows `POST ... 201`.
- **Edit.** Click the tile's edit icon (find it with `ab snapshot -i -c`; it is the unlabeled button inside the tile). `Update Item` opens with the name filled in. Change it and Save. Expect `PUT /protected/items/<id> 200`, and the tile shows the new name after `ab reload` and `scripts/unlock.sh a`.
- **Delete.** In Update Item, click the trash icon, then confirm in the dialog. Expect `DELETE /protected/items/<id>`, the tile is gone after reload and unlock, and the DB row has `deleted_at` set.
- **Search.** Click the header search icon (first button in the header), type part of a name, and wait for the debounce. Only matching tiles remain. A miss shows `No search results found for <phrase>`.
- **Proof.** Screenshot before and after each step, plus a DB read: `docker exec vault-verify-pg psql -U vault -d vault -c "select id,name,category_id,deleted_at from items where name like 'fe-verify-%'"`.

## Gotchas

- Only `items-add` has been driven (inside `journeys/cross-user.sh`). Edit, delete, search, sort and filter are mapped from source and unproven. Prove each one before you rely on it, and fix this file if it's wrong.
- The dashboard always prepends a client-side "Default" category with id 1. A new item defaults to `category_id: 1`, and the API answers 404 unless A owns a category with that id. On a fresh database, create a category first (`journeys/cross-user.sh` does, through the API) and pick it in the modal's category select.
- The `+` button is disabled while items or categories are loading. Wait for `$JS_DASHBOARD_READY` before clicking.
- The edit and search icons have no accessible names.
