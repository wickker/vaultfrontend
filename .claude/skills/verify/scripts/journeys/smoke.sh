#!/usr/bin/env bash
# What a signed-in user does with the vault. A signs in, creates, edits and deletes a category, an item and
# a record with the keyboard and the mouse, reloads and unlocks, and then B signs in on the same tab and
# must see none of it. Needs a fresh API database (reset.sh), because A and B must have no key bundle
# and the DB checks count A's rows.
#
# Every browser POST and PUT of a category, item or record must hold ciphertext with enc_version 2, and so
# must the DB rows. Setup gives each user a real "Default" category that item requests carry. A create is a
# POST then a PUT, and one whose second step fails must show "Couldn't decrypt" and be fixable by saving it
# again. Sort, filter and search run in the browser with no request. The HAR, console and storage hold no
# plaintext, and every /protected request carries a Bearer token whose sub is the signed-in user's.
# The keyboard and screen-reader rules (focus in and out of dialogs, Escape, Tab, the listbox keys, the
# switch, landmarks and names) are checked on the same screens, as they are used.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
begin smoke
HAR_A="$EV/smoke-a.har"; HAR_B="$EV/smoke-b.har"
trap 'ab network unroute >/dev/null 2>&1 || true' EXIT
tile_names() { edit_names; }
reload_unlock() {
  go_dashboard
  ab reload >/dev/null
  "$S/unlock.sh" a >/dev/null || die "A could not unlock after a reload"
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load after unlock"
}
# Back goes from an item to the dashboard and from /categories to /profile, and Home from /profile.
go_dashboard() {
  local path; path="$(js location.pathname)"
  [[ "$path" == / ]] && { wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open"; return 0; }
  wait_toast_gone 8 || true
  if [[ "$path" == /items/* || "$path" == /categories ]]; then click button Back; fi
  if [[ "$path" == /categories ]]; then wait_path /profile 10 || die "profile did not open"; fi
  if [[ "$(js location.pathname)" != / ]]; then click button Home; fi
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open"
}
go_profile() { click button Profile; wait_path /profile 10 || die "profile did not open"; }
go_categories() { go_dashboard; go_profile; click_part button Categories; wait_js "$JS_CATEGORIES_READY" 20 || die "categories did not open"; }
# Click the edit button of the row or tile whose name is $1: its accessible name is "Edit <name>".
click_edit_for() { click button "Edit $1" || die "no row for $1"; }
modal_open() { wait_dialogs "$1" 10 || die "$1 modal did not open"; }
save() { click button Save; }
waitfor_text() { wait_text "$1" "${2:-20}" || die "text never showed: $1"; }
# Pick a category in the Add Item modal. The select's accessible name is "Category <value>".
pick_category() {
  has_control button "Category $1" && return 0
  click_part button Category; wait_dialogs "Add Item|Category" 10 || die "category menu did not open"
  click option "$1"; wait_dialogs "Add Item" 10 || die "category menu did not close"
}
# settle: nothing is loading on the page the journey is on.
settle() {
  wait_dialogs "" 20
  case "$(js location.pathname)" in
    /) wait_js "$JS_DASHBOARD_READY" 20 ;;
    /categories) wait_js "$JS_CATEGORIES_READY" 20 ;;
    /items/*) wait_js "$JS_ITEM_READY" 20 ;;
  esac
}
sealed() { # sealed <table> <col> <needle-sql-literal>: no row holds the plaintext
  [[ "$(db "select count(*) from $1 where $2 = $3")" == 0 ]]
}
# confirm_delete <trash button name> <dialog under the confirm>: from an Update modal, click its trash and confirm.
confirm_delete() {
  click button "$1"; wait_dialogs "$2|Are you sure?" 10 || die "the delete confirm did not open"
  click button Delete; wait_dialogs "" 10 || die "the delete confirm did not close"
}
# Keyboard helpers.
press() { ab press "$1" >/dev/null; frames; }
# click_switch <label>: a real mouse click on the middle of that switch's visible track. The
# checkbox itself is visually hidden and another element covers its click point, so a click on
# it by name is refused. The page JS only reads where the track is.
click_switch() {
  local xy; xy="$(js "(() => { const r = [...document.querySelectorAll(\"label\")].find((l) => l.innerText.trim() === $(js_str "$1")).control.nextElementSibling.getBoundingClientRect(); return Math.round(r.x + r.width / 2) + \" \" + Math.round(r.y + r.height / 2) })()")"
  ab mouse move $xy >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
}
# The accessible name of the focused element, and the dialogs on the page.
focused() { js '(() => { const e = document.activeElement; return e?.getAttribute("aria-label") || e?.innerText?.trim() || e?.tagName })()'; }
in_dialog() { js '(() => { const d = [...document.querySelectorAll("[role=dialog]")].pop(); return Boolean(d && d.contains(document.activeElement)) })()'; }
dialogs() { js "$JS_DIALOGS"; }
# The names of the buttons in the main landmark, in tree order: the tile's own buttons, then the page's + button.
MAIN_BUTTONS='[...document.querySelectorAll("main button")].map((b) => b.getAttribute("aria-label") || b.innerText.trim()).join("|")'
# The text "Delete" sits in exactly one element, and that element is inside an aria-hidden subtree.
DELETE_HIDDEN='(() => { const els = [...document.querySelectorAll("*")].filter((e) => [...e.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim() === "Delete")); return els.length === 1 && els.every((e) => e.closest("[aria-hidden=true]") !== null) })()'
wait_dialogs_or_die() { wait_dialogs "$1" 10 || die "dialogs never read '$1' (now '$(dialogs)')"; frames; }
open_dialog_button() { ab find role button click --name "$1" --exact >/dev/null; }
tab_stays_inside() { # tab_stays_inside <Tab|Shift+Tab> <count>
  local i bad=0
  for ((i = 0; i < $2; i++)); do press "$1"; [[ "$(in_dialog)" == true ]] || bad=1; done
  [[ $bad == 0 ]]
}
# add_item <name> <shot name>: Add Item with the preselected Default, saved with the mouse.
add_item() {
  click button "Add item"
  wait_dialogs "Add Item" || die "Add Item modal did not open"
  fill_label Name "$1"
  wait_control button "Category Default" 10 || true
  check "the modal preselects Default (the Category control reads \"Category Default\")" 'has_control button "Category Default"'
  shot "$2" >/dev/null
  click button Save
  wait_dialogs "" 20 || die "Add Item did not close"
  waitfor_text "$1"; wait_js "$JS_DASHBOARD_READY" 20
}
# sent_category_ids <har>: the category ids the browser put in item POSTs and PUTs, comma-joined.
sent_category_ids() {
  jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/items"))) | .request.postData.text | fromjson | .category_id] | unique | join(",")' "$1"
}
# bearer_report <har>: one "<status> <sub>" line for every /protected request that is not a preflight, with the sub
# read from its Bearer token ("none" when the header is missing or is not a Bearer token).
bearer_report() {
  jq -r '.log.entries[] | select(.request.method != "OPTIONS" and (.request.url | test("^http://localhost:9000/protected"))) | [.response.status, ((.request.headers[] | select(.name | ascii_downcase == "authorization") | .value) // "none")] | @tsv' "$1" |
  while IFS=$'\t' read -r status auth; do
    sub=none
    if [[ "$auth" == "Bearer "* ]]; then
      p="$(cut -d. -f2 <<<"${auth#Bearer }" | tr '_-' '/+')"; while ((${#p} % 4)); do p+="="; done
      sub="$(base64 -d <<<"$p" 2>/dev/null | jq -r .sub 2>/dev/null || echo unreadable)"
    fi
    echo "$status $sub"
  done
}
# a_digest <user id>: a hash of every category, item and record row the user owns, deleted or not.
a_digest() {
  echo "$(db "select md5(string_agg(id::text || name || enc_version::text || coalesce(deleted_at::text, ''), ',' order by id)) from categories where clerk_user_id='$1'"):$(db "select md5(string_agg(id::text || name || enc_version::text || category_id::text || coalesce(deleted_at::text, ''), ',' order by id)) from items where clerk_user_id='$1'"):$(db "select md5(string_agg(id::text || name || value || coalesce(deleted_at::text, ''), ',' order by id)) from records where item_id in (select id from items where clerk_user_id='$1')")"
}

E="$(date +%s)"
ITEMA="fe-a-item-$E-verify"; CAT="fe-cat-$E-verify"; ITEM="fe-b-item-$E-verify"; REC="hunter2-$E-verify"
CAT2="fe-cat-edited-$E-verify"; ITEM2="fe-b-item-edited-$E-verify"; REC2="hunter3-$E-verify"
ITEMF="fe-partial-$E-verify"; ITEMF2="fe-partial-fixed-$E-verify"; ITEM_B="fe-b-default-$E-verify"
NEEDLES=("$ITEMA" "$CAT" "$ITEM" "$REC" "$CAT2" "$ITEM2" "$REC2" "$ITEMF" "$ITEMF2")

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id in ('$UA','$UB')")$(db "select count(*) from items where clerk_user_id in ('$UA','$UB')")$(db "select count(*) from categories where clerk_user_id in ('$UA','$UB')")" == 000 ]] || die "A or B already has keys, items or categories; run reset.sh"

log "== A signs in and finishes key setup; a real Default is created"
ab network har start --content text >/dev/null
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
wait_js "$JS_DASHBOARD_READY" 30 || die "A's dashboard did not load, or the + button stayed disabled"
log "[A] signed-in email: $(js 'window.Clerk.user.primaryEmailAddress.emailAddress')"
shot a-01-dashboard-after-setup >/dev/null
check "DB: A has exactly one live category" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null")" == 1 ]]'
ACAT="$(db "select id from categories where clerk_user_id='$UA' and deleted_at is null")"
log "[db] A's category: $(db "select id, enc_version, color, left(name, 20) from categories where id=$ACAT")"
check "DB: it is A's, version 2, yellow, and its name is ciphertext" '[[ "$(db "select enc_version||color||(name <> '"'Default'"')::text from categories where id=$ACAT")" == "2#F4C578true" ]]'

log "== landmarks and names on the dashboard"
check "one main landmark and a nav named Main" '[[ "$(js "document.querySelectorAll(\"main\").length + \"|\" + document.querySelector(\"nav\")?.getAttribute(\"aria-label\")")" == "1|Main" ]]'
check "the Home link is the current page" '[[ "$(js "document.querySelector(\"nav [aria-current=page]\")?.getAttribute(\"aria-label\")")" == Home ]]'
check "the toast container is a polite status region" '[[ "$(js "document.querySelector(\"#modal-toasts\")?.getAttribute(\"role\") + \"|\" + document.querySelector(\"#modal-toasts\")?.getAttribute(\"aria-live\")")" == "status|polite" ]]'

log "== Add Item: focus goes in, Escape closes it, focus returns to the + button"
open_dialog_button "Add item"; wait_dialogs_or_die "Add Item"
check "the dialog is modal and named by its title" '[[ "$(js "document.querySelector(\"[role=dialog]\").getAttribute(\"aria-modal\")")" == true ]]'
check "focus is inside the dialog, on the Name input" '[[ "$(in_dialog)" == true && "$(js "document.activeElement.tagName")" == INPUT ]]'
check "Name is labelled and linked to its label" '[[ "$(js "document.activeElement.labels[0]?.innerText")" == Name ]]'
check "Tab stays inside the dialog (12 presses)" 'tab_stays_inside Tab 12'
check "Shift+Tab stays inside the dialog (12 presses)" 'tab_stays_inside Shift+Tab 12'
press Escape
wait_js 'document.querySelectorAll("[role=dialog]").length === 0 && location.pathname === "/"' 10 || { log "  FAIL: Escape did not close Add Item"; fail=1; }
check "Escape closed it and left the dashboard" '[[ "$(dialogs)" == "" && "$(js location.pathname)" == / ]]'
check "focus is back on the + button" '[[ "$(focused)" == "Add item" ]]'

log "== the browser's Back button and Cancel still close the route modal"
open_dialog_button "Add item"; wait_dialogs_or_die "Add Item"
ab back >/dev/null; wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Back did not close the modal"; fail=1; }
check "Back closed the modal and stayed on the dashboard" '[[ "$(dialogs)" == "" && "$(js location.pathname)" == / ]]'
open_dialog_button "Add item"; wait_dialogs_or_die "Add Item"
click button Save; wait_js '!!document.querySelector("[aria-invalid=true]")' 5 || die "an empty Name showed no error"
check "Save with an empty Name puts focus back on the Name input" '[[ "$(js "document.activeElement.labels?.[0]?.innerText ?? document.activeElement.tagName")" == Name ]]'
ab find role button click --name Cancel --exact >/dev/null
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Cancel did not close the modal"; fail=1; }
check "Cancel closed it, and focus is back on the + button" '[[ "$(dialogs)" == "" && "$(focused)" == "Add item" ]]'

log "== Add Item: Enter in Name saves, with the category chosen from a keyboard-reachable listbox"
open_dialog_button "Add item"; wait_dialogs_or_die "Add Item"
fill_label Name "$ITEMA"
# The category select's accessible name is its label plus its value, so this proves Default is chosen.
wait_control button "Category Default" 10 || die "the modal did not preselect Default: the Category control reads $(ab snapshot -i | grep -o 'button "Category[^"]*"')"
check "A's Add Item preselects Default (the Category control reads \"Category Default\")" 'has_control button "Category Default"'
check "the category select names itself from its label and shows its value" '[[ "$(js "$JS_BYNAME byName(\"Category Default\")?.getAttribute(\"aria-haspopup\") + \"|\" + byName(\"Category Default\")?.getAttribute(\"aria-expanded\")")" == "dialog|false" ]]'
shot a-02-add-item-modal >/dev/null
ab press Tab >/dev/null; frames
check "Tab from Name lands on the category select" '[[ "$(js "document.activeElement.getAttribute(\"aria-labelledby\") !== null && document.activeElement.innerText.trim()")" == Default ]]'
press Enter
wait_dialogs_or_die "Add Item|Category"
check "Enter opened the Category menu over the modal, and the select says it is expanded" '[[ "$(js "$JS_BYNAME byName(\"Category Default\").getAttribute(\"aria-expanded\")")" == true ]]'
check "focus moved into the menu" '[[ "$(in_dialog)" == true ]]'
check "the menu holds a named listbox whose options are named, one selected" '[[ "$(js "const l = document.querySelector(\"[role=listbox]\"); l?.getAttribute(\"aria-label\") + \"|\" + [...l.querySelectorAll(\"[role=option]\")].map(o => o.innerText.trim() + \":\" + o.getAttribute(\"aria-selected\")).join(\",\")")" == "Category|Default:true" ]]'
check "Tab stays inside the menu (6 presses)" 'tab_stays_inside Tab 6'
press Escape
wait_dialogs_or_die "Add Item"
check "Escape closed only the menu; the modal stays" '[[ "$(dialogs)" == "Add Item" ]]'
check "focus is back on the category select, now collapsed" '[[ "$(js "document.activeElement.getAttribute(\"aria-haspopup\") + \"|\" + document.activeElement.getAttribute(\"aria-expanded\")")" == "dialog|false" ]]'
focus_label Name
press Enter
wait_text "$ITEMA" 20 || die "Enter in Name did not save"
settle
check "Enter saved the item and the modal closed" '[[ "$(dialogs)" == "" ]] && has_text "$ITEMA"'
shot a-03-dashboard-with-item >/dev/null
log "== side effect: the row exists, belongs to A, holds ciphertext, and sits in A's own Default"
log "[net] after Save:"; net_lines --filter /protected/items | sed 's/^/     /' | tee -a "$OUT"
check "DB: the item is A's, version 2, and in A's category $ACAT" '[[ "$(db "select clerk_user_id||enc_version||category_id from items where name <> '"'$ITEMA'"' and clerk_user_id='"'$UA'"'")" == "$UA""2""$ACAT" ]]'
check "DB: no plaintext item name" '[[ "$(db "select count(*) from items where name='"'$ITEMA'"'")" == 0 ]]'
check "DB: the item is in A's own version 2 Default, name sealed" '[[ "$(db "select c.clerk_user_id, c.enc_version, c.name <> '"'Default'"' from items i join categories c on c.id = i.category_id where i.clerk_user_id='"'$UA'"'")" == "$UA|2|t" ]]'

log "== the item tile has two named buttons and opens from the keyboard"
check "the tile has exactly a button for the item and one named Edit <item>, then the page's + button" '[[ "$(js "$MAIN_BUTTONS")" == "$ITEMA|Edit $ITEMA|Add item" ]]'
check "the swipe label Delete is on the page, inside an aria-hidden subtree, and not in the accessibility tree" '[[ "$(js "$DELETE_HIDDEN")" == true ]] && full="$(ab snapshot)" && [[ -n "$full" ]] && ! grep -qF "StaticText \"Delete\"" <<<"$full" && no_control button Delete'
open_dialog_button "Edit $ITEMA"; wait_dialogs_or_die "Update Item"
check "the Update Item trash button names its item" '[[ "$(js "[...document.querySelectorAll(\"[role=dialog] button\")].map(b => b.getAttribute(\"aria-label\")).filter(Boolean).join(\"|\")")" == "Delete $ITEMA" ]]'
open_dialog_button "Delete $ITEMA"; wait_dialogs_or_die "Update Item|Are you sure?"
check "the confirm is a dialog described by its text, focus is inside it" '[[ "$(in_dialog)" == true && "$(js "document.getElementById(\"modal-confirm-delete\").getAttribute(\"aria-describedby\") && document.getElementById(document.getElementById(\"modal-confirm-delete\").getAttribute(\"aria-describedby\")).innerText.startsWith(\"Do you really want\")")" == true ]]'
check "Tab stays inside the confirm (6 presses)" 'tab_stays_inside Tab 6'
press Escape
wait_dialogs_or_die "Update Item"
check "Escape closed only the confirm; focus is back on the trash button" '[[ "$(dialogs)" == "Update Item" && "$(focused)" == "Delete $ITEMA" ]]'
press Escape
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Escape did not close Update Item"; fail=1; }
check "Escape closed Update Item, and focus is back on Edit <item>" '[[ "$(dialogs)" == "" && "$(focused)" == "Edit $ITEMA" ]]'
focus_button "$ITEMA"
press Enter
wait_js 'location.pathname.startsWith("/items/")' 10 || { log "  FAIL: Enter on the tile did not open the item"; fail=1; }
check "Enter on the focused tile opened the item page" '[[ "$(js location.pathname)" == /items/* ]]'

log "== Add Record: the Type select, and the Generate menu with named fields and switches"
settle
open_dialog_button "Add record"; wait_dialogs_or_die "Add Record"
check "the Type select names itself 'Type Password' and is collapsed" '[[ "$(js "$JS_BYNAME const b = byName(\"Type Password\"); b.getAttribute(\"aria-labelledby\") !== null && b.innerText.trim() + \"|\" + b.getAttribute(\"aria-expanded\")")" == "Password|false" ]]'
focus_button "Type Password"
press Enter
wait_dialogs_or_die "Add Record|Type"
press Tab
check "in the Type menu, Tab from Close lands on the first option, Address" '[[ "$(focused)" == Address ]]'
press ArrowDown; check "ArrowDown moves to the next option" '[[ "$(focused)" == Birthday ]]'
press End; check "End moves to the last option" '[[ "$(focused)" == Username ]]'
press ArrowDown; check "ArrowDown at the last option stays on it" '[[ "$(focused)" == Username ]]'
press Home; check "Home moves to the first option" '[[ "$(focused)" == Address ]]'
press ArrowUp; check "ArrowUp at the first option stays on it" '[[ "$(focused)" == Address ]]'
press Escape
wait_dialogs_or_die "Add Record"
open_dialog_button Generate; wait_dialogs_or_die "Add Record|Generate password"
check "Generate is expanded, and every field in the menu has a name" '[[ "$(js "[...document.querySelectorAll(\"button\")].find(b => b.innerText.trim() === \"Generate\").getAttribute(\"aria-expanded\")")" == true ]] && [[ "$(js "[...[...document.querySelectorAll(\"[role=dialog]\")].pop().querySelectorAll(\"input\")].map(i => i.getAttribute(\"aria-label\") || i.labels[0]?.innerText).join(\"|\")")" == "Generated password|Characters|Numbers|Symbols" ]]'
focus_label Numbers
check "the Numbers switch is a checkbox named Numbers, on" '[[ "$(js "document.activeElement.type + \"|\" + document.activeElement.labels[0]?.innerText + \"|\" + document.activeElement.checked")" == "checkbox|Numbers|true" ]]'
press Space
check "Space turned it off" '[[ "$(js "document.activeElement.checked")" == false ]]'
click_switch Numbers; frames
check "a click on the Numbers switch turns it back on" '[[ "$(js "[...document.querySelectorAll(\"label\")].find((l) => l.innerText.trim() === \"Numbers\").control.checked")" == true ]]'
press Escape
wait_dialogs_or_die "Add Record"
check "Escape closed the Generate menu, and focus is back on Generate" '[[ "$(dialogs)" == "Add Record" && "$(focused)" == Generate ]]'
fill_label Value "$REC"; shot a-04-add-record >/dev/null
click button Save
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 20 || { log "  FAIL: Add Record did not close after Save"; fail=1; }
settle
check "Save closed Add Record, and focus is back on the + button" '[[ "$(dialogs)" == "" && "$(focused)" == "Add record" ]]'
check "the record is listed (value hidden for a password)" 'has_text "Password" && no_text "$REC"'
check "DB: record stored as ciphertext, enc_version 2" '[[ "$(db "select enc_version from records where item_id in (select id from items where clerk_user_id='"'$UA'"' and deleted_at is null)")" == 2 ]] && sealed records value "'"'$REC'"'" && sealed records name "'"'Password'"'"'

log "== the record tile: named buttons, a keyboard-reachable tile, and a toast announced in a live region"
check "the tile has exactly the buttons Password, Show Password and Copy Password, in that order, then the page's + button" '[[ "$(js "$MAIN_BUTTONS")" == "Password|Show Password|Copy Password|Add record" ]]'
check "Show Password is a toggle that starts off, and the value is hidden" '[[ "$(js "document.querySelector(\"[aria-label=\\\"Show Password\\\"]\").getAttribute(\"aria-pressed\")")" == false ]] && no_text "$REC"'
click button "Show Password"; wait_js 'document.querySelector("[aria-label=\"Show Password\"]").getAttribute("aria-pressed") === "true"' 5
check "pressing it shows the value and sets aria-pressed" '[[ "$(js "document.querySelector(\"[aria-label=\\\"Show Password\\\"]\").getAttribute(\"aria-pressed\")")" == true ]] && has_text "$REC"'
ab find role button click --name "Copy Password" --exact >/dev/null
wait_js 'document.querySelector("#modal-toasts")?.innerText.includes("Content copied")' 10 || { log "  FAIL: no copy toast"; fail=1; }
check "the toast sits in the status region, with no heading, and a named Dismiss button" '[[ "$(js "const t = document.querySelector(\"#modal-toasts\"); t.getAttribute(\"role\") + \"|\" + t.querySelectorAll(\"h1\").length + \"|\" + t.querySelector(\"button\")?.getAttribute(\"aria-label\")")" == "status|0|Dismiss Success notification" ]]'
shot a11y-toast >/dev/null
ab find role button click --name "Dismiss Success notification" --exact >/dev/null
check "Dismiss removes the toast" 'wait_js "!document.querySelector(\"#modal-toasts\")?.innerText.trim()" 5'
focus_button Password
press Enter
wait_dialogs_or_die "Update Record"
check "Enter on the focused record tile opened Update Record, and the trash button names its record" '[[ "$(js "[...document.querySelectorAll(\"[role=dialog] button\")].map(b => b.getAttribute(\"aria-label\")).filter(Boolean).join(\"|\")")" == "Delete Password" ]]'
press Escape
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Escape did not close Update Record"; fail=1; }
check "Escape closed it, and focus is back on the tile's button" '[[ "$(focused)" == Password ]]'

log "== reload and unlock twice: the plaintext comes back from the API, and no second Default appears"
reload_unlock
reload_unlock
check "after a reload and unlock the item shows" '[[ "$(tile_names)" == "$ITEMA" ]]'
chip All Default x x
wait_edit_count 1 10 || die "category filter did not narrow"
check "the category filter lists Default and keeps the item" '[[ "$(tile_names)" == "$ITEMA" ]]'
shot a-05-after-reload-filter-default >/dev/null
chip Default All x x
check "DB: A still has exactly one live category after two reloads" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null")" == 1 ]]'
click button "$ITEMA"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
check "item page shows the Password record" 'has_text "Password"'
shot a-06-item-after-reload >/dev/null
go_categories; settle
check "the Categories page lists Default once and no id 1 stand-in" '[[ "$(edit_names)" == Default ]]'
shot a-07-categories >/dev/null

log "== A creates a category through Profile > Categories"
click button "Add category"; modal_open "Add Category"
fill_label Name "$CAT"; shot a-08-add-category >/dev/null
save; waitfor_text "$CAT"; settle
check "the new category is listed" 'has_text "$CAT"'
check "DB: category stored as ciphertext, enc_version 2" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null and enc_version=2")" == 2 ]] && sealed categories name "'"'$CAT'"'"'

log "== A creates an item in that category"
go_dashboard
click button "Add item"; modal_open "Add Item"
fill_label Name "$ITEM"
pick_category "$CAT"
wait_control button "Category $CAT" 10 || die "category was not selected"
shot a-09-add-item >/dev/null
save; waitfor_text "$ITEM"; settle
check "dashboard lists both items" '[[ "$(tile_names)" == *"$ITEM"* && "$(tile_names)" == *"$ITEMA"* ]]'
check "DB: both items are ciphertext, enc_version 2" '[[ "$(db "select count(*) from items where enc_version=2 and deleted_at is null and clerk_user_id='"'$UA'"'")" == 2 ]] && sealed items name "'"'$ITEM'"'" && sealed items name "'"'$ITEMA'"'"'

log "== sort and filter run in the browser, with no request"
ab network requests --clear >/dev/null
check "Name (asc) orders the two items" '[[ "$(tile_names)" == "$ITEMA|$ITEM" ]]'
chip Sort "Name (desc)" x x
wait_names "$ITEM|$ITEMA" 10 || { log "  FAIL: Name (desc) did not reorder"; fail=1; }
check "Name (desc) reverses them" '[[ "$(tile_names)" == "$ITEM|$ITEMA" ]]'
chip Sort "Name (asc)" x x
chip All "$CAT" x
wait_edit_count 1 10 || { log "  FAIL: category filter did not narrow"; fail=1; }
check "category filter keeps only the new item" '[[ "$(tile_names)" == "$ITEM" ]]'
chip "$CAT" All "" x
click button Search; ab find label "Search items" fill "b-item-$E" >/dev/null
wait_edit_count 1 10 || { log "  FAIL: search did not narrow"; fail=1; }
check "search by a fragment of the decrypted name finds the item" '[[ "$(tile_names)" == "$ITEM" ]]'
check "sort, filter and search sent no /protected/items request" '[[ "$(net_count --filter /protected/items)" == 0 ]]'
shot a-10-search >/dev/null
ab find label "Search items" fill "no-such-$E" >/dev/null
waitfor_text "No search results found for no-such-$E" 10
click button "Close search"
wait_edit_count 2 10 || { log "  FAIL: closing search did not restore the list"; fail=1; }

log "== A edits the record, the item and the category"
click button "$ITEMA"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
click button Password; modal_open "Update Record"
fill_label Value "$REC2"
click button "Type Password"; wait_dialogs "Update Record|Type" 10; click option Username; wait_dialogs "Update Record" 10
shot a-11-edit-record >/dev/null
save; waitfor_text "Username"; settle
check "the record shows its new type" 'has_text "Username" && no_text "Password"'
check "the edited value is on screen" 'has_text "$REC2"'
check "DB: edited record is ciphertext, enc_version 2" '[[ "$(db "select count(*) from records where enc_version=2 and item_id in (select id from items where clerk_user_id='"'$UA'"' and deleted_at is null)")" == 1 ]] && sealed records value "'"'$REC2'"'"'
go_dashboard
click_edit_for "$ITEM"; modal_open "Update Item"
fill_label Name "$ITEM2"; shot a-12-edit-item >/dev/null
save; waitfor_text "$ITEM2"; settle
check "DB: edited item is ciphertext, enc_version 2" '[[ "$(db "select count(*) from items where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 2 ]] && sealed items name "'"'$ITEM2'"'"'
go_categories; settle
click_edit_for "$CAT"; modal_open "Update Category"
fill_label Name "$CAT2"; shot a-13-edit-category >/dev/null
save; waitfor_text "$CAT2"; settle
check "DB: edited category is ciphertext, enc_version 2" '[[ "$(db "select count(*) from categories where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 2 ]] && sealed categories name "'"'$CAT2'"'"'
reload_unlock
check "after reload and unlock the item shows its edited name" 'has_text "$ITEM2"'
go_categories; settle
check "after reload and unlock the category shows its edited name" 'has_text "$CAT2"'
go_dashboard; click button "$ITEMA"; settle
check "after reload and unlock the record shows its edited value" 'has_text "$REC2"'
ab network requests --clear >/dev/null

log "== a create whose second step fails shows Couldn't decrypt and can be saved again"
go_dashboard
ab network route '**/protected/items/*' --abort >/dev/null
click button "Add item"; modal_open "Add Item"
fill_label Name "$ITEMF"
pick_category Default
save; waitfor_text "Couldn't decrypt" 20; settle
ab network unroute >/dev/null
check "the toast tells the user to save it again" 'has_text "Not fully saved"'
check "the list shows a Couldn't decrypt tile instead of crashing" '[[ "$(tile_names)" == *"Couldn'"'"'t decrypt"* ]]'
check "the plaintext is nowhere on screen" 'no_text "$ITEMF"'
shot a-14-couldnt-decrypt >/dev/null
check "DB: the half-created row holds ciphertext" 'sealed items name "'"'$ITEMF'"'" && [[ "$(db "select count(*) from items where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 3 ]]'
click_edit_for "Couldn't decrypt"; modal_open "Update Item"
check "the modal opens with an empty name" '[[ -z "$(js "document.querySelector(\"[role=dialog] input\").value")" ]]'
fill_label Name "$ITEMF2"; save; waitfor_text "$ITEMF2"; settle
check "saving it again fixes it" '[[ "$(tile_names)" != *"Couldn'"'"'t decrypt"* ]]'
reload_unlock
check "after reload and unlock the fixed item reads correctly" '[[ "$(tile_names)" == *"$ITEMF2"* ]] && [[ "$(tile_names)" != *"Couldn'"'"'t decrypt"* ]]'

log "== A deletes the record, the item and the category"
ab network requests --clear >/dev/null
click button "$ITEMA"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
click button Username; modal_open "Update Record"
confirm_delete "Delete Username" "Update Record"; settle
check "the record's DELETE answered 204" 'net_lines --method DELETE --filter /protected/records | grep -q " 204"'
check "the item page says No records yet! and the record is gone" 'has_text "No records yet!" && no_text "$REC2"'
check "DB: the record has deleted_at, and the item has no live record" '[[ "$(db "select count(*) from records where deleted_at is null and item_id in (select id from items where clerk_user_id='"'$UA'"')")" == 0 && "$(db "select count(*) from records where deleted_at is not null and item_id in (select id from items where clerk_user_id='"'$UA'"')")" == 1 ]]'
go_dashboard
click_edit_for "$ITEM2"; modal_open "Update Item"
confirm_delete "Delete $ITEM2" "Update Item"; settle
check "the item's DELETE answered 204" 'net_lines --method DELETE --filter /protected/items | grep -q " 204"'
check "the dashboard no longer lists it" '[[ "$(tile_names)" != *"$ITEM2"* && "$(tile_names)" == *"$ITEMA"* ]]'
check "DB: the item has deleted_at and two items are still live" '[[ "$(db "select count(*) from items where deleted_at is not null and clerk_user_id='"'$UA'"'")" == 1 && "$(db "select count(*) from items where deleted_at is null and clerk_user_id='"'$UA'"'")" == 2 ]]'
go_categories; settle
click_edit_for "$CAT2"; modal_open "Update Category"
confirm_delete "Delete $CAT2" "Update Category"; settle
check "the category's DELETE answered 204" 'net_lines --method DELETE --filter /protected/categories | grep -q " 204"'
check "the Categories page lists Default alone again" '[[ "$(edit_names)" == Default ]]'
check "DB: the category has deleted_at, and Default is the one live category" '[[ "$(db "select count(*) from categories where deleted_at is not null and clerk_user_id='"'$UA'"'")" == 1 && "$(db "select count(*) from categories where deleted_at is null and clerk_user_id='"'$UA'"'")" == 1 ]]'
go_dashboard

log "== the wire, logs, URLs, toasts and storage hold no plaintext"
ab network har stop "$HAR_A" >/dev/null
[[ "$(har_entries "$HAR_A")" -gt 0 ]] || die "A's HAR is empty"
for n in "${NEEDLES[@]}"; do
  if grep -qF -- "$n" "$HAR_A"; then log "  FAIL: the HAR contains $n"; fail=1; else log "  ok: the HAR does not contain $n"; fi
done
bad="$(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records)"))) | .request.postData.text | fromjson | select((.enc_version != 2) or ((.name // "") | IN("Address","Birthday","Email","Key","Password","Pin","Secret","Username")))] | length' "$HAR_A")"
check "every browser POST and PUT of a category, item or record has enc_version 2 and no plaintext record type (bad: $bad)" '[[ "$bad" == 0 ]]'
nwrites="$(jq '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records)")))] | length' "$HAR_A")"
log "  $nwrites browser writes in the HAR; creates are a POST then a PUT: $(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records)"))) | .request.method + " " + (.request.url | sub(".*/protected"; ""))] | join(", ")' "$HAR_A" | cut -c1-400)"
cons="$(ab console 2>&1)"
[[ -n "$cons" ]] || die "the console came back empty"
for n in "${NEEDLES[@]}"; do grep -qF -- "$n" <<<"$cons" && { log "  FAIL: console holds $n"; fail=1; }; done
log "  console checked against ${#NEEDLES[@]} needles"
dump_storage "$EV/a-storage.json" || die "could not read the storage"
store="$(cat "$EV/a-storage.json")"
for n in "${NEEDLES[@]}"; do grep -qF -- "$n" <<<"$store" && { log "  FAIL: storage holds $n"; fail=1; }; done
log "  storage checked: $(jq -c '{local: (.localStorage | keys), session: (.sessionStorage | keys), idb: [.indexedDB[].name]}' <<<"$store")"
check "the page URL carries no plaintext" '[[ -n "$(ab get url)" && "$(ab get url)" != *verify* ]]'
srv="$(vault api.sh a good GET '/items?order_by=name_asc')"
check "the API's own listing of A's items is two ciphertext rows and no plaintext" '[[ "${srv%% *}" == 200 && "$(jq "length" <<<"${srv#* }")" == 2 ]] && ! grep -qF -e "$ITEMA" -e "$ITEMF2" <<<"$srv"'
CATS_A="$(db "select string_agg(id::text, ',') from categories where clerk_user_id='$UA'")"
check "every item request A sent carries a category A owns (sent: $(sent_category_ids "$HAR_A"); A owns: $CATS_A)" '[[ -n "$(sent_category_ids "$HAR_A")" ]] && jq -e --argjson own "[$CATS_A]" "[.log.entries[] | select((.request.method == \"POST\" or .request.method == \"PUT\") and (.request.url | test(\"/protected/items\"))) | .request.postData.text | fromjson | .category_id] | all(. as \$c | \$own | index(\$c) != null)" "$HAR_A" >/dev/null'
check "A's category requests are version 2 POST, PUT and no plaintext Default" '[[ "$(jq "[.log.entries[] | select((.request.method == \"POST\" or .request.method == \"PUT\") and (.request.url | test(\"/protected/categories\"))) | .request.postData.text | fromjson | select(.enc_version != 2 or .name == \"Default\")] | length" "$HAR_A")" == 0 ]]'
log "  A's category writes: $(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/categories"))) | .request.method + " " + (.request.url | sub(".*/protected"; ""))] | join(", ")' "$HAR_A")"
bearer_report "$HAR_A" > "$EV/smoke-a-bearer.txt"
log "  A's /protected requests: $(wc -l < "$EV/smoke-a-bearer.txt" | tr -d ' ') (status, sub): $(sort "$EV/smoke-a-bearer.txt" | uniq -c | tr '\n' ';')"
check "every /protected request A sent carries a Bearer token whose sub is A's, and none got 401" '[[ "$(wc -l < "$EV/smoke-a-bearer.txt")" -ge 10 ]] && ! grep -qv " $UA\$" "$EV/smoke-a-bearer.txt" && ! grep -q "^401 " "$EV/smoke-a-bearer.txt"'
A_ROWS="$(a_digest "$UA")"

log "== A signs out (Profile -> Logout), B signs in in the same tab"
"$S/signout.sh" | tee -a "$OUT"
shot b-01-signed-out >/dev/null
ab network har start --content text >/dev/null
ab network requests --clear >/dev/null
"$S/signin.sh" b > "$STATE/signin-b.log" 2>&1 & sp=$!
seen=0; frames=0; sampled=0
while kill -0 "$sp" 2>/dev/null || [[ "$(ab eval "Boolean($JS_DASHBOARD_READY)")" != true && $frames -lt 150 ]]; do
  t="$(body_text 2>/dev/null)"; frames=$((frames + 1))
  [[ -n "$t" ]] && sampled=$((sampled + 1))
  if grep -qF -e "$ITEMA" -e "$ITEMF2" <<<"$t"; then seen=1; shot b-LEAK-frame-$frames >/dev/null; fi
  sleep 0.2
done
wait "$sp" || { tee -a "$OUT" < "$STATE/signin-b.log"; die "sign-in as B"; }
tee -a "$OUT" < "$STATE/signin-b.log"
log "[B] signed-in email: $(js 'window.Clerk.user.primaryEmailAddress.emailAddress')"
log "[B] sampled $sampled frames while signing in and loading"
check "A's item names never rendered for B in any sampled frame ($sampled sampled)" '[[ $seen == 0 && $sampled -ge 5 ]]'
wait_js "$JS_DASHBOARD_READY" 20 || die "B's dashboard did not load, or the + button stayed disabled"
wait_text "No items yet!" 10 || die "B's dashboard never settled on its empty state"
shot b-02-dashboard >/dev/null
check "B's settled dashboard has none of A's item names" 'no_text "$ITEMA" && no_text "$ITEMF2"'
log "[B] network:"; net_lines --filter /protected/items | sed 's/^/     /' | tee -a "$OUT"

log "== API cross-check with each user's own token"
ra="$(vault api.sh a good GET '/items?order_by=name_asc')"; rb="$(vault api.sh b good GET '/items?order_by=name_asc')"
log "[api] A: ${ra:0:300}"; log "[api] B: ${rb:0:300}"
check "A's listing has two ciphertext rows and no plaintext" '[[ "${ra%% *}" == 200 && "$(jq "length" <<<"${ra#* }")" == 2 ]] && ! grep -qF -e "$ITEMA" -e "$ITEMF2" <<<"$ra"'
check "B's listing is empty" '[[ "${rb%% *}" == 200 && "${rb#* }" == "[]" ]]'

log "== B has its own Default, and saves an item to it"
BCAT="$(db "select id from categories where clerk_user_id='$UB' and deleted_at is null")"
log "[db] A's category is $ACAT, B's is $BCAT"
check "B has its own category, not A's" '[[ -n "$BCAT" && "$BCAT" != "$ACAT" && "$(db "select count(*) from categories where clerk_user_id='"'$UB'"'")" == 1 ]]'
check "DB: B's is version 2, yellow, name sealed" '[[ "$(db "select enc_version||color||(name <> '"'Default'"')::text from categories where id=$BCAT")" == "2#F4C578true" ]]'
add_item "$ITEM_B" b-03-add-item
check "DB: B's item is in B's category $BCAT" '[[ "$(db "select category_id from items where clerk_user_id='"'$UB'"'")" == "$BCAT" ]]'
ab network har stop "$HAR_B" >/dev/null
[[ "$(har_entries "$HAR_B")" -gt 0 ]] || die "B's HAR is empty"
check "every item request B sent carries B's category $BCAT, never $ACAT (sent: $(sent_category_ids "$HAR_B"))" '[[ "$(sent_category_ids "$HAR_B")" == "$BCAT" ]]'
check "B's dashboard never showed A's item" 'no_text "$ITEMA" && no_text "$ITEMF2" && has_text "$ITEM_B"'
check "DB: A's categories, items and records are unchanged" '[[ "$(a_digest "$UA")" == "$A_ROWS" ]]'
bearer_report "$HAR_B" > "$EV/smoke-b-bearer.txt"
log "  B's /protected requests: $(wc -l < "$EV/smoke-b-bearer.txt" | tr -d ' ') (status, sub): $(sort "$EV/smoke-b-bearer.txt" | uniq -c | tr '\n' ';')"
check "every /protected request B sent carries a Bearer token whose sub is B's, the first GET /protected/keys included, and none got 401" '[[ "$(wc -l < "$EV/smoke-b-bearer.txt")" -ge 4 ]] && ! grep -qv " $UB\$" "$EV/smoke-b-bearer.txt" && ! grep -q "^401 " "$EV/smoke-b-bearer.txt"'

finish
