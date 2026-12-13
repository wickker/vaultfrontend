#!/usr/bin/env bash
# PR 14 live check. A new user finishes setup and saves an item to "Default", which must be a
# real category that user owns: version 2, name sealed, color yellow. After a reload and unlock
# it still shows, and the reloads create no second one. User B then does the same and gets its
# own Default. No item request ever carries a category id the sender does not own.
# Needs a fresh API database (reset.sh), because A and B must have no key bundle.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
EV="$(evidence_dir)"; OUT="$EV/default-category.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
tile_names() { edit_names; }
waitfor_text() { wait_text "$1" "${2:-20}" || die "text never showed: $1"; }
reload_unlock() {
  ab reload >/dev/null
  "$S/unlock.sh" "$1" >/dev/null || die "$1 could not unlock after a reload"
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load after unlock"
}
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
sent_category_ids() {
  jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/items"))) | .request.postData.text | fromjson | .category_id] | unique | join(",")' "$1"
}

E="$(date +%s)"; ITEM_A="fe-a-default-$E-verify"; ITEM_B="fe-b-default-$E-verify"
ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id in ('$UA','$UB')")$(db "select count(*) from categories where clerk_user_id in ('$UA','$UB')")" == 00 ]] || die "A or B already has keys or categories; run reset.sh"

log "== A signs in and finishes key setup; a real Default is created"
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
wait_edit_count 1 10 || die "category filter did not narrow"
check "the category filter lists Default and keeps the item" '[[ "$(tile_names)" == "$ITEM_A" ]]'
shot a-03-after-reload-filter-default >/dev/null
check "DB: A still has exactly one live category after two reloads" '[[ "$(db "select count(*) from categories where clerk_user_id='"'$UA'"' and deleted_at is null")" == 1 ]]'
click button Profile; wait_path /profile 10 || die "profile did not open"
click_part button Categories; wait_js "$JS_CATEGORIES_READY" 20 || die "categories did not open"
check "the Categories page lists Default once and no id 1 stand-in" '[[ "$(edit_names)" == Default ]]'
shot a-04-categories >/dev/null
HAR_A="$EV/default-category-a.har"; ab network har stop "$HAR_A" >/dev/null
check "every item request A sent carries A's category $ACAT (sent: $(sent_category_ids "$HAR_A"))" '[[ "$(sent_category_ids "$HAR_A")" == "$ACAT" ]]'
check "A's category requests are version 2 POST, PUT and no plaintext Default" '[[ "$(jq "[.log.entries[] | select((.request.method == \"POST\" or .request.method == \"PUT\") and (.request.url | test(\"/protected/categories\"))) | .request.postData.text | fromjson | select(.enc_version != 2 or .name == \"Default\")] | length" "$HAR_A")" == 0 ]]'
log "  A's category writes: $(jq -r '[.log.entries[] | select((.request.method == "POST" or .request.method == "PUT") and (.request.url | test("/protected/categories"))) | .request.method + " " + (.request.url | sub(".*/protected"; ""))] | join(", ")' "$HAR_A")"

log "== B signs in on the same tab, finishes setup, and saves an item to Default"
click button Back; wait_path /profile 10 || die "back to profile failed"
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

[[ $fail == 0 ]] && log "== result: PASS" || log "== result: FAIL"
exit $fail
