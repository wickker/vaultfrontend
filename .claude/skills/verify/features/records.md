# Records

An item's page lists its records, the actual secrets (password, PIN, username and so on). Users add records with a type and value, generate a password, show or hide and copy a value, and edit or delete records.

## Sub-features

- `records-list` lists the item's records, or "No records yet!".
- `records-add` adds a record through `+` and the Add Record modal (Type, Value).
- `records-generate` fills Value with a generated password (`Generate` in the modal).
- `records-toggle` shows or hides a Password or Pin value, hidden by default. Other types show their value with no toggle.
- `records-copy` copies a value to the clipboard and shows the toast "Content copied to clipboard!".
- `records-edit` and `records-delete` update or delete a record (Update Record modal).
- `records-encrypted` seals name and value in the browser (see "Encryption" below).

## How to get to it (user POV)

- Dashboard → click an item tile → `/items/<base64 id>`.

## Driving it with agent-browser

Preconditions:

- Signed in as A with at least one item (add one per `items.md`). You are on that item's page.

- **Add.** On the item page there are two `button.rounded-full`: back, then `+`. Take `ab snapshot -i -c` and click the `+` ref. `Add Record` opens. Pick a Type, fill Value with a unique secret, and click `Save` (`--exact`). Expect `POST /protected/records 201` then `PUT /protected/records/<id> 200`, and the record tile shows.
- **Stored encrypted.** Run `docker exec vault-verify-pg psql -U vault -d vault -tAc "select enc_version, name, value from records order by id desc limit 1"`. `enc_version` is 2, and neither the record type nor the value equals what you typed.
- **Read-back.** Run `ab reload`, then `scripts/unlock.sh <a|b>`. The record still shows its value.
- **Delete.** Open the record (its tile), and in Update Record click the trash icon (`ab click 'button:has(> svg.text-app-danger)'`), wait for `Are you sure?`, then `ab find role button click --name Delete --exact`. Expect `DELETE /protected/records/<id> 204`, no refetch, the modal closed, and `No records yet!` when it was the last one. The row gets `deleted_at`.
- **Other user.** Sign out, sign in as B, and open the same `/items/<base64 id>` URL (unlock if asked). `GET /protected/records?itemId=<id>` gets 404, a toast shows, and the page reads `No records yet!` with no item name and no secret value.
- **Proof.** Screenshots of the modal, the item page after save, and B's view, plus the DB line.

## Encryption

- Create and edit send `enc_version: 2` with `name` (the record type) and `value` sealed by the browser. A create is `POST /protected/records` sealed for row `pending`, then `PUT /protected/records/<id>` sealed for the real id. The UI reports success only after the PUT.
- A record that fails to decrypt (a failed second step, or a wrong key) shows "Couldn't decrypt" with no value, no show or copy buttons, and a hint to open it and enter it again. The tile is styled as an error: a red-50 background with a red-200 ring, a warning icon, and the label and hint in red. Saving it re-seals it.
- A record whose decrypted name is outside `RecordType` (only another client writes one) stays in the list and opens as a `Secret`: `openRecord` in `src/utils/functions/rows.ts` parses the name with a fallback, so the row is neither hidden nor a crash. `src/utils/functions/rows.test.ts` covers it. `GET /protected/records` returns only the item's `id`, `name` and `enc_version` beside its `records`, and `WireRecordsByItemSchema` says so.
- A version 1 record fails to unseal and shows as "Couldn't decrypt", like any other record that won't open.
- `journeys/records.sh` drives add, edit, reload and unlock.

## Gotchas

- Driven by `journeys/records.sh`: add, edit, read-back after reload and unlock. No journey deletes a record or opens another user's item page. Both were driven by hand on 2026-12-13 (see SKILL.md's Known baseline).
- The base64 in the URL is `btoa(<item id>)`, so `/items/MQ==` is item 1. The record modal takes the item id from that URL.
- The Update Record modal's `history.state` is `{ kind: 'edit', id }` and the page path. The modal reads the record from the query cache by id. A modal entry whose record isn't cached, or whose state doesn't parse, closes to the page under it instead of showing an empty form.
- The API answers B with `404 {"message":"not found"}` for A's item (checked on 2026-12-08 with `api.sh b good GET "/records?itemId=<A's item>"`). The frontend shows a global error toast.
- Clipboard copy needs page focus in headless mode. Use `ab clipboard read` to check the copied text.
