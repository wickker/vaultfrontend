#!/usr/bin/env bash
# PR 12 live check. User A creates a category, items and a record in the UI, then edits each.
# Every request body must hold ciphertext with enc_version 2, the DB rows must hold
# ciphertext with enc_version 2, a reload plus unlock must show the plaintext, and search,
# sort and the category filter must run without a request. A create whose second step fails must
# show "Couldn't decrypt" and be fixable by saving it again.
# Needs a fresh API database (reset.sh), because the DB checks count A's rows. Setup gives
# A a Default category, so the counts below include it.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
EV="$(evidence_dir)"; OUT="$EV/records.txt"; HAR="$EV/records.har"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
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
go_categories() { go_profile; click_part button Categories; wait_js "$JS_CATEGORIES_READY" 20 || die "categories did not open"; }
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

E="$(date +%s)"
CAT="fe-cat-$E-verify"; ITEM="fe-b-item-$E-verify"; REC="hunter2-$E-verify"
CAT2="fe-cat-edited-$E-verify"; ITEM2="fe-b-item-edited-$E-verify"; REC2="hunter3-$E-verify"
ITEMA="fe-a-item-$E-verify"; ITEMF="fe-partial-$E-verify"; ITEMF2="fe-partial-fixed-$E-verify"
NEEDLES=("$CAT" "$ITEM" "$REC" "$CAT2" "$ITEM2" "$REC2" "$ITEMF" "$ITEMF2" "$ITEMA")

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from items where clerk_user_id='$UA'")$(db "select count(*) from categories where clerk_user_id='$UA'")" == 00 ]] || die "A already has items or categories; run reset.sh"

log "== A signs in and finishes key setup"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
"$S/setup.sh" a | tee -a "$OUT" || die "key setup for A"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load"
ab network har start --content text >/dev/null
reload_unlock

log "== A creates a category through Profile > Categories"
go_dashboard; go_categories; settle
click button "Add category"; modal_open "Add Category"
fill_label Name "$CAT"; shot a-03-add-category >/dev/null
save; waitfor_text "$CAT"; settle
check "the new category is listed" 'body_text | grep -qF "$CAT"'
check "DB: category stored as ciphertext, enc_version 2" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null and enc_version=2")" == 2 ]] && sealed categories name "'"'$CAT'"'"'

log "== A creates an item in that category"
go_dashboard
click button "Add item"; modal_open "Add Item"
fill_label Name "$ITEM"
pick_category "$CAT"
wait_control button "Category $CAT" 10 || die "category was not selected"
shot a-04-add-item >/dev/null
save; waitfor_text "$ITEM"; settle
check "dashboard lists the item" '[[ "$(tile_names)" == *"$ITEM"* ]]'
check "DB: item stored as ciphertext, enc_version 2" '[[ "$(db "select enc_version from items where deleted_at is null and clerk_user_id='"'$UA'"'")" == 2 ]] && sealed items name "'"'$ITEM'"'"'

log "== A creates a second item in the Default category, so sort and filter have two to order"
click button "Add item"; modal_open "Add Item"
fill_label Name "$ITEMA"
pick_category "Default"
save; waitfor_text "$ITEMA"; settle
check "dashboard lists both items" '[[ "$(tile_names)" == *"$ITEM"* && "$(tile_names)" == *"$ITEMA"* ]]'
check "DB: both items are ciphertext, enc_version 2" '[[ "$(db "select count(*) from items where enc_version=2 and deleted_at is null and clerk_user_id='"'$UA'"'")" == 2 ]] && sealed items name "'"'$ITEMA'"'"'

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
check "sort, filter and search sent no /protected/items request" '! ab network requests --filter /protected/items | grep -q /protected/items'
shot a-05-search >/dev/null
ab find label "Search items" fill "no-such-$E" >/dev/null
waitfor_text "No search results found for no-such-$E" 10
click button "Close search"
wait_edit_count 2 10 || { log "  FAIL: closing search did not restore the list"; fail=1; }

log "== A adds a record to the item"
click button "$ITEM"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
click button "Add record"; modal_open "Add Record"
fill_label Value "$REC"; shot a-06-add-record >/dev/null
save; waitfor_text "Password"; settle
check "the record is listed (value hidden for a password)" 'body_text | grep -qF "Password"'
check "DB: record stored as ciphertext, enc_version 2" '[[ "$(db "select enc_version from records where item_id in (select id from items where clerk_user_id='"'$UA'"' and deleted_at is null)")" == 2 ]] && sealed records value "'"'$REC'"'" && sealed records name "'"'Password'"'"'

log "== reload and unlock: plaintext comes back from the API's ciphertext"
reload_unlock
check "dashboard shows the item name" '[[ "$(tile_names)" == *"$ITEM"* ]]'
click button "$ITEM"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
check "item page shows the Password record" 'body_text | grep -qF "Password"'
shot a-07-after-reload >/dev/null

log "== A edits the record, the item and the category"
click button Password; modal_open "Update Record"
fill_label Value "$REC2"
click button "Type Password"; wait_dialogs "Update Record|Type" 10; click option Username; wait_dialogs "Update Record" 10
shot a-08-edit-record >/dev/null
save; waitfor_text "Username"; settle
check "the record shows its new type" 'body_text | grep -qF "Username" && ! body_text | grep -qF "Password"'
check "the edited value is on screen" 'body_text | grep -qF "$REC2"'
check "DB: edited record is ciphertext, enc_version 2" '[[ "$(db "select count(*) from records where enc_version=2 and item_id in (select id from items where clerk_user_id='"'$UA'"' and deleted_at is null)")" == 1 ]] && sealed records value "'"'$REC2'"'"'
go_dashboard
click_edit_for "$ITEM"; modal_open "Update Item"
fill_label Name "$ITEM2"; shot a-09-edit-item >/dev/null
save; waitfor_text "$ITEM2"; settle
check "DB: edited item is ciphertext, enc_version 2" '[[ "$(db "select count(*) from items where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 2 ]] && sealed items name "'"'$ITEM2'"'"'
go_categories; settle
click_edit_for "$CAT"; modal_open "Update Category"
fill_label Name "$CAT2"; shot a-10-edit-category >/dev/null
save; waitfor_text "$CAT2"; settle
check "DB: edited category is ciphertext, enc_version 2" '[[ "$(db "select count(*) from categories where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 2 ]] && sealed categories name "'"'$CAT2'"'"'
reload_unlock
check "after reload and unlock the item shows its edited name" 'body_text | grep -qF "$ITEM2"'
go_categories; settle
check "after reload and unlock the category shows its edited name" 'body_text | grep -qF "$CAT2"'
go_dashboard; click button "$ITEM2"; settle
check "after reload and unlock the record shows its edited value" 'body_text | grep -qF "$REC2"'
ab network requests --clear >/dev/null

log "== a create whose second step fails shows Couldn't decrypt and can be saved again"
go_dashboard
ab network route '**/protected/items/*' --abort >/dev/null
click button "Add item"; modal_open "Add Item"
fill_label Name "$ITEMF"
pick_category "$CAT2"
save; waitfor_text "Couldn't decrypt" 20; settle
ab network unroute >/dev/null
check "the toast tells the user to save it again" 'body_text | grep -qF "Not fully saved"'
check "the list shows a Couldn't decrypt tile instead of crashing" '[[ "$(tile_names)" == *"Couldn'"'"'t decrypt"* ]]'
check "the plaintext is nowhere on screen" '! body_text | grep -qF "$ITEMF"'
shot a-12-couldnt-decrypt >/dev/null
check "DB: the half-created row holds ciphertext" 'sealed items name "'"'$ITEMF'"'" && [[ "$(db "select count(*) from items where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 3 ]]'
click_edit_for "Couldn't decrypt"; modal_open "Update Item"
check "the modal opens with an empty name" '[[ -z "$(js "document.querySelector(\"[role=dialog] input\").value")" ]]'
fill_label Name "$ITEMF2"; save; waitfor_text "$ITEMF2"; settle
check "saving it again fixes it" '[[ "$(tile_names)" != *"Couldn'"'"'t decrypt"* ]]'
reload_unlock
check "after reload and unlock the fixed item reads correctly" '[[ "$(tile_names)" == *"$ITEMF2"* ]] && [[ "$(tile_names)" != *"Couldn'"'"'t decrypt"* ]]'

log "== the wire, logs, URLs, toasts and storage hold no plaintext"
ab network har stop "$HAR" >/dev/null
for n in "${NEEDLES[@]}"; do
  if grep -qF -- "$n" "$HAR"; then log "  FAIL: the HAR contains $n"; fail=1; else log "  ok: the HAR does not contain $n"; fi
done
bad="$(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records)"))) | .request.postData.text | fromjson | select((.enc_version != 2) or ((.name // "") | IN("Address","Birthday","Email","Key","Password","Pin","Secret","Username")))] | length' "$HAR")"
check "every browser POST and PUT of a category, item or record has enc_version 2 and no plaintext record type (bad: $bad)" '[[ "$bad" == 0 ]]'
nwrites="$(jq '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records)")))] | length' "$HAR")"
log "  $nwrites browser writes in the HAR; creates are a POST then a PUT: $(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/(categories|items|records)"))) | .request.method + " " + (.request.url | sub(".*/protected"; ""))] | join(", ")' "$HAR" | cut -c1-400)"
cons="$(ab console 2>&1)"
for n in "${NEEDLES[@]}"; do grep -qF -- "$n" <<<"$cons" && { log "  FAIL: console holds $n"; fail=1; }; done
log "  console checked against ${#NEEDLES[@]} needles"
store="$(ab eval '(async () => { const out = { l: { ...localStorage }, s: { ...sessionStorage }, c: document.cookie, i: [] }; for (const { name } of await indexedDB.databases()) out.i.push(name); return JSON.stringify(out) })()' | jq -r .)"
for n in "${NEEDLES[@]}"; do grep -qF -- "$n" <<<"$store" && { log "  FAIL: storage holds $n"; fail=1; }; done
log "  storage checked: $(jq -c '{local: (.l | keys), session: (.s | keys), idb: .i}' <<<"$store")"
check "the page URL carries no plaintext" '[[ "$(ab get url)" != *verify* ]]'
srv="$(vault api.sh a good GET /items?order_by=name_asc)"
check "the API's own listing of A's items holds no plaintext for version 2 rows" '! grep -qF -e "$ITEM2" -e "$ITEMF2" -e "$ITEMA" <<<"$srv"'

[[ $fail == 0 ]] && log "== result: PASS" || log "== result: FAIL"
exit $fail
