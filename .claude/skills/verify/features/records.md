# Records

An item's page lists its records, the actual secrets (password, PIN, username and so on). Users add records with a type and value, generate a password, show or hide and copy a value, and edit or delete records.

Unit tests: `src/utils/functions/rows.test.ts` (sealing, an unreadable record, a type outside `BuiltInRecordType`, a record with a type of your own, the update body), `src/utils/functions/recordTypes.test.ts` and `src/services/responses.test.ts`. End to end: `journeys/smoke.sh`.

## Sub-features

- `records-list` lists the item's records, or "No records yet!".
- `records-add` adds a record through `+` and the Add Record modal (Type, Value).
- `records-generate`: while Type is Password, `Generate` opens a sheet with a generated password. `Re-generate` makes a new one, and `Autofill` puts it in Value.
- `records-toggle` shows or hides the value of a Password, a Pin or a hidden type of your own, hidden by default. Other types show their value with no toggle. The page keeps only the ids the user revealed, so a revealed value stays shown after another record is saved and the list refetches. It drops an id once its record stops being hidden.
- `records-copy` copies a value to the clipboard and shows the toast "Content copied to clipboard!". It calls `navigator.clipboard.writeText` with no permission query first, because Safari and Firefox reject a `clipboard-write` query. A failed write shows an error toast.
- `records-edit` and `records-delete` update or delete a record (Update Record modal).
- `records-encrypted` seals name and value in the browser (see "Encryption" below).

## How to get to it (user POV)

- Dashboard → click an item tile → `/items/<base64 id>`.

## Driving it with agent-browser

Preconditions:

- Signed in as A with at least one item (add one per `items.md`). You are on that item's page.

- **Add.** On the item page click `ab find role button click --name 'Add record'` (the page's other round button is `Back`). `Add Record` opens. Pick a Type, fill Value (`ab find label Value fill ...`) with a unique secret, and click `Save` (`--exact`) or press Enter in Value. Expect `POST /protected/records 201` then `PUT /protected/records/<id> 200`, and the record tile shows.
- **Stored encrypted.** Run `docker exec vault-verify-pg psql -U vault -d vault -tAc "select enc_version, name, value from records order by id desc limit 1"`. `enc_version` is 2, and neither the record type nor the value equals what you typed.
- **Read-back.** Run `ab reload`, then `scripts/unlock.sh <a|b>`. The record still shows its value.
- **Show and copy.** A tile has three kinds of button, each named for its record: `<type>` opens Update Record, `Show <type>` (a toggle with `aria-pressed`, hidden types only) reveals the value, and `Copy <type>` copies it. An unreadable tile has only the open button, named `Couldn't decrypt`. Two records of one type share names, so pick by `ab snapshot -i` ref. Copy shows the toast "Content copied to clipboard!".
- **Delete.** Open the record (its tile), and in Update Record click the trash icon (`ab find role button click --name 'Delete <type>' --exact`), wait for `Are you sure?`, then `ab find role button click --name Delete --exact`. Expect `DELETE /protected/records/<id> 204`, no refetch, the modal closed, and `No records yet!` when it was the last one. The row gets `deleted_at`.
- **Other user.** Sign out, sign in as B, and open the same `/items/<base64 id>` URL (unlock if asked). `GET /protected/records?itemId=<id>` gets 404, a toast shows, and the page reads `No records yet!` with no item name and no secret value.
- **Proof.** Screenshots of the modal, the item page after save, and B's view, plus the DB line.

## Encryption

- Create and edit send `enc_version: 2` with `name` (the record type) and `value` sealed by the browser, and `record_type_id`: null for a built-in type. A create is `POST /protected/records` sealed for row `pending`, then `PUT /protected/records/<id>` sealed for the real id. The UI reports success only after the PUT.
- A record that fails to decrypt (a failed second step, or a wrong key) shows "Couldn't decrypt" with no value, no show or copy buttons, and a hint to open it and enter it again. To force the failed second step, run `ab network route '**/protected/records/*' --abort` before a create (the list's `GET /protected/records?itemId=` doesn't match it), then `ab network unroute`. The tile is styled as an error: a red-50 background with a red-200 ring, a warning icon, and the label and hint in red. Saving it re-seals it.
- A record's type is built in, named by its sealed `name`, or one of your own, named by `record_type` on the read. A record with your own type sends its `record_type_id` and seals `Pin` as its `name` on every write, so an app that predates your types still hides the value. `recordTypeLabel` and `isValueHidden` in `src/utils/functions/recordTypes.ts` are the only places that read which type it is to name or hide it.
- A record whose type name won't decrypt keeps a white tile, with "Couldn't decrypt" in red as its name and the value hidden. Show and Copy still work (`Show Couldn't decrypt`, `Copy Couldn't decrypt`).
- The form's Type list holds the eight built-in types, then yours, which you can also rename and delete there (see [Record types](./record-types.md)). A record with your own type that won't decrypt keeps that type, so its form opens on it and a save sends its id. A built-in type opens as Password, because its name is in the part that won't decrypt.
- A record whose decrypted name is outside `BuiltInRecordType` (only another client writes one) stays in the list and opens as a `Secret`: `openRecord` in `src/utils/functions/rows.ts` parses the name with a fallback, so the row is neither hidden nor a crash. `src/utils/functions/rows.test.ts` covers it. `GET /protected/records` returns only the item's `id`, `name` and `enc_version` beside its `records`, and `WireRecordsByItemSchema` says so.
- A version 1 record fails to unseal and shows as "Couldn't decrypt", like any other record that won't open.
- `journeys/smoke.sh` drives add, edit, delete, reload and unlock, and the failed second step for a record with a type of your own.

## Gotchas

- Driven by `journeys/smoke.sh`: add, edit, delete, read-back after reload and unlock, the tile's `Password`, `Show Password` and `Copy Password` buttons (Show reveals the value, Copy raises the toast), and opening the Generate menu. Hand drives (SKILL.md's Known baseline): Re-generate and Autofill, a revealed value kept after another save, and B opening A's item page.
- The base64 in the URL is `btoa(<item id>)`, so `/items/MQ==` is item 1. `itemPath` and `parseItemId` in `src/utils/functions/items.ts` build and read it, and the record modal takes the item id from it too. A param that isn't the base64 of a positive integer, such as `/items/%25%25` or `/items/YWJj`, shows the "Page not found" screen. Vite's dev server answers a raw `/items/%%` with its own "URI malformed" page before the app loads, so drive the encoded form.
- The Update Record modal's `history.state.usr` is `{ previousLocation: { pathname, search, hash }, modal: { kind: 'edit', id } }`, and Add Record's `modal` is `{ kind: 'create' }`. The modal reads the record from the query cache by id. A modal entry whose record isn't cached, or whose `modal` doesn't parse, closes to the page under it instead of showing an empty form. One whose `previousLocation` doesn't parse shows "Page not found".
- The API answers B with `404 {"message":"not found"}` for A's item (checked on 2026-12-08 with `api.sh b good GET "/records?itemId=<A's item>"`). The frontend shows a global error toast.
- `ab clipboard read` fails with "Read permission denied" in this harness, so the toast is the check that copy ran.
