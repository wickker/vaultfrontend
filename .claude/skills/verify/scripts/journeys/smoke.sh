#!/usr/bin/env bash
# What a signed-in user does with the vault. A signs in, creates, edits and deletes a category, an item and
# a record with the keyboard and the mouse, reloads and unlocks, and then B signs in on the same tab and
# must see none of it. Needs a fresh API database (reset.sh), because A and B must have no key bundle
# and the DB checks count A's rows.
#
# Every browser POST and PUT of a category, item or record must hold ciphertext with enc_version 2, and so
# must the DB rows. Setup gives each user a real "Default" category that item requests carry. A create is a
# POST then a PUT, and one whose second step fails must show "Couldn't decrypt" and be fixable by saving it
# again. Sort, filter and search run in the browser with no request. A then names record types of their
# own, through the Type list: the name checks, each failed step, a record that keeps its type, and rename,
# re-hide, delete and swipe. The HAR, console and storage hold no
# plaintext, and every /protected request carries a Bearer token whose sub is the signed-in user's.
# The keyboard and screen-reader rules (focus in and out of dialogs, Escape, Tab, the listbox keys, the
# switch, landmarks and names) are checked on the same screens, as they are used.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
begin smoke
HAR_A="$EV/smoke-a.har"; HAR_B="$EV/smoke-b.har"
trap 'ab network unroute >/dev/null 2>&1 || true; net_fail_stop' EXIT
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

# --- Your own record types. Screenshots are named by hifis frame.
MN="Membership Number"; RD="Renewal Date"; LONG="Emergency Contact Phone Number"
CAPS="WORLDWIDE MEMBERSHIP NUMBER ID"; WIDE="WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
NEEDLES+=("membership number" "$MN" "$RD" "$LONG" "$CAPS" "$WIDE")
NETLOG="$EV/smoke-types-net"
frame() { frames; ab screenshot "$EV/$1.png" >/dev/null; }
type_list_ready() { wait_js '[...document.querySelectorAll("[role=dialog] button")].some((b) => b.innerText.trim() === "New type" && !b.disabled)' 10; }
open_types() { click button "Type $1"; wait_js "($JS_DIALOGS).endsWith('|Type')" 10 || die "the Type list did not open"; }
new_type() { type_list_ready || die "New type stayed off"; click button "New type"; wait_js "($JS_DIALOGS).endsWith('|New Type')" 10 || die "New Type did not open"; }
# The focused element: its label when it has one, else its name.
focus_name() { js '(() => { const e = document.activeElement; return e?.labels?.[0]?.innerText ?? e?.getAttribute("aria-label") ?? e?.innerText?.trim() })()'; }
name_input() { js '[...document.querySelectorAll("[role=dialog]")].pop().querySelector("input:not([type=checkbox])").value'; }
# press_at <"x y">: a mouse press and release there.
press_at() { ab mouse move $1 >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null; frames; }
# option_at <type name>: "x y" of the middle of that option in an open Type list.
option_at() { js "(() => { const r = [...document.querySelectorAll('[role=option]')].find((o) => o.innerText.trim() === '$1').getBoundingClientRect(); return Math.round(r.x + r.width / 2) + ' ' + Math.round(r.y + r.height / 2) })()"; }
# beside_sheet <"x y">: that point is on the open sheet's backdrop.
beside_sheet() { js "(() => { const d = [...document.querySelectorAll('[role=dialog]')].pop(); const e = document.elementFromPoint(${1/ /, }); return d.contains(e) && !e.closest('[class*=rounded-t-lg]') })()"; }
name_message() { js '[...document.querySelectorAll("[role=dialog]")].pop().querySelector("p[id$=-msg]").innerText'; }
type_options() { js '[...document.querySelectorAll("[role=option]")].map((o) => o.innerText.trim() + (o.getAttribute("aria-selected") === "true" ? "*" : "")).join("|")'; }
BUILT_INS="Address|Birthday|Email|Key|Password|Pin|Secret|Username"
own_options() { local o; o="$(type_options)"; o="${o//\*/}"; echo "${o#"$BUILT_INS"}" | sed 's/^|//'; }
type_id() { db "select max(id) from record_types where clerk_user_id='$UA'"; }
record_type_of() { db "select coalesce(record_type_id::text, 'null') from records where item_id in (select id from items where clerk_user_id='$UA') order by id desc limit 1"; }
# add_type <name>: from an open Type list, add a type and wait for the sheet to close.
add_type() {
  new_type; fill_label Name "$1"; click button "Add type"
  wait_dialogs "Add Record" 10 || die "Add type did not close the sheet for $1"
}
save_record() { fill_label Value "$1"; click button Save; wait_dialogs "" 20 || die "the record did not save"; settle; }
open_add_record() { settle; click button "Add record"; wait_dialogs "Add Record" 10 || die "Add Record did not open"; }
open_item() { go_dashboard; click button "$1"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "$1 did not open"; settle; }
# inside_screen <aria-label>: every control of that name is whole on the 390px screen.
inside_screen() { js "[...document.querySelectorAll('main button[aria-label=\"$1\"]')].every((b) => { const r = b.getBoundingClientRect(); return r.width > 0 && r.right <= innerWidth })"; }

log "== your types: the list, and the checks on a new name"
go_dashboard
add_item Gym types-gym
add_item Pool types-pool
open_item Gym
open_add_record
open_types Password; type_list_ready || die "New type stayed off"
check "with no types of your own the list is the eight built-in ones, with no Your types heading" '[[ "$(type_options)" == "${BUILT_INS/Password/Password*}" ]] && no_text "Your types"'
frame L1-a
new_type
check "New type puts the cursor in Name" '[[ "$(focus_name)" == Name ]]'
check "Name asks the keyboard not to capitalise or correct" '[[ "$(js "const i = document.activeElement; i.getAttribute(\"autocapitalize\") + \"|\" + i.getAttribute(\"autocorrect\")")" == "none|off" ]]'
frame N1-a
click button "Add type"; frames
check "a blank name says Enter a name, and Add type leaves the cursor in Name" '[[ "$(name_message)" == "Enter a name." && "$(focus_name)" == Name ]]'
frame N1-d
fill_label Name '***'; frames
check "*** asks for a letter or number" '[[ "$(name_message)" == "Include a letter or number." ]]'
frame N1-f
fill_label Name "Emergency contact phone number for home"; frames
check "31 characters or more are refused" '[[ "$(name_message)" == "Use 30 characters or fewer." ]]'
frame N1-e
fill_label Name pin; frames
frame N1-g
fill_label Name PIN; frames
check "PIN is Pin already, and the button offers it" '[[ "$(name_message)" == "You already have “Pin”." ]] && has_control button "Use Pin"'
click button "Use Pin"
wait_dialogs "Add Record" 10 || die "Use Pin did not close the sheet"
check "Use Pin picks Pin and puts the cursor in Value" 'has_control button "Type Pin" && [[ "$(focus_name)" == Value ]]'
check "none of that saved a type" '[[ "$(db "select count(*) from record_types where clerk_user_id='"'$UA'"'")" == 0 ]]'

log "== a failed first step keeps the name, and closing its toast keeps the sheet"
open_types Pin; new_type
fill_label Name "membership number"; frames
check "the green line says what will be saved" '[[ "$(name_message)" == "Saves as “${MN}”." ]]'
frame N1-b
net_fail_start POST /protected/record-types "$NETLOG-post.log" || die "interception"
click button "Add type"; wait_text "Network Error" 10 || die "the failed POST raised no toast"
frame N1-i
click button "Dismiss Error notification"; wait_toast_gone 8
check "closing the toast keeps the sheet and the typed name" '[[ "$(dialogs)" == "Add Record|New Type" && "$(name_input)" == "membership number" ]]'
net_fail_stop
check "nothing was saved" '[[ "$(db "select count(*) from record_types where clerk_user_id='"'$UA'"'")" == 0 ]]'

log "== two taps on Add type make one type, and the cursor goes to Value"
net_fail_start POST /protected/record-types "$NETLOG-slow-post.log" 2500 || die "interception"
focus_label Name
js "$JS_BYNAME const b = byName(\"Add type\"); b.click(); b.click()" >/dev/null
frame N1-h
click button "Add type"
wait_dialogs "Add Record" 15 || die "Add type did not close the sheet"
net_fail_stop
check "three taps sent one POST" '[[ "$(grep -c "^hold POST" "$NETLOG-slow-post.log")" == 1 && "$(db "select count(*) from record_types where clerk_user_id='"'$UA'"'")" == 1 ]]'
check "the type is picked and the cursor is in Value" 'has_control button "Type $MN" && [[ "$(focus_name)" == Value ]]'
MNID="$(type_id)"
check "DB: the type is A's, version 2, hidden, and its name is ciphertext" '[[ "$(db "select enc_version::text || is_hidden || (name <> '"'$MN'"')::text from record_types where id=$MNID")" == 2truetrue ]]'
frame F2-a
save_record S1234567
check "DB: the record points at the type" '[[ "$(record_type_of)" == "$MNID" ]]'

log "== a shown type, and a built-in one beside it"
open_add_record; open_types Password; new_type
fill_label Name "$RD"; click_switch "Hide value"; frames
focus_label Name; press Enter
wait_dialogs "Add Record" 10 || die "Enter did not close the sheet"
check "Enter in Name adds the type and leaves the record form unsent" '[[ "$(focus_name)" == Value && "$(alerts)" == "" ]]'
check "Hide value off is saved" '[[ "$(db "select is_hidden from record_types where id=$(type_id)")" == f ]]'
save_record "3 Mar 2027"
open_add_record; open_types Password; click option Username; wait_dialogs "Add Record" 10; save_record dana
check "the hidden type has an eye and stars, and the shown one neither" 'has_control button "Show $MN" && no_control button "Show $RD" && no_text S1234567 && has_text "3 Mar 2027"'
frame I1-a
click button "Show $MN"; wait_text S1234567 5 || die "the eye showed nothing"
frame I1-b

log "== after a reload the type is still yours, and another item can use it"
reload_unlock
open_item Pool; open_add_record; open_types Password; type_list_ready || die "types did not load"
check "Your types lists both, in name order" '[[ "$(own_options)" == "$MN|$RD" ]] && has_text "Your types"'
click option "$MN"; wait_dialogs "Add Record" 10
save_record P-77
check "DB: the second item's record points at the same type" '[[ "$(record_type_of)" == "$MNID" ]]'
open_add_record; open_types Password; new_type
fill_label Name " membership   NUMBER "; ab press Tab >/dev/null; frames
check "a name that differs only by case and spacing is one you have" '[[ "$(name_message)" == "You already have “${MN}”." ]] && has_control button "Use $MN"'
click_last button Cancel; wait_dialogs "Add Record|Type" 10 || die "Cancel did not go back to the list"
check "Cancel goes back to the list, on New type" '[[ "$(focus_name)" == "New type" ]]'
EMAIL_AT="$(option_at Email)"
new_type; click_last button Close
check "New Type's Close goes back to the list, on New type" 'wait_dialogs "Add Record|Type" 5 && [[ "$(focus_name)" == "New type" ]]'
new_type; press Escape
check "Escape does too" 'wait_dialogs "Add Record|Type" 5 && [[ "$(focus_name)" == "New type" ]]'
new_type; [[ "$(beside_sheet "$EMAIL_AT")" == true ]] || die "Email's place in the list is under the New Type form"
press_at "$EMAIL_AT"
check "so does a press outside, and it picks nothing where the list opens under it" 'wait_dialogs "Add Record|Type" 5 && [[ "$(focus_name)" == "New type" && "$(type_options)" == *"|Password*|"* ]]'
press_at "195 20"
check "a press outside the list closes the sheet, leaves the form, and puts focus back on Type" 'wait_dialogs "Add Record" 5 && [[ "$(js "const e = document.activeElement; e.getAttribute(\"aria-haspopup\") + \"|\" + e.innerText.trim()")" == "dialog|Password" ]]'
click button Cancel; wait_dialogs "" 10

log "== taps that go on while the sheet closes still make one type, and a long name"
open_add_record; open_types Password; new_type; fill_label Name "$LONG"
TYPES="$(db "select count(*) from record_types where clerk_user_id='$UA'")"
js "$JS_BYNAME var adding = byName(\"Add type\"); var taps = setInterval(() => adding.isConnected ? adding.click() : clearInterval(taps), 20)" >/dev/null
wait_dialogs "Add Record" 10 || die "Add type did not close the sheet for $LONG"
sleep 1 # a second POST would land by now
check "taps from the first save until the sheet is gone make one type" '[[ "$(db "select count(*) from record_types where clerk_user_id='"'$UA'"'")" == $((TYPES + 1)) ]]'
frame F2-b
save_record 91234567
open_add_record; open_types Password; add_type "$CAPS"
# This name overflows by under a pixel, which scrollWidth rounds away, so the text is measured.
field="$(js "$JS_BYNAME const d = byName(\"Type $CAPS\").querySelector(\"div\"); const r = document.createRange(); r.selectNodeContents(d); r.getBoundingClientRect().width + \" \" + d.getBoundingClientRect().width + \" \" + getComputedStyle(d).textOverflow")"
log "  Type field: text width, box width, text-overflow = $field"
check "a 30-character name too wide for the Type field ends in an ellipsis" 'awk "{ exit !(\$1 > \$2 && \$3 == \"ellipsis\") }" <<<"$field"'
frame F2-c
click button Cancel; wait_dialogs "" 10
open_add_record; open_types Password; add_type "$WIDE"
save_record wide-value
check "with 30 capital Ws as the type, its buttons stay on the screen" '[[ "$(inside_screen "Copy $WIDE")" == true && "$(inside_screen "Show $WIDE")" == true ]]'
frame I1-c-wide
open_add_record; open_types Password; new_type
fill_label Name "$WIDE"; ab press Tab >/dev/null; frames
check "the message and the Use button stay on one line, inside the screen" '[[ "$(js "(() => { const d = [...document.querySelectorAll(\"[role=dialog]\")].pop(); const m = d.querySelector(\"p[id$=-msg]\"); const b = [...d.querySelectorAll(\"button\")].pop(); return m.offsetHeight === 16 && m.scrollWidth > m.clientWidth && b.offsetHeight === 40 && b.getBoundingClientRect().right <= innerWidth })()")" == true ]]'
frame N1-g-wide
press Escape; press Escape; wait_dialogs "Add Record" 10; click button Cancel; wait_dialogs "" 10
open_item Pool
open_add_record; open_types Password; click option "$LONG"; wait_dialogs "Add Record" 10; save_record 91234567
frame I1-c

log "== the types load: slow, then failing, then Retry"
reload_unlock; open_item Gym
net_fail_start GET /protected/record-types "$NETLOG-slow-get.log" 4000 || die "interception"
open_add_record; open_types Password
frame L1-e
check "while the types load, a spinner shows and New type is off" '[[ "$(js "Boolean(document.querySelector(\"[aria-label=\\\"Loading your types\\\"]\")) + \"|\" + [...document.querySelectorAll(\"[role=dialog] button\")].pop().disabled")" == "true|true" ]]'
type_list_ready || die "types never loaded"
net_fail_stop
click_last button Close; wait_dialogs "Add Record" 10; click button Cancel; wait_dialogs "" 10
reload_unlock; open_item Gym
net_fail_start GET /protected/record-types "$NETLOG-get.log" || die "interception"
open_add_record; open_types Password
wait_text "Couldn't load your types." 10 || die "no load error"
check "a failed load shows Retry in the list, keeps New type off and raises no toast" '[[ -z "$(js "$JS_TOAST")" ]] && has_control button Retry && [[ "$(js "[...document.querySelectorAll(\"[role=dialog] button\")].pop().disabled")" == true ]]'
frame L1-f
click button Retry; wait_text "Couldn't load your types." 10
net_fail_stop
click button Retry
check "Retry loads them" 'type_list_ready && has_text "$MN"'
click_last button Close; wait_dialogs "Add Record" 10; click button Cancel; wait_dialogs "" 10

log "== a type whose second step fails is listed unreadable"
open_add_record; open_types Password; new_type
fill_label Name "Locker Code"; NEEDLES+=("Locker Code")
net_fail_start PUT '/protected/record-types/*' "$NETLOG-put.log" || die "interception"
click button "Add type"
wait_text "Not fully saved" 15 || die "no partial-save toast"
net_fail_stop
check "the list is back, with Couldn't decrypt as a row you can't pick" 'wait_dialogs "Add Record|Type" 5 && wait_text "Couldn'"'"'t decrypt" 10 && [[ "$(type_options)" != *"Couldn'"'"'t decrypt"* ]]'
frame L1-g
dismiss_toasts; click_last button Close; wait_dialogs "Add Record" 10; click button Cancel; wait_dialogs "" 10

log "== a record whose second step fails keeps your type"
go_dashboard; add_item Locker types-locker
open_item Locker; open_add_record; open_types Password; click option "$MN"; wait_dialogs "Add Record" 10
fill_label Value L-1
net_fail_start PUT '/protected/records/*' "$NETLOG-record-put.log" || die "interception"
click button Save; wait_text "Not fully saved" 15 || die "no partial-save toast"
wait_dialogs "" 10; settle; net_fail_stop
click button "Couldn't decrypt"; wait_dialogs "Update Record" 10 || die "the unreadable record did not open"
check "its form opens on the type it was created with" 'has_control button "Type $MN"'
frame record-unreadable-keeps-type
dismiss_toasts
save_record L-2
check "DB: saved again, it still points at the type" '[[ "$(record_type_of)" == "$MNID" ]] && has_control button "Show $MN"'

log "== a record keeps its type after the type is deleted"
r="$(vault api.sh a good DELETE "/record-types/$MNID")"; [[ "${r%% *}" == 204 ]] || die "delete type: $r"
reload_unlock; open_item Locker
click button "$MN"; wait_dialogs "Update Record" 10 || die "the record did not open"
open_types "$MN"; type_list_ready || die "types did not load"
check "the deleted type is not listed and no row has a tick" '[[ "$(type_options)" != *"$MN"* && "$(type_options)" != *"*"* ]]'
click option Password; wait_dialogs "Update Record" 10
open_types Password
check "after picking another type, you can go back to it" '[[ "$(type_options)" == *"|$MN" ]]'
click option "$MN"; wait_dialogs "Update Record" 10
save_record L-3
check "DB: it still points at the deleted type" '[[ "$(record_type_of)" == "$MNID" ]]'
settle_records() { wait_js "$JS_ITEM_READY" 20; }
log "== your types: rename, Hide value and delete, from a fresh list"
# edit_open <name>: from an open Type list, open Update Type for that row.
edit_open() { type_list_ready || die "types did not load"; click button "Edit $1"; wait_js "($JS_DIALOGS).endsWith('|Update Type')" 10 || die "Update Type did not open for $1"; }
# touch <steps of cdp/touch.mjs>
touch_app() { node "$LIB_DIR/cdp/touch.mjs" "$(ab get cdp-url | sed 's#.*:\([0-9]*\)/devtools.*#\1#')" "$@"; }
# centre_of <page expression for an element>: "x y" of its middle.
centre_of() { js "(() => { const r = ($1).getBoundingClientRect(); return Math.round(r.x + r.width / 2) + ' ' + Math.round(r.y + r.height / 2) })()"; }
last_dialog='[...document.querySelectorAll("[role=dialog]")].pop()'
dialog_button() { echo "[...$last_dialog.querySelectorAll('button')].find((b) => b.innerText.trim() === '$1')"; }
# row_y <type name>: the middle of that type's row, which is its edit button's.
row_y() { local xy; xy="$(centre_of "document.querySelector('[aria-label=\"Edit $1\"]')")"; echo "${xy#* }"; }
# rows_at_rest: every row sits where it started.
rows_at_rest() { wait_js '[...document.querySelectorAll("[role=dialog] button[aria-label^=Edit]")].every((e) => Math.abs(e.getBoundingClientRect().right - e.closest("[data-options]").getBoundingClientRect().right) < 1)' 5; }
confirm_text() { js 'document.querySelector("#modal-confirm-delete p")?.innerText'; }
live_uses() { db "select count(*) from records r join items i on i.id = r.item_id where r.record_type_id = $1 and r.deleted_at is null and i.deleted_at is null"; }
delete_says() { # delete_says <count> <name>
  local q="Do you really want to delete this type?"
  case "$1" in
    0) echo "$q No records use it." ;;
    1) echo "$q 1 record uses it and will still show “${2}”. You won't be able to pick it again." ;;
    *) echo "$q $1 records use it and will still show “${2}”. You won't be able to pick it again." ;;
  esac
}
open_record() { click_first button "$1"; wait_dialogs "Update Record" 10 || die "the $1 record did not open"; }
close_sheet() { click_last button Close; wait_dialogs "$1" 10 || die "the sheet did not close"; }
close_form() { click button Cancel; wait_dialogs "" 10 || die "the record form did not close"; settle; }
holds() { grep -c "^hold $1" "$2" || true; }

for id in $(db "select id from record_types where clerk_user_id='$UA' and deleted_at is null"); do
  r="$(vault api.sh a good DELETE "/record-types/$id")"; [[ "${r%% *}" == 204 ]] || die "delete type $id: $r"
done
reload_unlock
add_item Club types-club; add_item Library types-library
GYM="Gym Number"; PN="Passport Number"; LK="Licence Key"; LC="Locker Code"
NEEDLES+=("gym number" "$GYM" "$PN" "$LK")

open_item Club; open_add_record; open_types Password; add_type "$MN"; MID="$(type_id)"; save_record M-111
open_add_record; open_types Password; add_type "$LK"; LKID="$(type_id)"; save_record K-1
open_add_record; open_types Password; add_type "$PN"; PNID="$(type_id)"; close_form
open_item Library; open_add_record; open_types Password; click option "$MN"; wait_dialogs "Add Record" 10; save_record M-222
r="$(vault api.sh a good DELETE "/record-types/$LKID")"; [[ "${r%% *}" == 204 ]] || die "delete $LK: $r"
open_item Club; open_add_record; open_types Password; type_list_ready || die "types did not load"
frame L1-b
check "each of your types has an edit button, outside the listbox, which owns their options" '[[ "$(js "[...document.querySelectorAll(\"[role=dialog] button[aria-label^=Edit]\")].map((b) => b.getAttribute(\"aria-label\") + (b.closest(\"[role=listbox]\") ? \"!\" : \"\")).join(\",\")")" == "Edit $MN,Edit $PN" && "$(js "const l = document.querySelector(\"[role=listbox]\"); l.getAttribute(\"aria-owns\").split(\" \").map((i) => document.getElementById(i).innerText.trim()).join(\",\")")" == "$MN,$PN" ]]'
focus_button Username; press ArrowDown
check "the arrow keys go on from a built-in type to yours" '[[ "$(focused)" == "$MN" ]]'
press Tab; first="$(focused)"; press Tab; press Tab
check "Tab reaches each edit button" '[[ "$first" == "Edit $MN" && "$(focused)" == "Edit $PN" ]]'
click option "$MN"; wait_dialogs "Add Record" 10; open_types "$MN"; type_list_ready
frame L1-c

log "== Update Type, and what the delete dialog says"
edit_open "$MN"
check "Update Type opens on the saved name and switch, with the cursor in Name" '[[ "$(focus_name)" == Name && "$(name_input)" == "$MN" && "$(js "$last_dialog.querySelector(\"input[type=checkbox]\").checked")" == true && -z "$(name_message)" ]] && has_control button "Delete $MN" && no_control button "Close menu"'
frame U1-a
fill_label Name "passport number"; click_last button Save; frames
check "another type's name is refused and the button still says Save" '[[ "$(name_message)" == "You already have “${PN}”." && "$(dialogs)" == "Add Record|Update Type" ]] && has_control button Save'
frame U1-c
fill_label Name "gym number"; click_switch "Hide value"; frames
check "the green line says what will be saved" '[[ "$(name_message)" == "Saves as “${GYM}”." ]]'
frame U1-b
click_last button Cancel; wait_dialogs "Add Record|Type" 10 || die "Cancel did not go back to the list"
check "Cancel goes back to the list, on that type's edit button" '[[ "$(focused)" == "Edit $MN" ]]'
edit_open "$MN"; press Escape
check "Escape does too" 'wait_dialogs "Add Record|Type" 5 && [[ "$(focused)" == "Edit $MN" ]]'
EMAIL_AT="$(option_at Email)"
edit_open "$MN"; fill_label Name "dropped"; [[ "$(beside_sheet "$EMAIL_AT")" == true ]] || die "Email's place in the list is under the Update Type form"
press_at "$EMAIL_AT"
check "so does a press outside, and it picks nothing where the list opens under it" 'wait_dialogs "Add Record|Type" 5 && [[ "$(focused)" == "Edit $MN" && "$(type_options)" == *"|$MN*|"* ]]'
edit_open "$MN"
check "what you typed before you left is gone" '[[ "$(name_input)" == "$MN" ]]'
touch_app tap $EMAIL_AT; frames
check "a finger tap outside goes back too, and picks nothing" 'wait_dialogs "Add Record|Type" 5 && sleep 1 && [[ "$(dialogs)" == "Add Record|Type" && "$(type_options)" == *"|$MN*|"* ]]'
edit_open "$MN"; click_last button "Delete $MN"; wait_dialogs "Add Record|Update Type|Are you sure?" 10 || die "no confirm"
check "the dialog counts the two records that use it, as psql does" '[[ "$(live_uses "$MID")" == 2 && "$(confirm_text)" == "$(delete_says 2 "$MN")" ]]'
frame D1-a
press Escape
check "Escape closes only the confirm dialog" 'wait_dialogs "Add Record|Update Type" 5'
net_fail_start DELETE '/protected/record-types/*' "$NETLOG-delete.log" || die "interception"
click_last button "Delete $MN"; click_last button Delete; wait_text "Network Error" 10 || die "the failed DELETE raised no toast"
frame D1-c
net_fail_stop; dismiss_toasts
click_last button Cancel; wait_dialogs "Add Record|Update Type" 5 || die "Cancel did not close the confirm"
check "a failed delete keeps the type" '[[ "$(db "select count(*) from record_types where id=$MID and deleted_at is null")" == 1 ]]'
click_last button Cancel; wait_dialogs "Add Record|Type" 10
edit_open "$PN"; click_last button "Delete $PN"; wait_dialogs "Add Record|Update Type|Are you sure?" 10
check "an unused type says no records use it, as psql does" '[[ "$(live_uses "$PNID")" == 0 && "$(confirm_text)" == "$(delete_says 0 "$PN")" ]]'
frame D1-d
click_last button Cancel; wait_dialogs "Add Record|Update Type" 5; click_last button Cancel; wait_dialogs "Add Record|Type" 10
close_sheet "Add Record"; close_form

log "== a failed update, then Hide value off and on with a value revealed"
click_first button "Show $MN"; wait_text M-111 5 || die "the eye showed nothing"
open_record "$MN"; open_types "$MN"; edit_open "$MN"
fill_label Name "gym number"; click_switch "Hide value"
net_fail_start PUT '/protected/record-types/*' "$NETLOG-update.log" || die "interception"
click_last button Save; wait_text "Network Error" 10 || die "the failed PUT raised no toast"
frame U1-e
check "a failed save keeps the sheet and your changes" '[[ "$(dialogs)" == "Update Record|Update Type" && "$(name_input)" == "gym number" && "$(js "$last_dialog.querySelector(\"input[type=checkbox]\").checked")" == false && "$(db "select is_hidden from record_types where id=$MID")" == t ]]'
net_fail_stop; dismiss_toasts
fill_label Name "$MN"; click_last button Save; wait_dialogs "Update Record|Type" 10 || die "Save did not go back to the list"
check "with Hide value off the value is plain and has no eye" 'wait_text M-111 10 && settle_records && no_control button "Show $MN"'
edit_open "$MN"; click_switch "Hide value"; click_last button Save; wait_dialogs "Update Record|Type" 10 || die "Save did not go back to the list"
check "with Hide value on again, the value you revealed is back to stars" 'wait_js "!document.body.innerText.includes(\"M-111\") && !!document.querySelector(\"button[aria-label=\\\"Show $MN\\\"]\")" 10'

log "== a rename: double taps send one PUT, and only what is on screen reloads"
edit_open "$MN"; fill_label Name "gym number"
ab network requests --clear >/dev/null
net_fail_start PUT '/protected/record-types/*' "$NETLOG-slow-update.log" 2500 || die "interception"
save_at="$(centre_of "$(dialog_button Save)")"
touch_app tap $save_at wait 60 tap $save_at
frame U1-d
js "const saving = $(dialog_button Save); var taps = setInterval(() => saving.isConnected ? saving.click() : clearInterval(taps), 20)" >/dev/null
touch_app tap $save_at
wait_dialogs "Update Record|Type" 15 || die "Save did not go back to the list"
sleep 1 # a second PUT would land by now
net_fail_stop
check "taps until the form is gone send one PUT" '[[ "$(holds PUT "$NETLOG-slow-update.log")" == 1 ]]'
reqs="$(net_lines --filter /protected | grep -v ' OPTIONS ' || true)"; log "$reqs"
check "a rename is one PUT, at most one GET of the types and one GET of the open item's records" '[[ "$(grep -c " PUT .*/record-types/" <<<"$reqs")" == 1 && "$(grep -c " GET .*/protected/record-types" <<<"$reqs")" -le 1 && "$(grep -c " GET .*/protected/records" <<<"$reqs")" == 1 ]]'
check "the list and the Type field read the new name" '[[ "$(own_options)" == "$GYM|$PN" ]] && has_control button "Type $GYM"'
close_sheet "Update Record"; close_form
check "the first item shows the new name" 'has_control button "$GYM" && no_control button "$MN"'
open_item Library
check "and so does the second" 'has_control button "$GYM"'

log "== deleting a type in use: Cancel, then taps until the dialog is gone"
open_item Club
open_record "$GYM"; open_types "$GYM"; edit_open "$GYM"; click_last button "Delete $GYM"; wait_dialogs "Update Record|Update Type|Are you sure?" 10
click_last button Cancel
check "Cancel leaves Update Type open" 'wait_dialogs "Update Record|Update Type" 5'
click_last button "Delete $GYM"; wait_dialogs "Update Record|Update Type|Are you sure?" 10
net_fail_start DELETE '/protected/record-types/*' "$NETLOG-slow-delete.log" 2500 || die "interception"
delete_at="$(centre_of "$(dialog_button Delete)")"
touch_app tap $delete_at wait 60 tap $delete_at
frame D1-b
js "const deleting = $(dialog_button Delete); var taps = setInterval(() => deleting.isConnected ? deleting.click() : clearInterval(taps), 20)" >/dev/null
wait_dialogs "Update Record|Type" 15 || die "the delete did not go back to the list"
sleep 1
net_fail_stop
check "taps until the dialog is gone send one DELETE" '[[ "$(holds DELETE "$NETLOG-slow-delete.log")" == 1 && "$(db "select count(*) from record_types where id=$MID and deleted_at is not null")" == 1 ]]'
check "the type left the list, and this record still reads it with no row ticked" 'wait_js "!document.querySelector(\"[aria-label=\\\"Edit $GYM\\\"]\")" 10 && [[ "$(own_options)" == "$PN" && "$(type_options)" != *"*"* ]] && has_control button "Type $GYM"'
frame L2-b
close_sheet "Update Record"; close_form
check "the first item still shows the name, hidden" 'has_control button "$GYM" && has_control button "Show $GYM"'
open_item Library
check "and so does the second" 'has_control button "$GYM"'

log "== deleting the type a new record had picked"
r="$(vault api.sh a good DELETE "/record-types/$PNID")"; [[ "${r%% *}" == 204 ]] || die "delete $PN: $r"
reload_unlock; open_item Club; open_add_record; open_types Password; add_type "$LK"; LKID="$(type_id)"; save_record K-2
open_add_record; open_types Password; add_type "$PN"; open_types "$PN"; click option "$LK"; wait_dialogs "Add Record" 10
open_types "$LK"; edit_open "$LK"; click_last button "Delete $LK"; wait_dialogs "Add Record|Update Type|Are you sure?" 10
check "one record reads 1 record uses it, as psql does" '[[ "$(live_uses "$LKID")" == 1 && "$(confirm_text)" == "$(delete_says 1 "$LK")" ]]'
frame D1-e
click_last button Delete; wait_dialogs "Add Record|Type" 10 || die "the delete did not go back to the list"
check "the new record's Type is back on Password" 'wait_js "[...document.querySelectorAll(\"[role=option]\")].some((o) => o.innerText.trim() === \"Password\" && o.getAttribute(\"aria-selected\") === \"true\")" 5 && has_control button "Type Password"'
frame L2-a

log "== a half-saved type opens, and saving it repairs it"
new_type; fill_label Name "$LC"
net_fail_start PUT '/protected/record-types/*' "$NETLOG-partial.log" || die "interception"
click button "Add type"; wait_text "Not fully saved" 15 || die "no partial-save toast"
net_fail_stop; LCID="$(type_id)"
wait_dialogs "Add Record|Type" 5; wait_text "Couldn't decrypt" 10
frame L1-g
dismiss_toasts
edit_open "Couldn't decrypt"
check "it opens with an empty name and the switch as saved" '[[ "$(name_input)" == "" && "$(js "$last_dialog.querySelector(\"input[type=checkbox]\").checked")" == true ]] && has_control button "Delete Couldn'"'"'t decrypt"'
frame U1-f
fill_label Name "$LC"; click_last button Save; wait_dialogs "Add Record|Type" 10 || die "the repair did not save"
check "the row now reads its name and can be picked" '[[ "$(own_options)" == *"$LC"* ]] && no_text "Couldn'"'"'t decrypt"'
close_sheet "Add Record"; close_form; reload_unlock; open_item Club; open_add_record; open_types Password; type_list_ready
check "after a reload it still does, under the same row" '[[ "$(own_options)" == *"$LC"* && "$(db "select count(*) from record_types where id=$LCID and deleted_at is null")" == 1 ]]'

log "== New type stays off while a type is being added"
new_type; fill_label Name "Customer ID"; TYPES="$(db "select count(*) from record_types where clerk_user_id='$UA'")"
net_fail_start POST /protected/record-types "$NETLOG-cancel-post.log" 3000 || die "interception"
click button "Add type"; click_last button Cancel; wait_dialogs "Add Record|Type" 5
check "after Cancel during a slow save, New type is off and focus stays in the sheet" '[[ "$(js "$(dialog_button "New type").disabled")" == true && "$(in_dialog)" == true ]]'
type_list_ready || die "New type never came back on"
net_fail_stop
check "and one type was added" '[[ "$(db "select count(*) from record_types where clerk_user_id='"'$UA'"'")" == $((TYPES + 1)) ]]'

log "== eight types: the list scrolls and New type stays in place"
for n in "Date of Birth" "iCloud ID" "Loyalty Card" "Account Number"; do add_type "$n"; open_types "$n"; done
add_type "Member Since"; open_types "Member Since"; type_list_ready
frame L1-d
check "eight types, a scrolling list, and New type on screen" '[[ "$(js "const o = document.querySelector(\"[data-options]\").parentElement; document.querySelectorAll(\"[role=dialog] button[aria-label^=Edit]\").length + \"|\" + (o.scrollHeight > o.clientHeight) + \"|\" + ($(dialog_button "New type").getBoundingClientRect().bottom <= innerHeight)")" == "8|true|true" ]]'
js 'document.querySelector("[data-options]").parentElement.scrollTop = 10000' >/dev/null; frames
check "it is scrolled to the end" '[[ "$(js "document.querySelector(\"[data-options]\").parentElement.scrollTop > 100")" == true ]]'
frame L1-d-end
y="$(row_y "Account Number")"
touch_app down 150 "$y" move 150 "$((y + 150))" up wait 600
check "a finger that slides down on one of your rows scrolls the list back" '[[ "$(js "document.querySelector(\"[data-options]\").parentElement.scrollTop < 100")" == true ]]'
for id in $(db "select id from record_types where clerk_user_id='$UA' and deleted_at is null"); do
  vault api.sh a good DELETE "/record-types/$id" >/dev/null
done
close_sheet "Add Record"; close_form

log "== swiping one of your types"
reload_unlock; open_item Club; open_add_record; open_types Password; add_type "$MN"; SID="$(type_id)"; open_types "$MN"; add_type "$PN"
open_types "$PN"; click option Password; wait_dialogs "Add Record" 10; open_types Password; type_list_ready
y="$(row_y "$MN")"
touch_app down 300 "$y" move 190 "$y" shot "$EV/L3-a.png" up wait 800
check "110 px and release slides back, with no dialog" '[[ "$(dialogs)" == "Add Record|Type" ]] && rows_at_rest'
touch_app down 300 "$y" move 130 "$y" move 260 "$y" up wait 1000
check "past 140 px and back within 500 ms raises no dialog" '[[ "$(dialogs)" == "Add Record|Type" ]] && rows_at_rest'
ab mouse move 300 "$y" >/dev/null; ab mouse down >/dev/null; ab mouse move 130 "$y" >/dev/null; ab mouse move 260 "$y" >/dev/null; ab mouse up >/dev/null; sleep 1
check "the same with a mouse" '[[ "$(dialogs)" == "Add Record|Type" ]] && rows_at_rest'
net_fail_start DELETE '/protected/record-types/*' "$NETLOG-swipe-delete.log" || die "interception"
touch_app down 320 "$y" move 130 "$y" up
wait_dialogs "Add Record|Type|Are you sure?" 5 || die "a long swipe asked nothing"
frame L3-b
click_last button Delete; wait_text "Network Error" 10 || die "the failed DELETE raised no toast"
frame L3-d
net_fail_stop; dismiss_toasts
click_last button Cancel
check "Cancel slides the row back" 'wait_dialogs "Add Record|Type" 5 && rows_at_rest'
net_fail_start DELETE '/protected/record-types/*' "$NETLOG-swipe-slow.log" 2500 || die "interception"
touch_app down 320 "$y" move 130 "$y" up
wait_dialogs "Add Record|Type|Are you sure?" 5 || die "a long swipe asked nothing"
delete_at="$(centre_of "$(dialog_button Delete)")"
touch_app tap $delete_at wait 60 tap $delete_at
frame L3-c
js "const deleting = $(dialog_button Delete); var taps = setInterval(() => deleting.isConnected ? deleting.click() : clearInterval(taps), 20)" >/dev/null
wait_dialogs "Add Record|Type" 15 || die "the swipe delete did not finish"
sleep 1
net_fail_stop
check "swipe then Delete sends one DELETE and the row goes" '[[ "$(holds DELETE "$NETLOG-swipe-slow.log")" == 1 && "$(db "select count(*) from record_types where id=$SID and deleted_at is not null")" == 1 ]] && wait_js "!document.querySelector(\"[aria-label=\\\"Edit $MN\\\"]\")" 5'
close_sheet "Add Record"

log "== a slow delete you walk away from leaves what you opened next alone"
open_types Password; add_type "Spare One"; open_types "Spare One"; add_type "Spare Two"; NEEDLES+=("Spare One" "Spare Two")
live_types() { db "select count(*) from record_types where clerk_user_id='$UA' and deleted_at is null"; }
# lands <count>: the held delete is still running now, and then leaves that many types.
lands() {
  [[ "$(live_types)" == $(($1 + 1)) ]] || die "the delete landed before the next step was ready"
  for _ in $(seq 40); do [[ "$(live_types)" == "$1" ]] && { sleep 1; return 0; }; sleep 0.25; done
  die "the held delete never landed"
}
LIVE="$(live_types)"
net_fail_start DELETE '/protected/record-types/*' "$NETLOG-left-delete.log" 5000 || die "interception"
open_types "Spare Two"; edit_open "Spare One"; click_last button "Delete Spare One"; wait_dialogs "Add Record|Update Type|Are you sure?" 10 || die "no confirm"
click_last button Delete; press Escape; press Escape; press Escape; wait_dialogs "Add Record" 5 || die "Escape did not leave the delete"
fill_label Value "still typing"; focus_label Value
lands $((LIVE - 1))
check "the sheet stays closed and the cursor stays in Value" '[[ "$(dialogs)" == "Add Record" && "$(focus_name)" == Value ]]'
open_types "Spare Two"; edit_open "Spare Two"; click_last button "Delete Spare Two"; wait_dialogs "Add Record|Update Type|Are you sure?" 10 || die "no confirm"
click_last button Delete; click_last button Cancel; wait_dialogs "Add Record|Update Type" 5; click_last button Cancel; wait_dialogs "Add Record|Type" 5
new_type; fill_label Name "half typed"
lands $((LIVE - 2))
check "a New Type form opened meanwhile keeps its text" '[[ "$(dialogs)" == "Add Record|New Type" && "$(name_input)" == "half typed" ]]'
net_fail_stop
check "the record form went back from the deleted type to Password" 'has_control button "Type Password"'
press Escape; press Escape; wait_dialogs "Add Record" 5; close_form

log "== a vault item swipes as before"
go_dashboard; wait_toast_gone 8
item_at='document.querySelector("[aria-label=\"Edit Library\"]")'
y="$(centre_of "$item_at")"; y="${y#* }"
mkdir -p "$EV/item-before" "$EV/item-after"
ab screenshot "$EV/item-before/item.png" >/dev/null
touch_app down 300 "$y" move 130 "$y" move 260 "$y" up wait 1000
check "past 140 px and back within 500 ms raises no dialog on an item either" '[[ "$(dialogs)" == "" ]]'
touch_app down 320 "$y" move 130 "$y" up
check "a long swipe still asks" 'wait_dialogs "Are you sure?" 5'
click button Cancel; wait_dialogs "" 5; sleep 1
ab screenshot "$EV/item-after/item.png" >/dev/null
check "after Cancel the item looks as it did before" 'node "$S/screens/pngdiff.mjs" "$EV/item-before" "$EV/item-after" | tee -a "$OUT"'
touch_app down 320 "$y" move 130 "$y" up; wait_dialogs "Are you sure?" 5
click_last button Delete; wait_dialogs "" 10
check "and Delete after a swipe removes it" 'wait_gone Library 10'
go_dashboard
for i in Gym Pool Locker Club; do click_edit_for "$i"; modal_open "Update Item"; confirm_delete "Delete $i" "Update Item"; settle; done

log "== the wire, logs, URLs, toasts and storage hold no plaintext"
ab network har stop "$HAR_A" >/dev/null
[[ "$(har_entries "$HAR_A")" -gt 0 ]] || die "A's HAR is empty"
for n in "${NEEDLES[@]}"; do
  if grep -qF -- "$n" "$HAR_A"; then log "  FAIL: the HAR contains $n"; fail=1; else log "  ok: the HAR does not contain $n"; fi
done
bad="$(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records|record-types)"))) | .request.postData.text | fromjson | select((.enc_version != 2) or ((.name // "") | IN("Address","Birthday","Email","Key","Password","Pin","Secret","Username")))] | length' "$HAR_A")"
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
rt="$(vault api.sh b good GET /record-types)"
check "B's API lists none of A's types" '[[ "${rt%% *}" == 200 && "$(jq length <<<"${rt#* }")" == 0 ]]'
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
click button "$ITEM_B"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "B's item did not open"; settle
open_add_record; open_types Password; type_list_ready || die "B's types did not load"
check "B's Type list holds none of A's types" '[[ "$(type_options)" == "${BUILT_INS/Password/Password*}" ]] && no_text "Your types"'
ab press Escape >/dev/null; wait_dialogs "Add Record" 10; click button Cancel; wait_dialogs "" 10; go_dashboard
ab network har stop "$HAR_B" >/dev/null
[[ "$(har_entries "$HAR_B")" -gt 0 ]] || die "B's HAR is empty"
check "every item request B sent carries B's category $BCAT, never $ACAT (sent: $(sent_category_ids "$HAR_B"))" '[[ "$(sent_category_ids "$HAR_B")" == "$BCAT" ]]'
check "B's dashboard never showed A's item" 'no_text "$ITEMA" && no_text "$ITEMF2" && has_text "$ITEM_B"'
check "DB: A's categories, items and records are unchanged" '[[ "$(a_digest "$UA")" == "$A_ROWS" ]]'
bearer_report "$HAR_B" > "$EV/smoke-b-bearer.txt"
log "  B's /protected requests: $(wc -l < "$EV/smoke-b-bearer.txt" | tr -d ' ') (status, sub): $(sort "$EV/smoke-b-bearer.txt" | uniq -c | tr '\n' ';')"
check "every /protected request B sent carries a Bearer token whose sub is B's, the first GET /protected/keys included, and none got 401" '[[ "$(wc -l < "$EV/smoke-b-bearer.txt")" -ge 4 ]] && ! grep -qv " $UB\$" "$EV/smoke-b-bearer.txt" && ! grep -q "^401 " "$EV/smoke-b-bearer.txt"'

finish
