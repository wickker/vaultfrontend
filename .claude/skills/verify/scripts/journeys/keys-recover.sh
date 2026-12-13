#!/usr/bin/env bash
# A forgets the master password and recovers with the saved recovery key. A finishes setup,
# saves an item and a record, signs out and in, and opens /recover from the unlock screen
# (after a deep link to /profile). A malformed and a wrong recovery key are refused with no
# request to /protected. The right key opens step 2, where a weak password and a mismatch
# are refused, and a strong one sends exactly one PUT /protected/keys/password. Then A lands
# on /profile unlocked. After a reload the new password unlocks and the old one fails. The DB
# shows a new kdf_salt and password copy, an unchanged recovery copy, and unchanged rows.
# check-rows.ts opens every row with the new password and with the old recovery key. The HAR,
# console, URL and storage hold neither password nor the recovery key. Needs a fresh API
# database (down.sh, up.sh), because A must have no key bundle.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/keys-recover.txt"; HAR="$EV/keys-recover.har"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
js() { ab eval "$1" | jq -r .; }
h1() { js 'document.querySelector("h1")?.innerText'; }
alerts() { js '[...document.querySelectorAll("[role=alert]")].map(e => e.innerText).join("|")'; }
status_text() { js '[...document.querySelectorAll("[role=status]:not(#modal-toasts)")].map(e => e.innerText).join("|")'; }
buttons() { js '[...document.querySelectorAll("button")].map(b => (b.innerText || b.getAttribute("aria-label")) + (b.disabled ? "!" : "")).join("|")'; }
waitfor_text() { wait_js "document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-20}" || die "text never showed: $1"; }
settle() { wait_js '!document.querySelector(".animate-spin")' 20; sleep 0.5; }
nprotected() { ab network requests --filter /protected | grep -c 'protected' || true; }
bundle_hex() { db "select encode($1, 'hex') from user_keys where clerk_user_id='$UA'"; }
rows_digest() { echo "$(db "select md5(string_agg(name || value || enc_version::text, ',' order by id)) from records"):$(db "select md5(string_agg(name || enc_version::text, ',' order by id)) from items")"; }
check_rows() { (cd "$REPO" && "$@" npx vite-node "$S/keys-recover/check-rows.ts" a "$STATE/manifest-recover.json" 2>&1 | { grep -v '🍀' || true; }) | tee -a "$OUT"; }
to_dashboard() {
  ab eval 'document.querySelector("h1").parentElement.querySelector("button").click()' >/dev/null
  wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard did not open from the item page"
}
OLD="$VERIFY_THROWAWAY_MASTER_PASSWORD"
NEW='ember-harbor-quasar-lilac-9'
WRONG_KEY='0000-0000-0000-0000-0000-00'
E="$(date +%s)"; ITEM="fe-recover-item-$E-verify"; REC="fe-recover-value-$E-verify"
SAVE_DISABLED='[...document.querySelectorAll("button")].find(b => b.innerText === "Save and unlock").disabled'
METER='Number(document.querySelector("[role=meter]").getAttribute("aria-valuenow"))'

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id='$UA'")" == 0 ]] || die "A already has a key bundle; run down.sh and up.sh for a fresh database"

STORAGE_JS='(async () => {
  const out = { localStorage: { ...localStorage }, sessionStorage: { ...sessionStorage }, cookie: document.cookie, url: location.href, indexedDB: [] }
  for (const { name } of await indexedDB.databases()) {
    const db = await new Promise((res, rej) => { const r = indexedDB.open(name); r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error) })
    const stores = {}
    for (const s of db.objectStoreNames) {
      const st = db.transaction(s, "readonly").objectStore(s)
      const get = (m) => new Promise((res) => { const r = st[m](); r.onsuccess = () => res(r.result) })
      stores[s] = { keys: await get("getAllKeys"), values: await get("getAll") }
    }
    db.close()
    out.indexedDB.push({ name, stores })
  }
  return JSON.stringify(out)
})()'

log "== A signs in and finishes setup, then saves an item and a record"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load"
KEY="$(cat "$STATE/recovery-a.txt")"
[[ -n "$KEY" ]] || die "setup did not save A's recovery key"
ab click 'button.rounded-full' >/dev/null
wait_js "document.body.innerText.includes('Add Item') && !!document.querySelector('form input')" 10 || die "Add Item modal did not open"; sleep 0.8
ab fill 'form input' "$ITEM" >/dev/null
sleep 0.8; ab find role button click --name Save --exact >/dev/null
waitfor_text "$ITEM"; settle
ab find text "$ITEM" click >/dev/null; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
ab click 'div.absolute button' >/dev/null
wait_js "document.body.innerText.includes('Add Record') && !!document.querySelector('form input')" 10 || die "Add Record modal did not open"; sleep 0.8
ab fill 'form input' "$REC" >/dev/null
ab find role button click --name "Type Password" --exact >/dev/null; sleep 0.8; ab find role option click --name Username --exact >/dev/null
sleep 0.8; ab find role button click --name Save --exact >/dev/null
waitfor_text "$REC"; settle
check "the record shows on the item page" 'body_text | grep -qF "$REC"'
check "DB: A's item and record are version 2 and hold no plaintext" '[[ "$(db "select count(*) from items where clerk_user_id='"'$UA'"' and enc_version=2")" == 1 && "$(db "select count(*) from records where enc_version=2 and value = '"'$REC'"'")" == 0 && "$(db "select count(*) from records where enc_version=2")" == 1 ]]'
shot a-01-record-before >/dev/null
SALT0="$(bundle_hex kdf_salt)"; PWCOPY0="$(bundle_hex wrapped_key_password)"; RECCOPY0="$(bundle_hex wrapped_key_recovery)"; ROWS0="$(rows_digest)"; VH0="$(db "select encode(verifier_hash, 'hex') from user_keys")"
log "before: kdf_salt=$SALT0 pw_copy=$PWCOPY0 recovery_copy=$RECCOPY0 rows=$ROWS0"
cat > "$STATE/manifest-recover.json" <<JSON
{"categories":[{"name":"Default","color":"#F4C578"}],"items":[{"name":"$ITEM","category":"Default","records":[{"name":"Username","value":"$REC"}]}]}
JSON
check_rows env
check "check-rows opens every row before recovery" '[[ "$(tail -1 "$OUT")" == "ok "* ]]'

to_dashboard
log "== sign out and in, then a deep link to /profile lands on the unlock screen"
ab network har start --content text >/dev/null
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "second sign-in as A"
wait_js 'location.pathname === "/unlock"' 20 || die "no unlock screen after signing in again"
ab open "$APP/profile" >/dev/null
wait_js 'location.pathname === "/unlock" && location.search === "?next=%2Fprofile"' 20 || die "no /unlock?next=%2Fprofile (at $(ab get url))"

log "== Forgot master password? opens /recover"
ab find role button click --name "Forgot master password?" --exact >/dev/null
wait_js 'location.pathname === "/recover"' 20 || die "/recover did not open (at $(ab get url))"
wait_js 'document.querySelector("h1")?.innerText === "Use your recovery key"' 20 || die "no recovery key step"
check "h1 'Use your recovery key', buttons Back and Continue, the lost-key warning" '[[ "$(h1)" == "Use your recovery key" && "$(buttons)" == "Back|Continue!" ]] && body_text | grep -qF "Lost this key too? Your data can'"'"'t be recovered."'
shot a-02-recover-step1 >/dev/null

log "== a malformed key and a wrong key are refused and call nothing"
ab network requests --clear >/dev/null
for bad in "K7QF-2M9X" "$WRONG_KEY"; do
  ab find label "Recovery key" fill "$bad" --exact >/dev/null
  ab find role button click --name Continue --exact >/dev/null
  wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert for $bad"
  check "alert for '$bad' reads the spec copy, still step 1" '[[ "$(alerts)" == "That recovery key doesn'"'"'t open this vault." && "$(h1)" == "Use your recovery key" ]]'
done
check "no request to /protected after both clicks (count $(nprotected))" '[[ "$(nprotected)" == 0 ]]'
shot a-03-wrong-key >/dev/null

log "== the right key opens step 2"
ab find label "Recovery key" fill "$KEY" --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Set a new master password"' 30 || die "step 2 did not open (alert: $(alerts))"
check "no status and no alert yet (the green 'Recovery key accepted.' is gone)" '[[ -z "$(status_text)" && -z "$(alerts)" ]]'
check "buttons Back and Save and unlock, Save disabled" '[[ "$(buttons)" == "Back|Save and unlock!" ]]'
check "page says the recovery key stays the same" 'body_text | grep -qF "Your recovery key stays the same. Your items aren'"'"'t touched."'
shot a-04-recover-step2 >/dev/null

log "== a weak password and a mismatch are refused"
ab find label "New master password" fill "password1" --exact >/dev/null
ab find label "Confirm new master password" fill "password1" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 10 || die "no weak alert"
check "weak: alert 'Too weak...', meter below 3, Save disabled" '[[ "$(alerts)" == "Too weak. Add more words or characters." && "$(js "$METER < 3")" == true && "$(js "$SAVE_DISABLED")" == true ]]'
ab find label "New master password" fill "$NEW" --exact >/dev/null
ab find label "Confirm new master password" fill "$NEW-x" --exact >/dev/null
wait_js "document.body.innerText.includes(\"Passwords don't match.\")" 10 || die "no mismatch alert"
check "mismatch: alert, meter at 3 or more, Save disabled" '[[ "$(alerts)" == "Passwords don'"'"'t match." && "$(js "$METER >= 3")" == true && "$(js "$SAVE_DISABLED")" == true ]]'
shot a-05-weak-mismatch >/dev/null
ab find role button click --name Back --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Use your recovery key"' 10 || die "Back did not return to step 1"
check "Back returns to step 1 with the key field empty" '[[ "$(js "document.querySelector(\"input\").value")" == "" ]]'
ab find label "Recovery key" fill "$KEY" --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Set a new master password"' 30 || die "step 2 did not reopen"

log "== a strong matching password saves and unlocks, landing on /profile"
ab network requests --clear >/dev/null
ab find label "New master password" fill "$NEW" --exact >/dev/null
ab find label "Confirm new master password" fill "$NEW" --exact >/dev/null
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Save and unlock" && !b.disabled)' 10 || die "Save and unlock stayed disabled"
ab find role button click --name "Save and unlock" --exact >/dev/null
wait_js 'location.pathname === "/profile"' 60 || die "did not land on /profile (at $(ab get url), alert $(alerts))"
settle
log "[net] after Save and unlock:"; ab network requests --filter /protected/keys | sed 's/^/     /' | tee -a "$OUT"
check "exactly one PUT /protected/keys/password, status 200" '[[ "$(ab network requests --method PUT --filter /protected/keys/password | grep -c "keys/password")" == 1 ]] && ab network requests --method PUT --filter /protected/keys/password | grep -q " 200"'
check "no POST to /protected/keys" '! ab network requests --method POST --filter /protected/keys | grep -q /protected/keys'
shot a-06-profile-after-recover >/dev/null

log "== the database: new salt and password copy, the recovery copy and the rows untouched"
SALT1="$(bundle_hex kdf_salt)"; PWCOPY1="$(bundle_hex wrapped_key_password)"; RECCOPY1="$(bundle_hex wrapped_key_recovery)"; ROWS1="$(rows_digest)"
log "after:  kdf_salt=$SALT1 pw_copy=$PWCOPY1 recovery_copy=$RECCOPY1 rows=$ROWS1"
check "kdf_salt differs and is 16 bytes" '[[ "$SALT1" != "$SALT0" && ${#SALT1} == 32 ]]'
check "wrapped_key_password differs" '[[ -n "$PWCOPY1" && "$PWCOPY1" != "$PWCOPY0" ]]'
VH1="$(db "select encode(verifier_hash, 'hex') from user_keys")"
check "verifier_hash is set and the same after recovery (same vault key)" '[[ ${#VH1} == 64 && "$VH1" == "$VH0" ]]'
check "wrapped_key_recovery is byte-identical" '[[ -n "$RECCOPY1" && "$RECCOPY1" == "$RECCOPY0" ]]'
check "item and record rows are byte-identical (no re-encryption)" '[[ "$ROWS1" == "$ROWS0" ]]'

log "== every record still decrypts, with the new password and with the old recovery key"
check_rows env UNWRAP_PASSWORD="$NEW"
check "check-rows with the new password" '[[ "$(tail -1 "$OUT")" == "ok "* ]]'
check_rows env
check "check-rows with the old recovery key" '[[ "$(tail -1 "$OUT")" == "ok "* ]]'

log "== after a reload the new password unlocks and the old one fails"
ab open "$APP/" >/dev/null
wait_js 'location.pathname === "/unlock"' 30 || die "no unlock screen after reload"
ab network requests --clear >/dev/null
ab find label "Master password" fill "$OLD" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert for the old password"
check "old password: 'Wrong master password.', still on /unlock, no /protected request" '[[ "$(alerts)" == "Wrong master password." && "$(js location.pathname)" == /unlock && "$(nprotected)" == 0 ]]'
shot a-07-old-password-refused >/dev/null
"$S/unlock.sh" a "$NEW" | tee -a "$OUT" || die "the new password did not unlock"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open with the new password"
ab find text "$ITEM" click >/dev/null; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
check "after unlocking with the new password the record decrypts in the UI" 'body_text | grep -qF "$REC" && ! body_text | grep -qF "Couldn'"'"'t decrypt"'
shot a-08-record-after >/dev/null

log "== nothing secret reached the HAR, console, URL or storage"
ab eval "$STORAGE_JS" | jq -r . > "$EV/a-storage-recovered.json"
ab network har stop "$HAR" >/dev/null
NEEDLES=("$KEY" "$(tr -d '-' <<<"$KEY")" "$(tr 'A-Z' 'a-z' <<<"$KEY")" "$(tr -d '-' <<<"$KEY" | tr 'A-Z' 'a-z')" "$OLD" "$NEW" "$NEW-x")
cons="$(ab console 2>&1)"; leak=0
for n in "${NEEDLES[@]}"; do
  grep -qF -- "$n" "$HAR" && { log "  FAIL: the HAR holds $n"; leak=1; fail=1; }
  grep -qF -- "$n" <<<"$cons" && { log "  FAIL: the console holds $n"; leak=1; fail=1; }
  grep -qF -- "$n" "$EV/a-storage-recovered.json" && { log "  FAIL: storage or the URL holds $n"; leak=1; fail=1; }
done
printf '{"planted":"%s"}' "$NEW" > "$STATE/planted.json"
grep -qF -- "$NEW" "$STATE/planted.json" && log "  control: the grep matches a planted password"
nput="$(jq '[.log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/keys/password")))] | length' "$HAR")"
log "  HAR: ${#NEEDLES[@]} needles (key with and without dashes, lowercase, both passwords, the mismatch typo) over $(jq '.log.entries | length' "$HAR") entries, console and storage; $nput PUT /protected/keys/password"
check "no needle in the HAR, console, URL or storage" '[[ $leak == 0 ]]'
check "the HAR holds one PUT /protected/keys/password" '[[ "$nput" == 1 ]]'
check "its body has exactly kdf_params, kdf_salt, verifier, wrapped_key_password" '[[ "$(jq -r "[.log.entries[] | select(.request.method == \"PUT\" and (.request.url | test(\"/protected/keys/password\"))) | .request.postData.text | fromjson | keys | join(\",\")] | .[0]" "$HAR")" == "kdf_params,kdf_salt,verifier,wrapped_key_password" ]]'

to_dashboard
"$S/signout.sh" >/dev/null
log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
