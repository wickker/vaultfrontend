#!/usr/bin/env bash
# User A adds an item in the UI and sees it. A signs out, B signs in in the same tab
# (no reload), and B must never see it: not in any sampled frame while the dashboard
# loads, not after it settles, and not in B's own API listing.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
EV="$(evidence_dir)"; OUT="$EV/cross-user.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }

NAME="fe-verify-$(date +%s)"
ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
log "item name: $NAME   user A=$UA   user B=$UB"

log "== user A signs in and adds an item through the Add Item modal"
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
wait_js "$JS_DASHBOARD_READY" 20 || die "A's dashboard did not load"
log "[A] signed-in email: $(ab eval 'window.Clerk.user.primaryEmailAddress.emailAddress')"
shot a-01-dashboard-before >/dev/null
ab reload >/dev/null; "$S/unlock.sh" a >/dev/null || die "A could not unlock after the reload"; wait_js "$JS_DASHBOARD_READY" 20 || die "A's dashboard did not reload"
ab network requests --clear >/dev/null
click button "Add item"
wait_dialogs "Add Item" || die "Add Item modal did not open"
fill_label Name "$NAME"
# The category select's accessible name is its label plus its value, so this proves Default is chosen.
wait_control button "Category Default" 10 || die "the modal did not preselect Default: the Category control reads $(ab snapshot -i | grep -o 'button "Category[^"]*"')"
log "  ok: the Category control reads \"Category Default\""
shot a-02-add-item-modal >/dev/null
click button Save
wait_js "location.pathname === \"/\" && document.body.innerText.includes(\"$NAME\")" 20 || die "item did not appear on A's dashboard after Save"
log "[A] network after Save:"; ab network requests --filter /protected/items | sed 's/^/     /' | tee -a "$OUT"
shot a-03-dashboard-with-item >/dev/null

log "== side effect: the row exists, belongs to A and holds ciphertext"
row="$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select id, clerk_user_id, deleted_at is null, enc_version from items where clerk_user_id='$UA'")"
log "[db] A's items (id|clerk_user_id|not_deleted|enc_version): $row"
[[ "$row" == *"|$UA|t|2" && "$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select count(*) from items where name='$NAME'")" == 0 ]] && log "  ok: owned by A, version 2, no plaintext name" || { log "  FAIL: row missing, not A's, not version 2, or plaintext"; fail=1; }

crow="$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select c.clerk_user_id, c.enc_version, c.name <> 'Default' from items i join categories c on c.id = i.category_id where i.clerk_user_id='$UA'")"
log "[db] the item's category (owner|enc_version|name_is_ciphertext): $crow"
[[ "$crow" == "$UA|2|t" ]] && log "  ok: the item is in A's own version 2 Default, name sealed" || { log "  FAIL: the item's category is not A's sealed version 2 Default"; fail=1; }

log "== A reloads and unlocks: the item comes back from the API, not from memory"
ab reload >/dev/null; "$S/unlock.sh" a >/dev/null || die "A could not unlock after the reload"; wait_js "$JS_DASHBOARD_READY" 20 || die "A's dashboard did not reload"
if body_text | grep -qF "$NAME"; then log "  ok: A still sees $NAME"; else log "  FAIL: A lost $NAME after reload"; fail=1; fi

log "== A signs out (Profile -> Logout), B signs in in the same tab"
"$S/signout.sh" | tee -a "$OUT"
shot b-01-signed-out >/dev/null
ab network requests --clear >/dev/null
"$S/signin.sh" b > "$STATE/signin-b.log" 2>&1 & sp=$!
seen=0; frames=0
while kill -0 "$sp" 2>/dev/null || [[ "$(ab eval "Boolean($JS_DASHBOARD_READY)")" != true && $frames -lt 150 ]]; do
  t="$(body_text 2>/dev/null)"; frames=$((frames + 1))
  if grep -qF "$NAME" <<<"$t"; then seen=1; shot b-LEAK-frame-$frames >/dev/null; fi
  sleep 0.2
done
wait "$sp" || { cat "$STATE/signin-b.log" | tee -a "$OUT"; die "sign-in as B"; }
cat "$STATE/signin-b.log" | tee -a "$OUT"
log "[B] signed-in email: $(ab eval 'window.Clerk.user.primaryEmailAddress.emailAddress')"
log "[B] sampled $frames frames while signing in and loading"
[[ $seen == 0 ]] && log "  ok: $NAME never rendered for B" || { log "  FAIL: $NAME rendered for B during load (see b-LEAK-*.png)"; fail=1; }
wait_js "$JS_DASHBOARD_READY" 20 || die "B's dashboard did not load"
wait_text "No items yet!" 10 || die "B's dashboard never settled on its empty state"
shot b-02-dashboard >/dev/null
if body_text | grep -qF "$NAME"; then log "  FAIL: B sees $NAME on the settled dashboard"; fail=1; else log "  ok: settled dashboard for B has no $NAME"; fi
log "[B] network:"; ab network requests --filter /protected/items | sed 's/^/     /' | tee -a "$OUT"

log "== API cross-check with each user's own token"
ra="$(vault api.sh a good GET '/items?order_by=name_asc')"; rb="$(vault api.sh b good GET '/items?order_by=name_asc')"
log "[api] A: ${ra:0:300}"; log "[api] B: ${rb:0:300}"
[[ "$(jq 'length' <<<"${ra#* }")" == 1 ]] && ! grep -qF "$NAME" <<<"$ra" && log "  ok: A's listing has one ciphertext row and no plaintext" || { log "  FAIL: A's listing is not one ciphertext row"; fail=1; }
[[ "${rb#* }" == "[]" ]] && log "  ok: B's listing is empty" || { log "  FAIL: B's listing is not empty"; fail=1; }

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
