# Record types

A user can name record types of their own beside the eight built-in ones. The Type list in the record form shows them under "Your types", and "New type" adds one in the same sheet. No screen renames or deletes a type yet.

Unit tests: `src/utils/functions/recordTypeName.test.ts` (the name rules), `src/utils/functions/rows.test.ts` and `src/services/responses.test.ts`. End to end: `journeys/smoke.sh`.

## Sub-features

- `types-list` lists your types in name order. While they load a spinner shows, and a failed load shows "Couldn't load your types." with Retry and no toast. "New type" stays off until they load.
- `types-add` adds a type from a name and a "Hide value" switch, on by default. The name is cleaned and title-cased, and refused when blank, over 30 characters, without a letter or number, or one you have. For one you have, the button reads "Use <name>" and picks it.
- `types-partial`: a failed second save step lists the type as "Couldn't decrypt", which can't be picked.
- `types-record`: a record keeps its own type while you edit it, even when that type is deleted or the record itself won't decrypt.

## How to get to it (user POV)

- An item's page → `Add record`, or open a record → the Type field → `New type`.

## Driving it with agent-browser

Preconditions:

- Signed in as A, on an item's page.

- **Add.** Open `Add record`, click `button "Type Password"`, wait for `New type` to be enabled and click it. `find label Name fill <text>`, then `find role button click --name 'Add type' --exact` or press Enter. Expect `POST /protected/record-types 201` then `PUT /protected/record-types/<id> 200`, the sheet closed, the type in the Type field and the cursor in Value.
- **Stored encrypted.** `docker exec vault-verify-pg psql -U vault -d vault -tAc "select enc_version, is_hidden, name from record_types order by id desc limit 1"`. `enc_version` is 2 and `name` is not what you typed.
- **Failures.** `net_fail_start GET /protected/record-types <log>` before the form opens on a freshly unlocked app, `net_fail_start POST /protected/record-types <log>`, or `net_fail_start PUT '/protected/record-types/*' <log>`. A fourth argument, in ms, holds the request instead, for the spinners.
- **Delete, by API.** `api.sh a good DELETE /record-types/<id>`, then reload and unlock. A record that uses it keeps the name, and no row of its Type list is ticked.
- **Proof.** `smoke.sh` saves one screenshot per state, named by its frame in `record-types-hifis.html` (`L1-a.png` and so on).

## Gotchas

- The sheet and the record form under it both have a `Cancel` and a `Close`. Use `click_last` for the sheet's.
- The sheet closes on a press on its own backdrop, not on a toast.
- The types are fetched each time the record form opens. A cached list shows while it refetches, so reload first to see the spinner or the load error.
- A 30-character name can overflow the Type field by less than a pixel, which `scrollWidth` rounds away. Measure the text with a `Range`.
- The phone keyboard behaviour (the sheet above the keyboard, and the keyboard staying up from Name to Value) is not covered here. Check it on an iPhone.
