#!/usr/bin/env bash
# PR 14 live check. A new user finishes setup and saves an item to "Default", which must be a
# real category that user owns: version 2, name sealed, color yellow. After a reload and unlock
# it still shows, and the reloads create no second one. User B then does the same and gets its
# own Default. No item request ever carries a category id the sender does not own.
# Needs a fresh API database (down.sh, up.sh), because A and B must have no key bundle.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/default-category.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
js() { ab eval "$1" | jq -r .; }
tile_names() { js '[...document.querySelectorAll("div.grid[class*=\"h-[80px]\"] p.font-semibold")].map(p => p.innerText).join("|")'; }
chip() { ab find role button click --name "$1" ${3:+--exact} >/dev/null; sleep 0.7; ab find role button click --name "$2" ${4:+--exact} >/dev/null; sleep 0.7; }
settle() { wait_js '!document.querySelector(".animate-spin")' 20; sleep 0.5; }
waitfor_text() { wait_js "document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-20}" || die "text never showed: $1"; }
reload_unlock() {
  ab reload >/dev/null; sleep 1
  "$S/unlock.sh" "$1" >/dev/null || die "$1 could not unlock after a reload"
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load after unlock"
}
add_item() { # add_item <name>: the + button, the typed name, and the category the modal preselects
  ab click 'button.rounded-full' >/dev/null
  wait_js 'document.body.innerText.includes("Add Item") && !!document.querySelector("form input")' 10 || die "Add Item modal did not open"
  ab fill 'form input' "$1" >/dev/null; sleep 0.8
  check "the modal preselects Default" 'body_text | grep -qx "Default"'
  shot "$2" >/dev/null
  ab find role button click --name Save --exact >/dev/null
  waitfor_text "$1"; settle
}
# item_bodies <har>: every category_id sent in a POST or PUT of an item
sent_category_ids() {
  jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/items"))) | .request.postData.text | fromjson | .category_id] | unique | join(",")' "$1"
}

E="$(date +%s)"; ITEM_A="fe-a-default-$E-verify"; ITEM_B="fe-b-default-$E-verify"
ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id in ('$UA','$UB')")$(db "select count(*) from categories where clerk_user_id in ('$UA','$UB')")" == 00 ]] || die "A or B already has keys or categories; run down.sh and up.sh for a fresh database"

log "== A signs in and finishes key setup; a real Default is created"
"$S/signout.sh" | tee -a "$OUT"
ab network har start --content text >/dev/null
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
wait_js "$JS_DASHBOARD_READY" 30 || die "A's dashboard did not load, or the + button stayed disabled"
shot a-01-dashboard-after-setup >/dev/null
check "DB: A has exactly one live category" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null")" == 1 ]]'
ACAT="$(db "select id from categories where clerk_user_id='$UA' and deleted_at is null")"
log "[db] A's category: $(db "select id, enc_version, color, left(name, 20) from categories where id=$ACAT")"
check "DB: it is A's, version 2, yellow, and its name is ciphertext" '[[ "$(db "select enc_version||color||(name <> '"'Default'"')::text from categories where id=$ACAT")" == "2#F4C578true" ]]'

log "== A saves an item to Default"
add_item "$ITEM_A" a-02-add-item
check "DB: the item is A's, version 2, and in A's category $ACAT" '[[ "$(db "select clerk_user_id||enc_version||category_id from items where name <> '"'$ITEM_A'"' and clerk_user_id='"'$UA'"'")" == "$UA""2""$ACAT" ]]'
check "DB: no plaintext item name" '[[ "$(db "select count(*) from items where name='"'$ITEM_A'"'")" == 0 ]]'

log "== reload and unlock: the item still shows under Default, and no second Default appears"
reload_unlock a
reload_unlock a
check "the item shows" '[[ "$(tile_names)" == "$ITEM_A" ]]'
chip All Default x x
wait_js "document.querySelectorAll('div.grid[class*=\"h-[80px]\"]').length === 1" 10 || log "  note: filter did not settle"
check "the category filter lists Default and keeps the item" '[[ "$(tile_names)" == "$ITEM_A" ]]'
shot a-03-after-reload-filter-default >/dev/null
check "DB: A still has exactly one live category after two reloads" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null")" == 1 ]]'
ab click 'div[class*="h-[52px]"] > button:last-child' >/dev/null; wait_js 'location.pathname === "/profile"' 10 || die "profile did not open"
ab find role button click --name Categories >/dev/null; wait_js 'location.pathname === "/categories" && !document.querySelector(".animate-spin")' 20 || die "categories did not open"
settle
check "the Categories page lists Default once and no id 1 stand-in" '[[ "$(js "[...document.querySelectorAll(\"p\")].filter(p => p.innerText.trim() === \"Default\").length")" == 1 ]]'
shot a-04-categories >/dev/null
HAR_A="$EV/default-category-a.har"; ab network har stop "$HAR_A" >/dev/null
check "every item request A sent carries A's category $ACAT (sent: $(sent_category_ids "$HAR_A"))" '[[ "$(sent_category_ids "$HAR_A")" == "$ACAT" ]]'
check "A's category requests are version 2 POST, PUT and no plaintext Default" '[[ "$(jq "[.log.entries[] | select((.request.method == \"POST\" or .request.method == \"PUT\") and (.request.url | test(\"/protected/categories\"))) | .request.postData.text | fromjson | select(.enc_version != 2 or .name == \"Default\")] | length" "$HAR_A")" == 0 ]]'
log "  A's category writes: $(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/categories"))) | .request.method + " " + (.request.url | sub(".*/protected"; ""))] | join(", ")' "$HAR_A")"

log "== B signs in on the same tab, finishes setup, and saves an item to Default"
ab eval 'document.querySelector("button.rounded-full").click()' >/dev/null; wait_js 'location.pathname === "/profile"' 10 || die "back to profile failed"
"$S/signout.sh" | tee -a "$OUT"
ab network har start --content text >/dev/null
"$S/signin.sh" b | tee -a "$OUT" || die "sign-in as B"
wait_js "$JS_DASHBOARD_READY" 30 || die "B's dashboard did not load, or the + button stayed disabled"
BCAT="$(db "select id from categories where clerk_user_id='$UB' and deleted_at is null")"
log "[db] A's category is $ACAT, B's is $BCAT"
check "B has its own category, not A's" '[[ -n "$BCAT" && "$BCAT" != "$ACAT" ]]'
check "DB: B's is version 2, yellow, name sealed" '[[ "$(db "select enc_version||color||(name <> '"'Default'"')::text from categories where id=$BCAT")" == "2#F4C578true" ]]'
add_item "$ITEM_B" b-01-add-item
check "DB: B's item is in B's category $BCAT" '[[ "$(db "select category_id from items where clerk_user_id='"'$UB'"'")" == "$BCAT" ]]'
HAR_B="$EV/default-category-b.har"; ab network har stop "$HAR_B" >/dev/null
check "every item request B sent carries B's category $BCAT, never $ACAT (sent: $(sent_category_ids "$HAR_B"))" '[[ "$(sent_category_ids "$HAR_B")" == "$BCAT" ]]'
check "B's dashboard never showed A's item" '! body_text | grep -qF "$ITEM_A"'
check "DB: A's category and item are unchanged" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"'")$(db "select category_id from items where clerk_user_id='"'$UA'"'")" == "1$ACAT" ]]'
"$S/signout.sh" >/dev/null

[[ $fail == 0 ]] && log "== result: PASS" || log "== result: FAIL"
exit $fail
