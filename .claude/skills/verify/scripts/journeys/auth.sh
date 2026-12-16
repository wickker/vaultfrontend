#!/usr/bin/env bash
# Everything between a user and the dashboard: sign-in, key setup, unlock, the verifier backfill, the
# failed-key-load screen, sign-out, recovery with the recovery key, and idle lock. Needs a fresh API
# database (reset.sh), because A and B must have no key bundle.
#
#  1. A signs in and must be sent to /setup. Weak and mismatched passwords and a wrong recovery key are
#     refused, one POST /protected/keys stores the bundle, and the HAR holds no secret.
#  2. A reloads and must unlock. Storage holds no key, a wrong password calls nothing, a deep link
#     returns after unlock, and sign-out then sign-in asks for the password again.
#  3. A bundle without a verifier gets PUT /protected/keys/verifier at the next password unlock, and
#     with that PUT aborted the unlock still opens the dashboard.
#  4. With GET /protected/keys failing, /setup, /unlock, /recover and / show the failed-load screen.
#     The failure is a CDP interception of that one request (net_fail_start), so the API on port 9000
#     keeps running for anyone sharing it, and the journey checks that.
#  5. B finishes setup in a second tab while the first waits on step 3, and the 409 sends B to /unlock.
#  6. A recovers with the recovery key: one PUT /protected/keys/password, a new salt, an unchanged
#     recovery copy and rows, and the HAR, console, URL and storage hold neither password nor key.
#  7. The vault locks after VITE_AUTO_LOCK_SECONDS without input. Last, because it restarts vite with
#     VITE_AUTO_LOCK_SECONDS=5 as process env (it beats .env.local, which is never edited) and opens a
#     fresh browser session. It restores both when it ends, unless VERIFY_KEEP_SHORT_LOCK=1.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
begin auth
HAR1="$EV/auth-setup.har"; HAR2="$EV/auth-recover.har"
PW="$VERIFY_THROWAWAY_MASTER_PASSWORD"
NEW='ember-harbor-quasar-lilac-9'
WRONG_KEY='0000-0000-0000-0000-0000-00'
E="$(date +%s)"; ITEM="fe-recover-item-$E-verify"; REC="fe-recover-value-$E-verify"
btn_disabled() { js "[...document.querySelectorAll('button')].find(b => b.innerText.trim() === '$1')?.disabled"; }
meter() { js 'document.querySelector("[role=meter][aria-label=\"Password strength\"]")?.getAttribute("aria-valuenow")'; }
signin() { "$S/signin.sh" "$@" || { ab open "$APP/" >/dev/null; wait_js "$JS_SIGNIN_FORM" 20; "$S/signin.sh" "$@"; }; }
nprotected() { net_count --filter /protected; }
nverifier() { local l; l="$(net_lines --filter /protected/keys/verifier)" || return 1; grep -c 'PUT .* 204$' <<<"$l" || true; }
bundle_hex() { db "select encode($1, 'hex') from user_keys where clerk_user_id='$UA'"; }
rows_digest() { echo "$(db "select md5(string_agg(name || value || enc_version::text, ',' order by id)) from records"):$(db "select md5(string_agg(name || enc_version::text, ',' order by id)) from items")"; }
check_rows() { (cd "$REPO" && "$@" npx vite-node "$S/keys-recover/check-rows.ts" a "$STATE/manifest-recover.json" 2>&1 | { grep -v '🍀' || true; }) | tee -a "$OUT"; }
settle() {
  wait_dialogs "" 20
  case "$(js location.pathname)" in
    /) wait_js "$JS_DASHBOARD_READY" 20 ;;
    /items/*) wait_js "$JS_ITEM_READY" 20 ;;
  esac
}
to_dashboard() { click button Back; wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard did not open from the item page"; }
SAVE_DISABLED='[...document.querySelectorAll("button")].find(b => b.innerText === "Save and unlock").disabled'
METER='Number(document.querySelector("[role=meter]").getAttribute("aria-valuenow"))'
BOXES='JSON.stringify(Object.fromEntries([...document.querySelectorAll("h1, button")].map(e => { const r = e.getBoundingClientRect(); return [e.innerText || e.getAttribute("aria-label"), [Math.round(r.top), Math.round(r.bottom), Math.round(r.left), Math.round(r.right)]] })))'
SIG='(sel) => { const e = [...document.querySelectorAll("button")].find(b => b.innerText === sel); const c = getComputedStyle(e); const r = e.getBoundingClientRect(); const i = e.querySelector("svg"); const ic = i && getComputedStyle(i); return JSON.stringify({ h: Math.round(r.height), w: Math.round(r.width), bg: c.backgroundColor, color: c.color, radius: c.borderRadius, font: c.fontSize + "/" + c.fontWeight, pad: c.padding, gap: c.columnGap, icon: i ? [Math.round(i.getBoundingClientRect().width), ic.color].join("/") : "" }) }'
FAILED_TEXT='document.body.innerText.trim().split(/\n+/).join("|")'

W="$(mktemp -d)"
restore() { [[ "${VERIFY_KEEP_SHORT_LOCK:-}" == 1 ]] || { vite_stop; vite_start vite.log && browser_fresh || true; }; }
cleanup() { net_fail_stop; rm -rf "$W"; }
trap cleanup EXIT

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id in ('$UA','$UB')")" == 0 ]] || die "A or B already has a key bundle; run reset.sh"
API_PID="$(lsof -nP -t -iTCP:9000 -sTCP:LISTEN)"
NF=0
# fail_requests <METHOD> <path>: that request fails from now on. prove_failed: only GET /protected/keys failed, and
# the API process is the one that was running, still answering other calls.
fail_requests() { NF=$((NF + 1)); NFLOG="$EV/net-fail-$NF.log"; net_fail_start "$1" "$2" "$NFLOG" || die "could not intercept $1 $2"; }
fail_keys() { fail_requests GET /protected/keys; }
prove_failed() {
  local nfail nother; nfail="$(grep -c '^fail ' "$NFLOG" || true)"; nother="$(grep '^fail ' "$NFLOG" | grep -vc '^fail GET http://localhost:9000/protected/keys$' || true)"
  check "interception failed ${nfail} GET /protected/keys and nothing else (other failed: $nother)" '[[ "$nfail" -ge 1 && "$nother" == 0 ]]'
  check "the API is the same process on 9000 and still answers A (200)" '[[ "$(lsof -nP -t -iTCP:9000 -sTCP:LISTEN)" == "$API_PID" && "$(vault api.sh a good GET /categories | cut -c1-3)" == 200 ]]'
}

# ---------------------------------------------------------------------------------------------------
log "== 1. A signs in through the Clerk form and must be sent to /setup"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
wait_js 'location.pathname === "/setup" && document.querySelector("h1")' 20 || die "A was not sent to /setup"
check "path is /setup, heading is 'Create a master password', text is 'Step 1 of 3'" \
  '[[ "$(h1)" == "Create a master password" ]] && has_text "Step 1 of 3"'
shot a-01-setup-empty >/dev/null

log "== the dashboard and other signed-in routes are unreachable before setup"
for path in / /profile /categories; do
  ab open "$APP$path" >/dev/null
  wait_js 'location.pathname === "/setup" && document.querySelector("h1")?.innerText === "Create a master password"' 20 \
    && log "  ok: $path lands on /setup" || { log "  FAIL: $path did not land on /setup (at $(ab get url))"; fail=1; }
done
shot a-02-dashboard-redirected-to-setup >/dev/null
check "dashboard header never showed" 'no_line "Vault"'

log "== network capture starts here, before any password is typed"
ab network har start --content none >/dev/null
ab network requests --clear >/dev/null

log "== step 1: a weak password is refused"
ab find label "Master password" fill "password1" --exact >/dev/null
ab find label "Confirm master password" fill "password1" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")?.innerText === "Too weak. Add more words or characters."' 10
check "meter reads below 3 (got $(meter))" '[[ "$(meter)" -lt 3 ]]'
check "alert reads 'Too weak. Add more words or characters.'" '[[ "$(alerts)" == "Too weak. Add more words or characters." ]]'
check "Continue is disabled for a weak password" '[[ "$(btn_disabled Continue)" == true ]]'
shot a-03-weak-password >/dev/null

log "== step 1: a strong password with a different confirmation is refused"
ab find label "Master password" fill "$PW" --exact >/dev/null
ab find label "Confirm master password" fill "${PW}x" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")?.innerText === "Passwords don'"'"'t match."' 10
check "meter reads 3 or more (got $(meter))" '[[ "$(meter)" -ge 3 ]]'
check "alert reads \"Passwords don't match.\"" '[[ "$(alerts)" == "Passwords don'"'"'t match." ]]'
check "Continue is disabled for a mismatched confirmation" '[[ "$(btn_disabled Continue)" == true ]]'
shot a-04-password-mismatch >/dev/null

log "== step 1: matching strong password enables Continue"
ab find label "Confirm master password" fill "$PW" --exact >/dev/null
wait_js '!document.querySelector("[role=alert]") && [...document.querySelectorAll("button")].some(b => b.innerText.trim() === "Continue" && !b.disabled)' 10
check "no alert and Continue enabled" '[[ -z "$(alerts)" && "$(btn_disabled Continue)" == false ]]'
shot a-05-password-ok >/dev/null
ab find role button click --name Continue --exact >/dev/null

log "== step 2: the recovery key is shown once"
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20 || die "no recovery key screen"
KEY="$(js 'document.querySelector("[data-testid=recovery-key]").innerText')"
mkdir -p "$STATE"; printf '%s\n' "$KEY" > "$STATE/recovery-a.txt"
check "heading 'Save your recovery key', 'Step 2 of 3'" '[[ "$(h1)" == "Save your recovery key" ]] && has_text "Step 2 of 3"'
check "key is 26 characters in groups of 4 joined by '-'" '[[ "$KEY" =~ ^([0-9A-Z]{4}-){6}[0-9A-Z]{2}$ ]]'
check "Continue is disabled until the box is ticked" '[[ "$(btn_disabled Continue)" == true ]]'
shot a-06-recovery-key >/dev/null
ab find label "I've saved my recovery key" check --exact >/dev/null
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText.trim() === "Continue" && !b.disabled)' 10
check "Continue is enabled after the box is ticked" '[[ "$(btn_disabled Continue)" == false ]]'
ab find role button click --name Continue --exact >/dev/null

log "== step 3: a wrong recovery key is refused and nothing is sent"
wait_js 'document.querySelector("h1")?.innerText === "Confirm your recovery key"' 10 || die "no confirm screen"
first="${KEY:0:1}"; bad_first="A"; [[ "$first" == A ]] && bad_first="B"
WRONG="$bad_first${KEY:1}"
ab find label "Recovery key" fill "$WRONG" --exact >/dev/null
ab find role button click --name "Finish setup" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 10
check "alert reads \"That doesn't match. Go back to see the key again.\"" '[[ "$(alerts)" == "That doesn'"'"'t match. Go back to see the key again." ]]'
check "still on step 3" '[[ "$(h1)" == "Confirm your recovery key" ]]'
posts="$(net_count --method POST --filter /protected/keys)"
check "no POST /protected/keys yet (count $posts)" '[[ "$posts" == 0 ]]'
check "no user_keys row yet" '[[ "$(db "select count(*) from user_keys where clerk_user_id='"'$UA'"'")" == 0 ]]'
shot a-07-wrong-recovery-key >/dev/null

log "== Back shows the same key; a lowercase, dashless retype finishes setup"
ab find role button click --name Back --exact >/dev/null
wait_js 'document.querySelector("[data-testid=recovery-key]")' 10 || die "Back did not return to step 2"
check "same key as before" '[[ "$(js "document.querySelector(\"[data-testid=recovery-key]\").innerText")" == "$KEY" ]]'
ab find label "I've saved my recovery key" check --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Confirm your recovery key"' 10 || die "no confirm screen the second time"
TYPED="$(tr 'A-Z' 'a-z' <<<"${KEY//-/}")"
ab find label "Recovery key" fill "$TYPED" --exact >/dev/null
shot a-08-recovery-key-typed >/dev/null
ab find role button click --name "Finish setup" --exact >/dev/null
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open after setup (at $(ab get url))"
log "  ok: dashboard opened at $(ab get url)"
shot a-09-dashboard-after-setup >/dev/null

log "== side effects of setup"
log "[net] requests to /protected/keys:"; net_lines --filter /protected/keys | sed 's/^/     /' | tee -a "$OUT"
row="$(db "select clerk_user_id, version, length(kdf_salt), length(wrapped_key_password), length(wrapped_key_recovery) from user_keys")"
log "[db] user_keys (clerk_user_id|version|salt bytes|pw copy bytes|recovery copy bytes): $row"
check "one row, A's, version 1, 16/60/60 bytes" '[[ "$row" == "$UA|1|16|60|60" ]]'
check "setup went straight to the dashboard, with no unlock prompt" '[[ "$(js location.pathname)" == / ]] && no_text "Unlock your vault"'

# ---------------------------------------------------------------------------------------------------
log "== 2. a reload drops the key: /unlock asks for the master password"
ab reload >/dev/null
wait_js 'location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' 30 \
  && log "  ok: a reload asks for the master password, because the vault key was only in memory" || die "no unlock screen after reload (at $(ab get url))"
check "heading 'Unlock your vault', A's email shown, no banner" '[[ "$(h1)" == "Unlock your vault" && -z "$(status_text)" ]] && has_text "$(email_for a)"'
check "no dashboard header on screen" 'no_line "Vault"'
shot a-10-unlock >/dev/null
dump_storage "$EV/a-storage-locked.json" || die "could not read the storage while locked"
ab open "$APP/setup" >/dev/null
wait_js 'location.pathname === "/unlock"' 20 && log "  ok: /setup does not stay reachable for A with keys" || { log "  FAIL: /setup stayed reachable after setup (at $(ab get url))"; fail=1; }

log "== wrong password: alert, no server call, still on /unlock"
ab network requests --clear >/dev/null
ab find label "Master password" fill "not-the-password-123" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert after a wrong password"
check "alert reads 'Wrong master password.'" '[[ "$(alerts)" == "Wrong master password." ]]'
check "still on /unlock" '[[ "$(js location.pathname)" == /unlock ]]'
nreq="$(nprotected)"
check "no request to /protected after the click (count $nreq)" '[[ "$nreq" == 0 ]]'
shot a-11-wrong-password >/dev/null

log "== right password opens the dashboard"
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock after setup"
shot a-12-dashboard-after-unlock >/dev/null

log "== no request carries the master password or the recovery key"
ab network har stop "$HAR1" >/dev/null
nposts="$(jq '[.log.entries[] | select(.request.method == "POST" and (.request.url | endswith("/protected/keys")))] | length' "$HAR1")"
check "HAR holds exactly one POST /protected/keys (got $nposts)" '[[ "$nposts" == 1 ]]'
log "  HAR: $(har_entries "$HAR1") requests, $(wc -c < "$HAR1" | tr -d ' ') bytes"
LOWER="$(tr 'A-Z' 'a-z' <<<"$KEY")"
for pair in "master password:$PW" "recovery key:$KEY" "recovery key without dashes:${KEY//-/}" \
  "recovery key lowercase:$LOWER" "recovery key lowercase without dashes:${LOWER//-/}" \
  "wrong retype:$WRONG" "weak password:password1"; do
  label="${pair%%:*}"; needle="${pair#*:}"
  if grep -qiF -- "$needle" "$HAR1"; then log "  FAIL: the HAR contains the $label"; fail=1; else log "  ok: the HAR does not contain the $label"; fi
done
body="$(jq -r '.log.entries[] | select(.request.method == "POST" and (.request.url | endswith("/protected/keys"))) | .request.postData.text' "$HAR1")"
log "[body] POST /protected/keys has fields: $(jq -r 'keys | join(", ")' <<<"$body")"
check "body is exactly the bundle fields and the verifier" '[[ "$(jq -r "keys | join(\",\")" <<<"$body")" == "kdf_params,kdf_salt,verifier,version,wrapped_key_password,wrapped_key_recovery" ]]'
VER="$(jq -r .verifier <<<"$body")"
check "the verifier matches the API pattern (32 bytes, standard padded base64)" '[[ "$VER" =~ ^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$ ]]'
check "GET /keys reports has_verifier true and no hash field" '[[ "$(vault api.sh a good GET /keys | cut -d" " -f2- | jq -c "[.has_verifier, (keys | map(select(test(\"verifier\"))) | join(\",\"))]")" == "[true,\"has_verifier\"]" ]]'
check "GET /keys returns the bundle that was sent" '[[ "$(vault api.sh a good GET /keys | cut -d" " -f2- | jq -cS "del(.has_verifier)")" == "$(jq -cS "del(.verifier)" <<<"$body")" ]]'
check "DB: verifier_hash is the 32-byte SHA-256 of the verifier sent" '[[ "$(db "select encode(verifier_hash, \$\$hex\$\$) from user_keys")" == "$(printf %s "$VER" | base64 -d | shasum -a 256 | cut -d" " -f1)" ]]'

log "== storage while unlocked holds no key material"
dump_storage "$EV/a-storage-unlocked.json" || die "could not read the storage while unlocked"
vault api.sh a good GET /keys | sed 's/^[0-9]* //' > "$W/bundle.json"
( cd "$REPO" && BUNDLE_FILE="$W/bundle.json" PW="$PW" npx vite-node "$S/crypto/needles.ts" 2>&1 | { grep -v '🍀' || true; } ) > "$W/needles.txt"
log "needles derived in node from GET /keys and the password: $(sed 's/:.*//' "$W/needles.txt" | tr '\n' ',' )"
[[ "$(wc -l < "$W/needles.txt" | tr -d ' ')" == 8 ]] || die "needles.ts did not print 8 lines"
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
  done < <({ cat "$W/needles.txt"; echo "master password:$PW"; echo "recovery key:$KEY"; echo "recovery key without dashes:${KEY//-/}"; })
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
shot a-13-unlock-next >/dev/null
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock from /profile"
check "after unlock the app is on /profile" '[[ "$(js location.pathname)" == /profile ]]'
shot a-14-profile-after-unlock >/dev/null

log "== sign-out locks: signing in again asks for the password"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "second sign-in as A"
wait_js 'location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' 20 || die "no unlock screen after signing in again (at $(ab get url))"
log "  ok: back on /unlock after sign-out and sign-in, in the same tab"
shot a-15-unlock-after-signin >/dev/null

# ---------------------------------------------------------------------------------------------------
log "== 3. backfill: a bundle with no verifier"
db "update user_keys set verifier_hash = NULL where clerk_user_id='$UA'" >/dev/null
check "API reports has_verifier false" '[[ "$(vault api.sh a good GET /keys | cut -d" " -f2- | jq -r .has_verifier)" == false ]]'
ab reload >/dev/null; wait_js 'location.pathname === "/unlock"' 20
N0="$(nverifier)"
fail_requests PUT /protected/keys/verifier
"$S/unlock.sh" a | tee -a "$OUT"
shot b-01-unlocked-with-put-aborted >/dev/null
check "with the PUT aborted the unlock still opened the dashboard" '[[ "$(js location.pathname)" == / ]]'
for _ in $(seq 1 40); do grep -q '^fail PUT ' "$NFLOG" && break; sleep 0.25; done
nput="$(grep -c '^fail PUT http://localhost:9000/protected/keys/verifier$' "$NFLOG" || true)"; nother="$(grep '^fail ' "$NFLOG" | grep -vc '^fail PUT http://localhost:9000/protected/keys/verifier$' || true)"
check "the unlock sent PUT /protected/keys/verifier and the interception aborted it (aborted: $nput, other failed: $nother)" '[[ "$nput" -ge 1 && "$nother" == 0 ]]'
check "the aborted PUT left the bundle without a verifier" '[[ "$(db "select count(*) from user_keys where verifier_hash is null")" == 1 ]]'
net_fail_stop
ab reload >/dev/null; wait_js 'location.pathname === "/unlock"' 20
"$S/unlock.sh" a | tee -a "$OUT"
for _ in $(seq 1 20); do [[ "$(vault api.sh a good GET /keys | cut -d' ' -f2- | jq -r .has_verifier)" == true ]] && break; sleep 0.5; done
check "the next unlock sent exactly one PUT /protected/keys/verifier, and it answered 204" '[[ "$(( $(nverifier) - N0 ))" == 1 ]]'
check "API reports has_verifier true" '[[ "$(vault api.sh a good GET /keys | cut -d" " -f2- | jq -r .has_verifier)" == true ]]'
check "DB: verifier_hash is 32 bytes" '[[ "$(db "select length(verifier_hash) from user_keys where clerk_user_id='"'$UA'"'")" == 32 ]]'
check "the dashboard is open" '[[ "$(js "$JS_DASHBOARD_READY")" == true ]]'
ab reload >/dev/null
"$S/unlock.sh" a | tee -a "$OUT"
check "a later unlock with has_verifier true sends no new PUT /protected/keys/verifier" '[[ "$(( $(nverifier) - N0 ))" == 1 ]]'

# ---------------------------------------------------------------------------------------------------
log "== 4. failed load with GET /protected/keys failing (L-4 then L-3)"
n=0
for path in /setup /unlock /recover /; do
  n=$((n + 1)); tag="L3-$n-$(tr -d / <<<"${path:-root}")"; tag="${tag%-}"
  log "-- $path"
  fail_keys
  ab open "$APP$path" >/dev/null
  wait_js 'document.querySelector("#modal-toasts")?.innerText.trim()' 15 || { log "  FAIL: no toast on $path"; fail=1; }
  toast="$(js 'document.querySelector("#modal-toasts")?.innerText.trim()')"
  shot "$tag-L4-toast" >/dev/null
  log "  toast: $toast"
  check "L-4: the global toast shows over the failed screen" '[[ -n "$toast" ]]'
  dismiss_toasts
  check "L-3: the h1 reads Couldn't load your keys" '[[ "$(js "document.querySelector(\"h1\")?.innerText")" == "Couldn'"'"'t load your keys" ]]'
  check "L-3: only the h1, Retry and Sign out are on the page" '[[ "$(js "$FAILED_TEXT")" == "Couldn'"'"'t load your keys|Retry|Sign out" ]]'
  prove_failed
  boxes="$(js "$BOXES")"; log "  boxes (top,bottom,left,right): $boxes"
  check "L-3: h1 y 64-96, Retry y 112-152, Sign out y 788-828" '[[ "$(jq -c "[.[\"Couldn'"'"'t load your keys\"][0:2], .Retry[0:2], .[\"Sign out\"][0:2]]" <<<"$boxes")" == "[[64,96],[112,152],[788,828]]" ]]'
  SIG_RETRY="$(js "($SIG)(\"Retry\")")"; SIG_OUT="$(js "($SIG)(\"Sign out\")")"
  log "  Retry: $SIG_RETRY"; log "  Sign out: $SIG_OUT"
  if [[ $n == 1 ]]; then echo "$SIG_RETRY" > "$STATE/sig-retry.json"; echo "$SIG_OUT" > "$STATE/sig-signout.json"; fi
  shot "$tag-L3" >/dev/null
  if [[ $n == 2 ]]; then
    click button Retry
    wait_js 'document.querySelector("h1")?.innerText === "Couldn'"'"'t load your keys" && document.querySelector("#modal-toasts")?.innerText.trim()' 15 \
      && log "  ok: Retry while the request still fails shows L-3 again with a fresh toast" || { log "  FAIL: Retry while the request still fails did not return to L-3 with a toast"; fail=1; }
    dismiss_toasts
  fi
  net_fail_stop
  click button Retry
  case "$path" in
    /recover) want='document.querySelector("h1")?.innerText === "Use your recovery key"' ;;
    /) want='location.pathname === "/unlock"' ;;
    *) want='location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' ;;
  esac
  wait_js "$want" 20 && log "  ok: Retry once the request works loads the screen (at $(ab get url))" || { log "  FAIL: Retry once the request works did not load the screen (at $(ab get url))"; fail=1; }
  shot "$tag-after-retry" >/dev/null
done

log "== Sign out on L-3"
fail_keys
ab open "$APP/" >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Couldn'"'"'t load your keys"' 20
dismiss_toasts
click button "Sign out"
wait_js "$JS_SIGNIN_FORM && !window.Clerk?.user" 20 && log "  ok: Sign out signed out and showed the sign-in form" || { log "  FAIL: Sign out did not sign out"; fail=1; }
net_fail_stop

log "== the same controls elsewhere"
ab reload >/dev/null; wait_js "$JS_SIGNIN_FORM" 20
signin a --no-setup | tee -a "$OUT"
wait_js 'location.pathname === "/unlock"' 20
SIG_UNLOCK_OUT="$(js "($SIG)(\"Sign out\")")"; log "  Unlock's Sign out: $SIG_UNLOCK_OUT"
check "Sign out on L-3 has the same size, colour, font, padding and icon as Unlock's, apart from its y position" '[[ "$(jq -c . "$STATE/sig-signout.json")" == "$(jq -c . <<<"$SIG_UNLOCK_OUT")" ]]'

# ---------------------------------------------------------------------------------------------------
log "== 5. B: a bundle made in another tab during setup sends B to /unlock, with a note and no toast"
"$S/signout.sh" >/dev/null
signin b --no-setup | tee -a "$OUT"
wait_js 'location.pathname === "/setup"' 20 || die "B was not sent to /setup"
fill_label "Master password" "$PW"
fill_label "Confirm master password" "$PW"
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Continue" && !b.disabled)' 10
click button Continue
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20 || die "no recovery key screen for B"
KEYB="$(js 'document.querySelector("[data-testid=recovery-key]").innerText')"
ab find label "I've saved my recovery key" check --exact >/dev/null
SIG_CONTINUE="$(js "($SIG)(\"Continue\")")"; log "  Setup 2's Continue: $SIG_CONTINUE"
shot b-02-setup-step2 >/dev/null
check "Retry has the same height, width, colour, radius and font as Setup 2's Continue" '[[ "$(jq -c "{h,w,bg,color,radius,font}" "$STATE/sig-retry.json")" == "$(jq -c "{h,w,bg,color,radius,font}" <<<"$SIG_CONTINUE")" ]]'
click button Continue
wait_js 'document.querySelector("h1")?.innerText === "Confirm your recovery key"' 10 || die "no confirm screen for B"
fill_label "Recovery key" "$KEYB"
shot b-03-confirm-step-tab1 >/dev/null
log "[tab 1] B waits on step 3 with the key typed; tab 2 finishes setup for B"
ab tab new "$APP/" >/dev/null
"$S/setup.sh" b | tee -a "$OUT" || die "setup for B in tab 2"
check "B has a key bundle now" '[[ "$(db "select count(*) from user_keys where clerk_user_id='"'$UB'"'")" == 1 ]]'
ab tab close >/dev/null
ab tab 1 >/dev/null 2>&1 || ab tab 0 >/dev/null 2>&1 || true
check "tab 1 is still on step 3" '[[ "$(h1)" == "Confirm your recovery key" ]]'
ab network requests --clear >/dev/null
click button "Finish setup"
wait_js 'location.pathname === "/unlock"' 30 || die "B was not sent to /unlock after the 409 (at $(ab get url), h1 $(h1))"
wait_js 'document.body.innerText.includes("This account already has a vault")' 10
log "[net] POST /protected/keys from tab 1:"; net_lines --method POST --filter /protected/keys | sed 's/^/     /' | tee -a "$OUT"
check "the POST got 409" 'net_lines --method POST --filter /protected/keys | grep -q " 409"'
check "note reads 'This account already has a vault...' in role=status" '[[ "$(status_text)" == "This account already has a vault, probably set up in another tab."* ]]'
check "heading is 'Unlock your vault', not 'Vault locked'" '[[ "$(h1)" == "Unlock your vault" ]]'
check "no red toast" '[[ "$(js "document.getElementById(\"modal-toasts\")?.innerText ?? \"\"")" == "" ]]'
shot b-04-unlock-after-409 >/dev/null
"$S/unlock.sh" b | tee -a "$OUT" || die "unlock B after the 409"
check "B's dashboard opened" '[[ "$(js location.pathname)" == / ]]'
check "B has exactly one bundle" '[[ "$(db "select count(*) from user_keys where clerk_user_id='"'$UB'"'")" == 1 ]]'
shot b-05-dashboard-after-409 >/dev/null

# ---------------------------------------------------------------------------------------------------
log "== 6. A saves an item and a record, then forgets the master password"
"$S/signout.sh" | tee -a "$OUT"
signin a --no-setup | tee -a "$OUT" || die "sign-in as A"
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock A"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load"
click button "Add item"
wait_dialogs "Add Item" 10 || die "Add Item modal did not open"
fill_label Name "$ITEM"
click button Save
wait_text "$ITEM" 20 || die "text never showed: $ITEM"; settle
click button "$ITEM"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
click button "Add record"
wait_dialogs "Add Record" 10 || die "Add Record modal did not open"
fill_label Value "$REC"
click button "Type Password"; wait_dialogs "Add Record|Type" 10; click option Username; wait_dialogs "Add Record" 10
click button Save
wait_text "$REC" 20 || die "text never showed: $REC"; settle
check "the record shows on the item page" 'has_text "$REC"'
check "DB: A's item and record are version 2 and hold no plaintext" '[[ "$(db "select count(*) from items where clerk_user_id='"'$UA'"' and enc_version=2")" == 1 && "$(db "select count(*) from records where enc_version=2 and value = '"'$REC'"'")" == 0 && "$(db "select count(*) from records where enc_version=2")" == 1 ]]'
shot a-16-record-before >/dev/null
SALT0="$(bundle_hex kdf_salt)"; PWCOPY0="$(bundle_hex wrapped_key_password)"; RECCOPY0="$(bundle_hex wrapped_key_recovery)"; ROWS0="$(rows_digest)"; VH0="$(db "select encode(verifier_hash, 'hex') from user_keys where clerk_user_id='$UA'")"
log "before: kdf_salt=$SALT0 pw_copy=$PWCOPY0 recovery_copy=$RECCOPY0 rows=$ROWS0"
cat > "$STATE/manifest-recover.json" <<JSON
{"categories":[{"name":"Default","color":"#F4C578"}],"items":[{"name":"$ITEM","category":"Default","records":[{"name":"Username","value":"$REC"}]}]}
JSON
check_rows env
check "check-rows opens every row before recovery" '[[ "$(tail -1 "$OUT")" == "ok "* ]]'
to_dashboard

log "== a deep link to /profile lands on the unlock screen, and Forgot master password? opens /recover"
ab network har start --content text >/dev/null
ab open "$APP/profile" >/dev/null
wait_js 'location.pathname === "/unlock" && location.search === "?next=%2Fprofile"' 20 || die "no /unlock?next=%2Fprofile (at $(ab get url))"
ab find role button click --name "Forgot master password?" --exact >/dev/null
wait_js 'location.pathname === "/recover"' 20 || die "/recover did not open (at $(ab get url))"
wait_js 'document.querySelector("h1")?.innerText === "Use your recovery key"' 20 || die "no recovery key step"
check "h1 'Use your recovery key', buttons Back and Continue, the lost-key warning" '[[ "$(h1)" == "Use your recovery key" && "$(buttons)" == "Back|Continue!" ]] && has_text "Lost this key too? Your data can'"'"'t be recovered."'
shot a-17-recover-step1 >/dev/null

log "== a malformed key and a wrong key are refused and call nothing"
ab network requests --clear >/dev/null
for bad in "K7QF-2M9X" "$WRONG_KEY"; do
  ab find label "Recovery key" fill "$bad" --exact >/dev/null
  ab find role button click --name Continue --exact >/dev/null
  wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert for $bad"
  check "alert for '$bad' reads the spec copy, still step 1" '[[ "$(alerts)" == "That recovery key doesn'"'"'t open this vault." && "$(h1)" == "Use your recovery key" ]]'
done
check "no request to /protected after both clicks (count $(nprotected))" '[[ "$(nprotected)" == 0 ]]'
shot a-18-wrong-key >/dev/null

log "== the right key opens step 2"
ab find label "Recovery key" fill "$KEY" --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Set a new master password"' 30 || die "step 2 did not open (alert: $(alerts))"
check "no status and no alert yet (the green 'Recovery key accepted.' is gone)" '[[ -z "$(status_text)" && -z "$(alerts)" ]]'
check "buttons Back and Save and unlock, Save disabled" '[[ "$(buttons)" == "Back|Save and unlock!" ]]'
check "page says the recovery key stays the same" 'has_text "Your recovery key stays the same. Your items aren'"'"'t touched."'
shot a-19-recover-step2 >/dev/null

log "== a weak password and a mismatch are refused"
ab find label "New master password" fill "password1" --exact >/dev/null
ab find label "Confirm new master password" fill "password1" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 10 || die "no weak alert"
check "weak: alert 'Too weak...', meter below 3, Save disabled" '[[ "$(alerts)" == "Too weak. Add more words or characters." && "$(js "$METER < 3")" == true && "$(js "$SAVE_DISABLED")" == true ]]'
ab find label "New master password" fill "$NEW" --exact >/dev/null
ab find label "Confirm new master password" fill "$NEW-x" --exact >/dev/null
wait_js "document.body.innerText.includes(\"Passwords don't match.\")" 10 || die "no mismatch alert"
check "mismatch: alert, meter at 3 or more, Save disabled" '[[ "$(alerts)" == "Passwords don'"'"'t match." && "$(js "$METER >= 3")" == true && "$(js "$SAVE_DISABLED")" == true ]]'
shot a-20-weak-mismatch >/dev/null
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
log "[net] after Save and unlock:"; net_lines --filter /protected/keys | sed 's/^/     /' | tee -a "$OUT"
check "exactly one PUT /protected/keys/password, status 200" '[[ "$(net_count --method PUT --filter /protected/keys/password)" == 1 ]] && net_lines --method PUT --filter /protected/keys/password | grep -q " 200"'
check "no POST to /protected/keys" '[[ "$(net_count --method POST --filter /protected/keys)" == 0 ]]'
shot a-21-profile-after-recover >/dev/null

log "== the database: new salt and password copy, the recovery copy and the rows untouched"
SALT1="$(bundle_hex kdf_salt)"; PWCOPY1="$(bundle_hex wrapped_key_password)"; RECCOPY1="$(bundle_hex wrapped_key_recovery)"; ROWS1="$(rows_digest)"
log "after:  kdf_salt=$SALT1 pw_copy=$PWCOPY1 recovery_copy=$RECCOPY1 rows=$ROWS1"
check "kdf_salt differs and is 16 bytes" '[[ "$SALT1" != "$SALT0" && ${#SALT1} == 32 ]]'
check "wrapped_key_password differs" '[[ -n "$PWCOPY1" && "$PWCOPY1" != "$PWCOPY0" ]]'
VH1="$(db "select encode(verifier_hash, 'hex') from user_keys where clerk_user_id='$UA'")"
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
ab find label "Master password" fill "$PW" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")' 30 || die "no alert for the old password"
check "old password: 'Wrong master password.', still on /unlock, no /protected request" '[[ "$(alerts)" == "Wrong master password." && "$(js location.pathname)" == /unlock && "$(nprotected)" == 0 ]]'
shot a-22-old-password-refused >/dev/null
"$S/unlock.sh" a "$NEW" | tee -a "$OUT" || die "the new password did not unlock"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open with the new password"
click button "$ITEM"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item did not open"; settle
check "after unlocking with the new password the record decrypts in the UI" 'has_text "$REC" && no_text "Couldn'"'"'t decrypt"'
shot a-23-record-after >/dev/null

log "== nothing secret reached the HAR, console, URL or storage"
dump_storage "$EV/a-storage-recovered.json" || die "could not read the storage after recovery"
ab network har stop "$HAR2" >/dev/null
NEEDLES=("$KEY" "$(tr -d '-' <<<"$KEY")" "$(tr 'A-Z' 'a-z' <<<"$KEY")" "$(tr -d '-' <<<"$KEY" | tr 'A-Z' 'a-z')" "$PW" "$NEW" "$NEW-x")
cons="$(ab console 2>&1)"; leak=0
[[ -n "$cons" && "$(har_entries "$HAR2")" -gt 0 ]] || die "the console or the HAR came back empty"
for n in "${NEEDLES[@]}"; do
  grep -qF -- "$n" "$HAR2" && { log "  FAIL: the HAR holds $n"; leak=1; fail=1; }
  grep -qF -- "$n" <<<"$cons" && { log "  FAIL: the console holds $n"; leak=1; fail=1; }
  grep -qF -- "$n" "$EV/a-storage-recovered.json" && { log "  FAIL: storage or the URL holds $n"; leak=1; fail=1; }
done
printf '{"planted":"%s"}' "$NEW" > "$STATE/planted.json"
grep -qF -- "$NEW" "$STATE/planted.json" && log "  control: the grep matches a planted password" || { log "  FAIL: recovery grep control"; fail=1; }
nput="$(jq '[.log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/keys/password")))] | length' "$HAR2")"
log "  HAR: ${#NEEDLES[@]} needles (key with and without dashes, lowercase, both passwords, the mismatch typo) over $(har_entries "$HAR2") entries, console and storage; $nput PUT /protected/keys/password"
check "no needle in the HAR, console, URL or storage" '[[ $leak == 0 ]]'
check "the HAR holds one PUT /protected/keys/password" '[[ "$nput" == 1 ]]'
check "its body has exactly kdf_params, kdf_salt, verifier, wrapped_key_password" '[[ "$(jq -r "[.log.entries[] | select(.request.method == \"PUT\" and (.request.url | test(\"/protected/keys/password\"))) | .request.postData.text | fromjson | keys | join(\",\")] | .[0]" "$HAR2")" == "kdf_params,kdf_salt,verifier,wrapped_key_password" ]]'

# ---------------------------------------------------------------------------------------------------
log "== 7. idle lock: restart vite with a 5 second limit and a fresh browser session"
trap 'restore; cleanup' EXIT
vite_stop
vite_start vite-autolock.log VITE_AUTO_LOCK_SECONDS=5 || die "vite did not restart"
browser_fresh || die "no sign-in form after the restart"
N="$(curl -s "$APP/src/configs/index.ts" | grep -o 'VITE_AUTO_LOCK_SECONDS": *"[0-9]*"' | grep -o '[0-9]*' | head -1)"
[[ -n "$N" && "$N" -le 30 ]] || die "vite is not serving VITE_AUTO_LOCK_SECONDS <= 30 (got '${N:-unset}')"
log "VITE_AUTO_LOCK_SECONDS served by vite: $N"
signin a --no-setup | tee -a "$OUT" || die "sign-in as A"
ab open "$APP/profile" >/dev/null
wait_path /unlock 20 || die "no /unlock"
check "a normal unlock shows 'Unlock your vault' and no banner" '[[ "$(h1)" == "Unlock your vault" && -z "$(status_text)" ]]'
"$S/unlock.sh" a "$NEW" | tee -a "$OUT" || die "unlock"
check "on /profile, unlocked" '[[ "$(js location.pathname)" == /profile ]]'
shot a-24-unlocked >/dev/null

log "== input inside the limit keeps the vault open"
half=$(( N / 2 + 1 ))
sleep "$half"; ab press Shift >/dev/null
sleep "$half"
check "still unlocked $((half * 2))s after unlocking, because of a key press at ${half}s" '[[ "$(js location.pathname)" == /profile ]]'

log "== $((N + 1))s of no input locks it"
wait_path /unlock $((N + 3)) || die "no lock after idling (at $(ab get url))"
check "heading is 'Vault locked'" '[[ "$(h1)" == "Vault locked" ]]'
log "[banner] $(status_text)"
check "banner reads 'Locked after $N seconds without activity. You're still signed in.'" '[[ "$(status_text)" == "Locked after $N seconds without activity. You'"'"'re still signed in." ]]'
check "still signed in as A" '[[ "$(js "window.Clerk?.user?.primaryEmailAddress?.emailAddress")" == "$(email_for a)" ]]'
check "the route is kept in next" '[[ "$(js "location.search")" == "?next=%2Fprofile" ]]'
shot a-25-vault-locked >/dev/null

log "== unlocking goes back to the route that was showing"
"$S/unlock.sh" a "$NEW" | tee -a "$OUT" || die "unlock after the idle lock"
check "back on /profile" '[[ "$(js location.pathname)" == /profile ]]'
shot a-26-back-on-profile >/dev/null

finish
