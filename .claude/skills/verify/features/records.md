# Records

An item's page lists its records, the actual secrets (password, PIN, username and so on). Users add records with a type and value, generate a password, show or hide and copy a value, and edit or delete records.

## Sub-features

- `records-list` lists the item's records, or "No records yet!".
- `records-add` adds a record through `+` and the Add Record modal (Type, Value).
- `records-generate` fills Value with a generated password (`Generate` in the modal).
- `records-toggle` shows or hides a value.
- `records-copy` copies a value to the clipboard and shows a toast.
- `records-edit` and `records-delete` update or delete a record (Update Record modal).

## How to get to it (user POV)

- Dashboard → click an item tile → `/items/<base64 id>`.

## Driving it with agent-browser

Preconditions:

- Signed in as A with at least one item (add one per `items.md`). You are on that item's page.

- **Add.** On the item page there are two `button.rounded-full`: back, then `+`. Take `ab snapshot -i -c` and click the `+` ref. `Add Record` opens. Pick a Type, fill Value with a unique secret, and click `Save` (`--exact`). Expect `POST /protected/records 201`, and the record tile shows.
- **Stored encrypted.** Run `docker exec vault-verify-pg psql -U vault -d vault -tAc "select value from records order by id desc limit 1"`. The value must not equal the plaintext you typed.
- **Read-back.** Run `ab reload`, then `scripts/unlock.sh <a|b>`. The record still shows its value.
- **Other user.** Sign out, sign in as B, and open the same `/items/<base64 id>` URL. B must see no records and no secret value. Check `ab network requests --filter /protected/records` for a non-2xx response.
- **Proof.** Screenshots of the modal, the item page after save, and B's view, plus the DB line.

## Gotchas

- Not yet driven end to end. Everything above is mapped from source. Prove it before you rely on it.
- The base64 in the URL is `btoa(<item id>)`, so `/items/MQ==` is item 1.
- The API rejects B with 500 (not 404) today, according to vault's known baseline. The frontend then shows a global error toast. That is expected until vault's ownership PR lands.
- Clipboard copy needs page focus in headless mode. Use `ab clipboard read` to check the copied text.
