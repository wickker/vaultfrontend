#!/usr/bin/env bash
# The vault key lives only in memory. A signs in and finishes setup (no unlock prompt), a
# reload shows /unlock, a wrong password shows the alert with no server call, the right one
# opens the dashboard, a deep link comes back after unlock, and a browser eval of
# localStorage, sessionStorage, IndexedDB and cookies finds no key material. Signing out and
# in again asks for the password again. B then hits the 409 path: a bundle made in another
# tab during setup sends B to /unlock with a note and no toast. Needs a fresh API database
# (down.sh, up.sh), because A and B must have no key bundle.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/keys-unlock.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
js() { ab eval "$1" | jq -r .; }
h1() { js 'document.querySelector("h1")?.innerText'; }
alerts() { js '[...document.querySelectorAll("[role=alert]")].map(e => e.innerText).join("|")'; }
status_text() { js '[...document.querySelectorAll("[role=status]:not(#modal-toasts)")].map(e => e.innerText).join("|")'; }
PW="$VERIFY_THROWAWAY_MASTER_PASSWORD"
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id in ('$UA','$UB')")" == 0 ]] || die "A or B already has a key bundle; run down.sh and up.sh for a fresh database"

STORAGE_JS='(async () => {
  const out = { localStorage: { ...localStorage }, sessionStorage: { ...sessionStorage }, cookie: document.cookie, indexedDB: [] }
  for (const { name } of await indexedDB.databases()) {
    const db = await new Promise((res, rej) => { const r = indexedDB.open(name); r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error) })
    const stores = {}
    for (const s of db.objectStoreNames) {
      const tx = db.transaction(s, "readonly"), st = tx.objectStore(s)
      const get = (m) => new Promise((res) => { const r = st[m](); r.onsuccess = () => res(r.result) })
      stores[s] = { keys: await get("getAllKeys"), values: await get("getAll") }
    }
    db.close()
    out.indexedDB.push({ name, stores })
  }
  return JSON.stringify(out)
})()'

log "== A signs in and finishes setup: the new vault key goes straight into memory"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
check "A is on the dashboard and was never asked to unlock" '[[ "$(js location.pathname)" == / ]] && ! body_text | grep -qF "Unlock your vault"'
shot a-01-dashboard-after-setup >/dev/null

log "== a reload drops the key: /unlock asks for the master password"
ab reload >/dev/null
wait_js 'location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' 30 || die "no unlock screen after reload (at $(ab get url))"
check "heading 'Unlock your vault', A's email shown, no banner" '[[ "$(h1)" == "Unlock your vault" && -z "$(status_text)" ]] && body_text | grep -qF "$(email_for a)"'
check "no dashboard header on screen" '! body_text | grep -qx "Vault"'
shot a-02-unlock >/dev/null

log "== storage while locked holds no password and no key"
ab eval "$STORAGE_JS" | jq -r . > "$EV/a-storage-locked.json"

log "== wrong password: alert, no server call, still on /unlock"
ab network requests --clear >/dev/null
ab find label "Master password" fill "not-the-password-123" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert after a wrong password"
check "alert reads 'Wrong master password.'" '[[ "$(alerts)" == "Wrong master password." ]]'
check "still on /unlock" '[[ "$(js location.pathname)" == /unlock ]]'
nreq="$(ab network requests --filter /protected | grep -c 'protected' || true)"
check "no request to /protected after the click (count $nreq)" '[[ "$nreq" == 0 ]]'
shot a-03-wrong-password >/dev/null

log "== right password opens the dashboard"
ab find label "Master password" fill "$PW" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open after the right password (at $(ab get url))"
log "  ok: dashboard opened at $(ab get url)"
shot a-04-dashboard-after-unlock >/dev/null

log "== storage while unlocked holds no key material"
ab eval "$STORAGE_JS" | jq -r . > "$EV/a-storage-unlocked.json"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
vault api.sh a good GET /keys | sed 's/^[0-9]* //' > "$W/bundle.json"
( cd "$REPO" && BUNDLE_FILE="$W/bundle.json" PW="$PW" npx vite-node "$S/crypto/needles.ts" 2>&1 | { grep -v '🍀' || true; } ) > "$W/needles.txt"
log "needles derived in node from GET /keys and the password: $(sed 's/:.*//' "$W/needles.txt" | tr '\n' ',' )"
[[ "$(wc -l < "$W/needles.txt" | tr -d ' ')" == 8 ]] || die "needles.ts did not print 8 lines"
KEYFILE="$STATE/recovery-a.txt"
sweep() {
  local file="$1" label="$2" bad=0
  log "  $label: localStorage keys: $(jq -c '.localStorage | keys' "$file" | cut -c1-200)"
  log "  $label: sessionStorage keys: $(jq -c '.sessionStorage | keys' "$file")"
  log "  $label: IndexedDB: $(jq -c '[.indexedDB[] | {name, stores: (.stores | map_values(.values | length))}]' "$file")"
  log "  $label: document.cookie names: $(jq -r '.cookie | split("; ") | map(split("=")[0]) | join(",")' "$file")"
  local needle
  while IFS= read -r line; do
    needle="${line#*:}"; [[ -n "$needle" ]] || continue
    if grep -qF -- "$needle" "$file"; then log "  FAIL: $label holds the ${line%%:*}"; bad=1; fi
  done < <({ cat "$W/needles.txt"; echo "master password:$PW"; [[ -f "$KEYFILE" ]] && { echo "recovery key:$(cat "$KEYFILE")"; echo "recovery key without dashes:$(tr -d '-' < "$KEYFILE")"; }; })
  if grep -qE '"kty"|"k":|CryptoKey' "$file"; then log "  FAIL: $label holds a JWK or a serialized CryptoKey"; bad=1; fi
  [[ $bad == 0 ]] && log "  ok: $label has no vault key, derived key, password or recovery key" || fail=1
}
printf '{"planted":"%s"}' "$PW" > "$W/planted.json"
grep -qF -- "$PW" "$W/planted.json" && log "  control: the sweep's needle matches a planted password" || { log "  FAIL: sweep control"; fail=1; }
sweep "$EV/a-storage-locked.json" "locked storage"
sweep "$EV/a-storage-unlocked.json" "unlocked storage"

log "== a deep link survives the lock: /profile returns to /profile after unlock"
ab open "$APP/profile" >/dev/null
wait_js 'location.pathname === "/unlock"' 20 || die "/profile did not redirect to /unlock"
check "URL is /unlock?next=%2Fprofile" '[[ "$(js "location.pathname + location.search")" == "/unlock?next=%2Fprofile" ]]'
shot a-05-unlock-next >/dev/null
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock from /profile"
check "after unlock the app is on /profile" '[[ "$(js location.pathname)" == /profile ]]'
shot a-06-profile-after-unlock >/dev/null

log "== sign-out locks: signing in again asks for the password"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "second sign-in as A"
wait_js 'location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' 20 || die "no unlock screen after signing in again (at $(ab get url))"
log "  ok: back on /unlock after sign-out and sign-in, in the same tab"
shot a-07-unlock-after-signin >/dev/null
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock after second sign-in"

log "== B: a bundle made in another tab during setup sends B to /unlock, with a note and no toast"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" b --no-setup | tee -a "$OUT" || die "sign-in as B"
wait_js 'location.pathname === "/setup"' 20 || die "B was not sent to /setup"
ab find label "Master password" fill "$PW" --exact >/dev/null
ab find label "Confirm master password" fill "$PW" --exact >/dev/null
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Continue" && !b.disabled)' 10
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20 || die "no recovery key screen for B"
KEYB="$(js 'document.querySelector("[data-testid=recovery-key]").innerText')"
ab find label "I've saved my recovery key" check --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Confirm your recovery key"' 10 || die "no confirm screen for B"
ab find label "Recovery key" fill "$KEYB" --exact >/dev/null
shot b-01-confirm-step-tab1 >/dev/null
log "[tab 1] B waits on step 3 with the key typed; tab 2 finishes setup for B"
ab tab new "$APP/" >/dev/null
"$S/setup.sh" b | tee -a "$OUT" || die "setup for B in tab 2"
check "B has a key bundle now" '[[ "$(db "select count(*) from user_keys where clerk_user_id='"'$UB'"'")" == 1 ]]'
ab tab close >/dev/null
ab tab 1 >/dev/null 2>&1 || ab tab 0 >/dev/null 2>&1 || true
check "tab 1 is still on step 3" '[[ "$(h1)" == "Confirm your recovery key" ]]'
ab network requests --clear >/dev/null
ab find role button click --name "Finish setup" --exact >/dev/null
wait_js 'location.pathname === "/unlock"' 30 || die "B was not sent to /unlock after the 409 (at $(ab get url), h1 $(h1))"
sleep 1
log "[net] POST /protected/keys from tab 1:"; ab network requests --method POST --filter /protected/keys | sed 's/^/     /' | tee -a "$OUT"
check "the POST got 409" 'ab network requests --method POST --filter /protected/keys | grep -q " 409"'
check "note reads 'This account already has a vault...' in role=status" '[[ "$(status_text)" == "This account already has a vault, probably set up in another tab."* ]]'
check "heading is 'Unlock your vault', not 'Vault locked'" '[[ "$(h1)" == "Unlock your vault" ]]'
check "no red toast" '[[ "$(js "document.getElementById(\"modal-toasts\")?.innerText ?? \"\"")" == "" ]]'
shot b-02-unlock-after-409 >/dev/null
"$S/unlock.sh" b | tee -a "$OUT" || die "unlock B after the 409"
check "B's dashboard opened" '[[ "$(js location.pathname)" == / ]]'
check "B has exactly one bundle" '[[ "$(db "select count(*) from user_keys where clerk_user_id='"'$UB'"'")" == 1 ]]'
shot b-03-dashboard-after-409 >/dev/null

"$S/signout.sh" >/dev/null
log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
