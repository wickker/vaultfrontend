# Record types

A user can name record types of their own beside the eight built-in ones. The Type list in the record form shows them under "Your types", and "New type" adds one in the same sheet. The edit icon beside one of yours opens Update Type, which renames it, changes Hide value and has the trash icon. Swiping its row left also deletes it.

Unit tests: `src/utils/functions/recordTypeName.test.ts` (the name rules), `src/utils/functions/recordTypes.test.ts` (the label and the hide rule), `src/utils/functions/rows.test.ts` and `src/services/responses.test.ts`. End to end: `journeys/smoke.sh`.

## Sub-features

- `types-list` lists your types in name order. While they load a spinner shows, and a failed load shows "Couldn't load your types." with Retry and no toast. "New type" stays off until they load, and while a type is being added.
- `types-add` adds a type from a name and a "Hide value" switch, on by default. The name is cleaned and title-cased, and refused when blank, over 30 characters, without a letter or number, or one you have. For one you have, the button reads "Use <name>" and picks it.
- `types-partial`: a failed second save step lists the type as "Couldn't decrypt", which can't be picked. Its edit icon opens Update Type with an empty name, and saving repairs it.
- `types-edit` changes the name and Hide value for every record of the type, under the same name rules, leaving the type's own name out of the duplicate check. The open item's records reload. A value you revealed is hidden again once Hide value is turned off and back on.
- `types-delete` asks first and says how many records use the type. Those records keep its name and hide setting, and can still be edited. A new record that had picked it goes back to Password. A saved record that had picked it without saving goes back to its own type.
- `types-swipe`: past 140 px "Are you sure?" opens after 500 ms. Dragging back first cancels it, and so does Cancel. Built-in types don't swipe.
- `types-record`: a record keeps its own type while you edit it, even when that type is deleted or the record itself won't decrypt. A deleted type has no edit icon and no swipe. It isn't listed while it is picked, and is listed again once you pick another.

## How to get to it (user POV)

- An item's page → `Add record`, or open a record → the Type field → `New type`.

## Driving it with agent-browser

Preconditions:

- Signed in as A, on an item's page.

- **Add.** Open `Add record`, click `button "Type Password"`, wait for `New type` to be enabled and click it. `find label Name fill <text>`, then `find role button click --name 'Add type' --exact` or press Enter. Expect `POST /protected/record-types 201` then `PUT /protected/record-types/<id> 200`, the sheet closed, the type in the Type field and the cursor in Value.
- **Stored encrypted.** `docker exec vault-verify-pg psql -U vault -d vault -tAc "select enc_version, is_hidden, name from record_types order by id desc limit 1"`. `enc_version` is 2 and `name` is not what you typed.
- **Failures.** `net_fail_start GET /protected/record-types <log>` before the form opens on a freshly unlocked app, `net_fail_start POST /protected/record-types <log>`, or `net_fail_start PUT '/protected/record-types/*' <log>`. A fourth argument, in ms, holds the request instead, for the spinners.
- **Update.** `find role button click --name 'Edit <type>' --exact`, change Name or the switch, then click `Save`. The record form has its own `Save`, `Cancel` and, for a saved record of that type, a trash button of the same name, so use `click_last`. Expect one `PUT /protected/record-types/<id> 200`, then one `GET /record-types` and one `GET /records` for the open item.
- **Delete.** In Update Type click `Delete <type>`, then `Delete`. Expect `DELETE /protected/record-types/<id> 204` and the row's `deleted_at` set. A delete that finishes after you leave it changes nothing else on the screen. To see it, hold the request with `net_fail_start DELETE '/protected/record-types/*' <log> 5000`, tap `Delete`, press Escape three times and keep typing.
- **Swipe and double taps.** `node scripts/cdp/touch.mjs <cdp-port> down x y move x y up` drags with a finger, `tap x y` taps, and `shot <file>` takes a screenshot mid-gesture.
- **Delete, by API.** `api.sh a good DELETE /record-types/<id>`, then reload and unlock.
- **Proof.** `smoke.sh` saves one screenshot per state, named by its frame in `record-types-hifis.html` (`L1-a.png` and so on).

## Gotchas

- The New Type and Update Type sheets and the record form under them each have a `Cancel`. Use `click_last` for the sheet's. New Type has its own `Close` too, and Update Type has none.
- Leaving New Type or Update Type goes back to the list, whether by `Cancel`, Escape, New Type's `Close` or a press on the sheet's backdrop. From the list, the last three close the sheet. A press on a toast does neither.
- The edit buttons sit outside the listbox element, which owns your types' options with `aria-owns`.
- A draggable `motion` element never signs off from the `AnimatePresence` around it (motion 12.4.2). `YourTypeRow` gives each row its own, or the sheet stays in the page, invisible, after it closes.
- A finger tap timed against a dialog that is closing can land on the row under it. Aim "taps until gone" at the button element.
- The types are fetched each time the record form opens. A cached list shows while it refetches, so reload first to see the spinner or the load error.
- A 30-character name can overflow the Type field by less than a pixel, which `scrollWidth` rounds away. Measure the text with a `Range`.
- The phone keyboard behaviour (the sheet above the keyboard, and the keyboard staying up from Name to Value) is not covered here. Check it on an iPhone.
