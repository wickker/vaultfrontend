#!/usr/bin/env bash
# PR 12 live check. User A creates a category, an item and a record in the UI, then edits
# each. Every request body must hold ciphertext with enc_version 2, the DB rows must hold
# ciphertext with enc_version 2, a reload plus unlock must show the plaintext, and search,
# sort and the category filter must run without a request. A version 1 category, item and
# record inserted with psql are migrated at setup (migration.sh covers the run), must display,
# and can be edited. A create whose
# second step fails must show "Couldn't decrypt" and be fixable by saving it again.
# Needs a fresh API database (down.sh, up.sh), because the DB checks count A's rows. A's version 1
# category exists before setup, so no Default is created for A here (default-category.sh covers that).
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/records.txt"; HAR="$EV/records.har"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
js() { ab eval "$1" | jq -r .; }
tile_names() { js '[...document.querySelectorAll("div.grid[class*=\"h-[80px]\"] p.font-semibold")].map(p => p.innerText).join("|")'; }
reload_unlock() {
  go_dashboard
  ab reload >/dev/null; sleep 1
  "$S/unlock.sh" a >/dev/null || die "A could not unlock after a reload"
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load after unlock"
}
go_dashboard() {
  local i
  for i in 1 2 3; do
    wait_js "$JS_DASHBOARD_READY" 2 2>/dev/null && return 0
    if [[ "$(js 'location.pathname.startsWith("/items/")')" == true ]]; then
      ab eval 'document.querySelector("h1").parentElement.querySelector("button").click()' >/dev/null
    elif [[ "$(js "Boolean(document.querySelector('div[class*=\"h-[52px]\"] > button'))")" == true ]]; then
      ab click 'div[class*="h-[52px]"] > button:first-child' >/dev/null
    else
      ab click 'button.rounded-full' >/dev/null
    fi
    sleep 0.5
  done
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open"
}
go_profile() { ab click 'div[class*="h-[52px]"] > button:last-child' >/dev/null; wait_js 'location.pathname === "/profile"' 10 || die "profile did not open"; }
go_categories() { go_profile; ab find role button click --name Categories >/dev/null; wait_js 'location.pathname === "/categories" && !document.querySelector(".animate-spin")' 20 || die "categories did not open"; }
# Click the button inside the smallest element whose own text is exactly $1 (icon buttons have no names).
click_edit_for() {
  ab eval "(() => { const p = [...document.querySelectorAll('p')].find(e => e.innerText.trim() === $(jq -Rn --arg t "$1" '$t')); const b = p?.closest('div.grid')?.querySelector('button'); if (!b) return false; b.setAttribute('data-vt', 'edit'); return true })()" | jq -e . >/dev/null || die "no row for $1"
  ab click '[data-vt=edit]' >/dev/null
}
modal_open() { wait_js "document.body.innerText.includes(\"$1\") && !!document.querySelector('input')" 10 || die "$1 modal did not open"; sleep 0.8; }
save() { sleep 0.8; ab find role button click --name Save --exact >/dev/null; }
waitfor_text() { wait_js "document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-20}" || die "text never showed: $1"; }
chip() { ab find role button click --name "$1" ${3:+--exact} >/dev/null; sleep 0.7; ab find role button click --name "$2" ${4:+--exact} >/dev/null; sleep 0.7; }
pick_category() {
  [[ "$(js "document.querySelector('form button').innerText.trim()")" == "$1" ]] && return 0
  ab click 'form button' >/dev/null; sleep 0.8; ab find role button click --name "$1" --exact >/dev/null
}
settle() { wait_js '!document.querySelector(".animate-spin")' 20; sleep 0.5; }
sealed() { # sealed <table> <col> <needle-sql-literal>: no row holds the plaintext
  [[ "$(db "select count(*) from $1 where $2 = $3")" == 0 ]]
}

E="$(date +%s)"
V1CAT="fe-v1-cat-$E-verify"; V1ITEM="fe-a-v1-item-$E-verify"; V1REC="fe-v1-rec-$E-verify"
V1CAT2="fe-v1-cat-edited-$E-verify"; V1ITEM2="fe-v1-item-edited-$E-verify"; V1REC2="fe-v1-rec-edited-$E-verify"
CAT="fe-cat-$E-verify"; ITEM="fe-b-item-$E-verify"; REC="hunter2-$E-verify"
CAT2="fe-cat-edited-$E-verify"; ITEM2="fe-b-item-edited-$E-verify"; REC2="hunter3-$E-verify"
ITEMF="fe-partial-$E-verify"; ITEMF2="fe-partial-fixed-$E-verify"
NEEDLES=("$CAT" "$ITEM" "$REC" "$CAT2" "$ITEM2" "$REC2" "$ITEMF" "$ITEMF2" "$V1CAT2" "$V1ITEM2" "$V1REC2")

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from items where clerk_user_id='$UA'")$(db "select count(*) from categories where clerk_user_id='$UA'")" == 00 ]] || die "A already has items or categories; run down.sh and up.sh for a fresh database"

log "== A signs in, a version 1 category, item and record are inserted with psql (the API refuses version 1 writes), then A finishes key setup"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
sql_seed() { db "insert into $1 ($2) values ($3) returning id" | head -1; }
V1CATID="$(sql_seed categories 'name, color, clerk_user_id, enc_version' "'$V1CAT', '#BF5268', '$UA', 1")"; log "[sql] v1 category id: $V1CATID"
V1ITEMID="$(sql_seed items 'name, clerk_user_id, category_id, enc_version' "'$V1ITEM', '$UA', $V1CATID, 1")"; log "[sql] v1 item id: $V1ITEMID"
V1RECID="$(sql_seed records 'name, value, item_id, enc_version' "'Username', '$V1REC', $V1ITEMID, 1")"; log "[sql] v1 record id: $V1RECID"
[[ "$V1CATID" =~ ^[0-9]+$ && "$V1ITEMID" =~ ^[0-9]+$ && "$V1RECID" =~ ^[0-9]+$ ]] || die "version 1 seed failed"
"$S/setup.sh" a | tee -a "$OUT" || die "key setup for A"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load"
ab network har start --content text >/dev/null
reload_unlock

log "== rows seeded as version 1 were migrated at setup, and display"
check "DB: the seeded category, item and record are version 2 and the names hold no plaintext" '[[ "$(db "select enc_version from categories where id=$V1CATID")$(db "select enc_version from items where id=$V1ITEMID")$(db "select enc_version from records where id=$V1RECID")" == 222 ]] && sealed categories name "'"'$V1CAT'"'" && sealed items name "'"'$V1ITEM'"'" && sealed records name "'"'Username'"'"'
check "dashboard shows the version 1 item" 'body_text | grep -qF "$V1ITEM"'
shot a-01-v1-item >/dev/null
go_categories; settle
check "categories page shows the version 1 category" 'body_text | grep -qF "$V1CAT"'
go_dashboard
ab find text "$V1ITEM" click >/dev/null; waitfor_text "$V1REC"
check "the item page shows the version 1 record value" 'body_text | grep -qF "$V1REC"'
shot a-02-v1-record >/dev/null

log "== A creates a category through Profile > Categories"
go_dashboard; go_categories; settle
ab click 'div.absolute button' >/dev/null; modal_open "Add Category"
ab fill 'input' "$CAT" >/dev/null; shot a-03-add-category >/dev/null
save; waitfor_text "$CAT"; settle
check "the new category is listed" 'body_text | grep -qF "$CAT"'
check "DB: category stored as ciphertext, enc_version 2" '[[ "$(db "select enc_version from categories where clerk_user_id='"'$UA'"' and id <> $V1CATID and deleted_at is null")" == 2 ]] && sealed categories name "'"'$CAT'"'"'

log "== A creates an item in that category"
go_dashboard
ab click 'button.rounded-full' >/dev/null; modal_open "Add Item"
ab fill 'form input' "$ITEM" >/dev/null
pick_category "$CAT"
wait_js "[...document.querySelectorAll('button')].some(b => b.innerText.trim() === $(jq -Rn --arg t "$CAT" '$t'))" 10 || die "category was not selected"
shot a-04-add-item >/dev/null
save; waitfor_text "$ITEM"; settle
check "dashboard lists the item" '[[ "$(tile_names)" == *"$ITEM"* ]]'
check "DB: item stored as ciphertext, enc_version 2" '[[ "$(db "select enc_version from items where id <> $V1ITEMID and deleted_at is null and clerk_user_id='"'$UA'"'")" == 2 ]] && sealed items name "'"'$ITEM'"'"'

log "== sort and filter run in the browser, with no request"
ab network requests --clear >/dev/null
check "Name (asc): version 1 item, then the new one" '[[ "$(tile_names)" == "$V1ITEM|$ITEM" ]]'
chip Sort "Name (desc)" x x
wait_js "[...document.querySelectorAll('div.grid[class*=\"h-[80px]\"] p.font-semibold')].map(p => p.innerText)[0] === $(jq -Rn --arg t "$ITEM" '$t')" 10 || { log "  FAIL: Name (desc) did not reorder"; fail=1; }
check "Name (desc) puts the new item first" '[[ "$(tile_names)" == "$ITEM|$V1ITEM" ]]'
chip Sort "Name (asc)" x x
chip All "$CAT" x
wait_js "document.querySelectorAll('div.grid[class*=\"h-[80px]\"]').length === 1" 10 || { log "  FAIL: category filter did not narrow"; fail=1; }
check "category filter keeps only the new item" '[[ "$(tile_names)" == "$ITEM" ]]'
chip "$CAT" All "" x
ab click 'div[class*="h-[92px]"] button' >/dev/null; ab fill 'div[class*="h-[92px]"] input' "b-item-$E" >/dev/null
wait_js "document.querySelectorAll('div.grid[class*=\"h-[80px]\"]').length === 1" 10 || { log "  FAIL: search did not narrow"; fail=1; }
check "search by a fragment of the decrypted name finds the item" '[[ "$(tile_names)" == "$ITEM" ]]'
check "sort, filter and search sent no /protected/items request" '! ab network requests --filter /protected/items | grep -q /protected/items'
shot a-05-search >/dev/null
ab fill 'div[class*="h-[92px]"] input' "no-such-$E" >/dev/null
waitfor_text "No search results found for no-such-$E" 10
ab click 'div[class*="h-[92px]"] button' >/dev/null
wait_js "document.querySelectorAll('div.grid[class*=\"h-[80px]\"]').length === 2" 10 || { log "  FAIL: closing search did not restore the list"; fail=1; }

log "== A adds a record to the item"
ab find text "$ITEM" click >/dev/null; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
ab click 'div.absolute button' >/dev/null; modal_open "Add Record"
ab fill 'form input' "$REC" >/dev/null; shot a-06-add-record >/dev/null
save; waitfor_text "Password"; settle
check "the record is listed (value hidden for a password)" 'body_text | grep -qF "Password"'
check "DB: record stored as ciphertext, enc_version 2" '[[ "$(db "select enc_version from records where item_id=(select id from items where id <> $V1ITEMID and clerk_user_id='"'$UA'"' and deleted_at is null)")" == 2 ]] && sealed records value "'"'$REC'"'" && sealed records name "'"'Password'"'"'

log "== reload and unlock: plaintext comes back from the API's ciphertext"
reload_unlock
check "dashboard shows the item name" '[[ "$(tile_names)" == *"$ITEM"* ]]'
ab find text "$ITEM" click >/dev/null; settle
check "item page shows the Password record" 'body_text | grep -qF "Password"'
shot a-07-after-reload >/dev/null

log "== A edits the record, the item and the category"
ab eval "document.querySelector('p.font-semibold')?.closest('div.rounded-md')?.setAttribute('data-vt','rec')" >/dev/null
ab click '[data-vt=rec]' >/dev/null; modal_open "Update Record"
ab fill 'form input' "$REC2" >/dev/null
ab find role button click --name Password --exact >/dev/null; sleep 0.8; ab find role button click --name Username --exact >/dev/null
shot a-08-edit-record >/dev/null
save; waitfor_text "Username"; settle
check "the record shows its new type" 'body_text | grep -qF "Username" && ! body_text | grep -qF "Password"'
check "the edited value is on screen" 'body_text | grep -qF "$REC2"'
check "DB: edited record is ciphertext, enc_version 2" '[[ "$(db "select count(*) from records where enc_version=2 and item_id=(select id from items where id <> $V1ITEMID and clerk_user_id='"'$UA'"' and deleted_at is null)")" == 1 ]] && sealed records value "'"'$REC2'"'"'
go_dashboard
click_edit_for "$ITEM"; modal_open "Update Item"
ab fill 'form input' "$ITEM2" >/dev/null; shot a-09-edit-item >/dev/null
save; waitfor_text "$ITEM2"; settle
check "DB: edited item is ciphertext, enc_version 2" '[[ "$(db "select count(*) from items where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 2 ]] && sealed items name "'"'$ITEM2'"'"'
go_categories; settle
click_edit_for "$CAT"; modal_open "Update Category"
ab fill 'input' "$CAT2" >/dev/null; shot a-10-edit-category >/dev/null
save; waitfor_text "$CAT2"; settle
check "DB: edited category is ciphertext, enc_version 2" '[[ "$(db "select count(*) from categories where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 2 ]] && sealed categories name "'"'$CAT2'"'"'
reload_unlock
check "after reload and unlock the item shows its edited name" 'body_text | grep -qF "$ITEM2"'
go_categories; settle
check "after reload and unlock the category shows its edited name" 'body_text | grep -qF "$CAT2"'
go_dashboard; ab find text "$ITEM2" click >/dev/null; settle
check "after reload and unlock the record shows its edited value" 'body_text | grep -qF "$REC2"'
ab network requests --clear >/dev/null

log "== the rows seeded as version 1 can be edited after the migration"
go_dashboard
click_edit_for "$V1ITEM"; modal_open "Update Item"
check "the Update Item modal is filled with the version 1 name" '[[ "$(js "document.querySelector(\"form input\").value")" == "$V1ITEM" ]]'
ab fill 'form input' "$V1ITEM2" >/dev/null; save; waitfor_text "$V1ITEM2"; settle
ab find text "$V1ITEM2" click >/dev/null; settle
ab eval "document.querySelector('p.font-semibold')?.closest('div.rounded-md')?.setAttribute('data-vt','rec')" >/dev/null
ab click '[data-vt=rec]' >/dev/null; modal_open "Update Record"
check "the Update Record modal is filled with the version 1 value" '[[ "$(js "document.querySelector(\"form input\").value")" == "$V1REC" ]]'
ab fill 'form input' "$V1REC2" >/dev/null; save; waitfor_text "$V1REC2"; settle
go_dashboard; go_categories; settle
click_edit_for "$V1CAT"; modal_open "Update Category"
ab fill 'input' "$V1CAT2" >/dev/null; save; waitfor_text "$V1CAT2"; settle
check "DB after: the three rows are version 2 and hold no plaintext" '[[ "$(db "select enc_version from categories where id=$V1CATID")$(db "select enc_version from items where id=$V1ITEMID")$(db "select enc_version from records where id=$V1RECID")" == 222 ]] && sealed categories name "'"'$V1CAT2'"'" && sealed items name "'"'$V1ITEM2'"'" && sealed records value "'"'$V1REC2'"'"'
reload_unlock
check "after reload and unlock the edited version 1 item shows" 'body_text | grep -qF "$V1ITEM2"'
shot a-11-v1-now-v2 >/dev/null

log "== a create whose second step fails shows Couldn't decrypt and can be saved again"
ab network route '**/protected/items/*' --abort >/dev/null
ab click 'button.rounded-full' >/dev/null; modal_open "Add Item"
ab fill 'form input' "$ITEMF" >/dev/null
pick_category "$CAT2"
save; waitfor_text "Couldn't decrypt" 20; settle
ab network unroute >/dev/null
check "the toast tells the user to save it again" 'body_text | grep -qF "Not fully saved"'
check "the list shows a Couldn't decrypt tile instead of crashing" '[[ "$(tile_names)" == *"Couldn'"'"'t decrypt"* ]]'
check "the plaintext is nowhere on screen" '! body_text | grep -qF "$ITEMF"'
shot a-12-couldnt-decrypt >/dev/null
check "DB: the half-created row holds ciphertext" 'sealed items name "'"'$ITEMF'"'" && [[ "$(db "select count(*) from items where enc_version=2 and clerk_user_id='"'$UA'"' and deleted_at is null")" == 3 ]]'
click_edit_for "Couldn't decrypt"; modal_open "Update Item"
check "the modal opens with an empty name" '[[ -z "$(js "document.querySelector(\"form input\").value")" ]]'
ab fill 'form input' "$ITEMF2" >/dev/null; save; waitfor_text "$ITEMF2"; settle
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
check "the API's own listing of A's items holds no plaintext for version 2 rows" '! grep -qF -e "$ITEM2" -e "$ITEMF2" -e "$V1ITEM2" <<<"$srv"'

[[ $fail == 0 ]] && log "== result: PASS" || log "== result: FAIL"
exit $fail
