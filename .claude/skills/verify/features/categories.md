# Categories

Users group items into coloured categories. The Categories page lists a built-in "Default" plus the user's own categories. Users add, rename, recolour and delete them, and the dashboard's filter chip and item badges use them.

## Sub-features

- `categories-list` lists "Default" plus the user's categories.
- `categories-add` adds a category through `+` and the Add Category modal (Name, Color).
- `categories-edit` and `categories-delete` work through the Update Category modal.
- `categories-on-dashboard` puts a new category in the dashboard's category chip and item modal select.
- `categories-encrypted` seals the name in the browser (see "Encryption" below).

## How to get to it (user POV)

- Footer profile icon → `Categories` → `/categories`.

## Driving it with agent-browser

Preconditions:

- Signed in as A, on `/profile`.

- **Open.** Run `ab find role button click --name Categories`. The path becomes `/categories` and `Default` is listed.
- **Add.** Two `button.rounded-full` (back, then `+`). Click the `+` ref from `ab snapshot -i -c`. `Add Category` opens. Fill Name with `fe-verify-cat-<epoch>`, pick a colour, and Save (`--exact`). Expect `POST /protected/categories 201`, and the row is listed.
- **Used on dashboard.** Go home, open the `All` chip, and confirm the new category is an option.
- **Other user.** Sign out, sign in as B, and open `/categories`. Only `Default` (and B's own) are listed.
- **Proof.** Screenshots plus `docker exec vault-verify-pg psql -U vault -d vault -c "select id,name,color,clerk_user_id from categories"`.

## Encryption

- Create and edit send `enc_version: 2` and a `name` sealed by the browser. The colour stays plain. A create is `POST /protected/categories` sealed for row `pending`, then `PUT /protected/categories/<id>` sealed for the real id, and the modal closes after the PUT.
- A category that fails to decrypt is listed as "Couldn't decrypt", and its dashboard badge reads `?`. Opening it shows an empty name, and saving it again fixes it.
- A version 1 category shows its stored name and becomes version 2 on edit.
- `journeys/records.sh` drives create, edit, reload and unlock, and the version 1 edit.

## Gotchas

- Driven by `journeys/records.sh`: add, edit, version 1 edit, read-back. Delete is mapped from source and unproven.
- "Default" (id 1) exists only in the client. It has no DB row and can't be edited or deleted.
- The colour picker swatches have no labels. Pick one by ref from the snapshot.
