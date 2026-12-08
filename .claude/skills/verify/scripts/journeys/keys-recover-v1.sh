#!/usr/bin/env bash
# Recovery for a user who still has version 1 rows. A's version 1 rows are inserted with psql
# before setup (the API refuses every version 1 write). A finishes setup, lands on /migrate, and the tab reloads partway (some rows
# version 2, some left at version 1), which ends on /unlock. A forgets the master password and
# recovers with the saved recovery key. The recovery sends one PUT /protected/keys/password and
# returns to the dashboard route, where MigrationGate sends A back to /migrate. The run must
# finish at status total 0 with the dashboard open, and check-rows must open every row with the new password and with
# the old recovery key. The HAR, console and storage hold neither password nor the recovery key.
# Needs a fresh API database (down.sh, up.sh), because A must have no key bundle. A slow decrypt
# is added from the page while the URL is /migrate, so the run is long enough to interrupt.
# It is not in the app.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/keys-recover-v1.txt"; HAR="$EV/keys-recover-v1.har"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
js() { ab eval "$1" | jq -r .; }
alerts() { js '[...document.querySelectorAll("[role=alert]")].map(e => e.innerText).join("|")'; }
status_total() { vault api.sh a good GET /migration/status | sed 's/^[0-9]* //' | jq -r .total; }
bundle_hex() { db "select encode($1, 'hex') from user_keys where clerk_user_id='$UA'"; }
count_v() { db "select (select count(*) from categories where clerk_user_id='$UA' and enc_version=$1 and deleted_at is null)+(select count(*) from items where clerk_user_id='$UA' and enc_version=$1 and deleted_at is null)+(select count(*) from records r join items i on i.id=r.item_id where i.clerk_user_id='$UA' and r.enc_version=$1 and r.deleted_at is null)"; }
check_rows() { (cd "$REPO" && "$@" npx vite-node "$S/migration/check-rows.ts" a "$STATE/manifest-recover-v1.json" 0 2>&1 | { grep -v '🍀' || true; }) | tee -a "$OUT"; }
hooks() { ab eval "(() => { const orig = window.__vtOrig || SubtleCrypto.prototype.decrypt; window.__vtOrig = orig; SubtleCrypto.prototype.decrypt = async function (...a) { const out = await orig.apply(this, a); if (location.pathname === '/migrate') await new Promise((r) => setTimeout(r, $1)); return out }; return 'hooks on' })()" | jq -r .; }
OLD="$VERIFY_THROWAWAY_MASTER_PASSWORD"; NEW='ember-harbor-quasar-lilac-9'
E="$(date +%s)"
ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id='$UA'")$(db "select count(*) from categories where clerk_user_id='$UA'")" == 00 ]] || die "A already has keys or categories; run down.sh and up.sh for a fresh database"

log "== A has version 1 rows inserted with psql, then finishes setup"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
sq() { printf %s "${1//\'/\'\'}"; }
sql_seed() { db "insert into $1 ($2) values ($3) returning id" | head -1; }
cid="$(sql_seed categories 'name, color, clerk_user_id, enc_version' "'fe-rv1-cat-$E', '#BF5268', '$UA', 1")"; [[ "$cid" =~ ^[0-9]+$ ]] || die "category seed failed"
items='[]'
for i in 1 2 3; do
  iid="$(sql_seed items 'name, clerk_user_id, category_id, enc_version' "'fe-rv1-item$i-$E', '$UA', $cid, 1")"; [[ "$iid" =~ ^[0-9]+$ ]] || die "item seed failed"
  recs='[]'
  for k in 1 2 3; do
    v="fe-rv1-value$i.$k-$E"
    rid="$(sql_seed records 'name, value, item_id, enc_version' "'Username', '$v', $iid, 1")"; [[ "$rid" =~ ^[0-9]+$ ]] || die "record seed failed"
    recs="$(jq -c --arg v "$v" '. + [{name:"Username",value:$v}]' <<<"$recs")"
  done
  items="$(jq -c --arg n "fe-rv1-item$i-$E" --arg c "fe-rv1-cat-$E" --argjson r "$recs" '. + [{name:$n,category:$c,records:$r}]' <<<"$items")"
done
mkdir -p "$STATE"
jq -n --arg c "fe-rv1-cat-$E" --argjson i "$items" '{categories:[{name:$c,color:"#BF5268"}],items:$i}' > "$STATE/manifest-recover-v1.json"
TOTAL="$(status_total)"
check "the API counts 13 version 1 rows before setup (got $TOTAL)" '[[ "$TOTAL" == 13 ]]'
wait_js 'location.pathname === "/setup"' 20 || die "A is not on /setup"
ab network har start --content text >/dev/null
hooks 400 | tee -a "$OUT"
"$S/setup.sh" a --no-wait | tee -a "$OUT"
wait_js 'location.pathname === "/migrate"' 30 || die "A did not land on /migrate"
KEY="$(cat "$STATE/recovery-a.txt")"; [[ -n "$KEY" ]] || die "no recovery key saved"
k=0; until (( $(count_v 2) >= 2 && $(count_v 1) >= 4 )); do sleep 0.2; k=$((k + 1)); (( k < 300 )) || die "never caught the run partway"; done
log "[db] at the reload: version 2 rows $(count_v 2), version 1 rows $(count_v 1)"
shot a-01-migrating >/dev/null
ab reload >/dev/null; sleep 1
wait_js 'location.pathname === "/unlock"' 30 || die "reload did not land on /unlock"
V1_BEFORE="$(count_v 1)"; V2_BEFORE="$(count_v 2)"
check "after the reload A has a bundle and version 1 rows left (version 1: $V1_BEFORE, version 2: $V2_BEFORE)" '(( V1_BEFORE > 0 && V2_BEFORE > 0 )) && [[ "$(db "select count(*) from user_keys where clerk_user_id='"'$UA'"'")" == 1 ]]'
SALT0="$(bundle_hex kdf_salt)"; PW0="$(bundle_hex wrapped_key_password)"; REC0="$(bundle_hex wrapped_key_recovery)"
shot a-02-unlock-with-v1-left >/dev/null

log "== A forgets the password and recovers while version 1 rows remain"
hooks 100 | tee -a "$OUT"
ab find role button click --name "Forgot master password?" --exact >/dev/null
wait_js 'location.pathname === "/recover"' 20 || die "/recover did not open"
ab find label "Recovery key" fill "$KEY" --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Set a new master password"' 30 || die "step 2 did not open (alert: $(alerts))"
ab find label "New master password" fill "$NEW" --exact >/dev/null
ab find label "Confirm new master password" fill "$NEW" --exact >/dev/null
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Save and unlock" && !b.disabled)' 10 || die "Save and unlock stayed disabled"
ab find role button click --name "Save and unlock" --exact >/dev/null
wait_js 'location.pathname === "/migrate"' 60 || die "recovery did not reach /migrate (at $(ab get url), alert $(alerts))"
shot a-03-migrate-after-recover >/dev/null
check "exactly one PUT /protected/keys/password, status 200" '[[ "$(ab network requests --method PUT --filter /protected/keys/password | grep -c "keys/password")" == 1 ]] && ab network requests --method PUT --filter /protected/keys/password | grep -q " 200"'
check "kdf_salt and wrapped_key_password changed, wrapped_key_recovery is byte-identical" '[[ "$(bundle_hex kdf_salt)" != "$SALT0" && "$(bundle_hex wrapped_key_password)" != "$PW0" && "$(bundle_hex wrapped_key_recovery)" == "$REC0" ]]'
wait_js "$JS_DASHBOARD_READY" 120 || die "the dashboard never opened after the upgrade (at $(ab get url))"
shot a-04-dashboard-after-upgrade >/dev/null
check "DB: no version 1 row is left (version 1: $(count_v 1), version 2: $(count_v 2))" '[[ "$(count_v 1)" == 0 ]]'
check "/migration/status reads total 0" '[[ "$(status_total)" == 0 ]]'
check "the dashboard lists the three seeded items" '[[ "$(body_text | grep -c "fe-rv1-item")" == 3 ]]'
check_rows env UNWRAP_PASSWORD="$NEW"
check "check-rows opens every row with the new password" '[[ "$(tail -1 "$OUT")" == "ok "* ]]'
check_rows env
check "check-rows opens every row with the old recovery key" '[[ "$(tail -1 "$OUT")" == "ok "* ]]'

log "== the old password fails after a reload, the new one unlocks"
ab open "$APP/" >/dev/null
wait_js 'location.pathname === "/unlock"' 30 || die "no unlock screen after reload"
ab find label "Master password" fill "$OLD" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert for the old password"
check "old password: 'Wrong master password.'" '[[ "$(alerts)" == "Wrong master password." ]]'
"$S/unlock.sh" a "$NEW" | tee -a "$OUT" || die "the new password did not unlock"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open with the new password"

log "== nothing secret reached the HAR, console or storage"
ab eval '(() => JSON.stringify({ l: {...localStorage}, s: {...sessionStorage}, c: document.cookie, u: location.href }))()' | jq -r . > "$EV/a-storage-recovered-v1.json"
ab network har stop "$HAR" >/dev/null
NEEDLES=("$KEY" "$(tr -d '-' <<<"$KEY")" "$(tr 'A-Z' 'a-z' <<<"$KEY")" "$OLD" "$NEW")
cons="$(ab console 2>&1)"; leak=0
for n in "${NEEDLES[@]}"; do
  grep -qF -- "$n" "$HAR" && { log "  FAIL: the HAR holds $n"; leak=1; }
  grep -qF -- "$n" <<<"$cons" && { log "  FAIL: the console holds $n"; leak=1; }
  grep -qF -- "$n" "$EV/a-storage-recovered-v1.json" && { log "  FAIL: storage holds $n"; leak=1; }
done
check "no needle (${#NEEDLES[@]}) in the HAR, console or storage" '[[ $leak == 0 ]]'
"$S/signout.sh" | tee -a "$OUT"
[[ $fail == 0 ]] && log "== result: PASS" || log "== result: FAIL"
exit $fail
