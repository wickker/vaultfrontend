#!/usr/bin/env bash
# A new user (A) signs in and must set a master password and confirm a recovery key before
# the dashboard opens. Checks the dashboard is unreachable first, a weak password and a
# wrong recovery key are refused, one POST /protected/keys stores the bundle, and no
# request carries the master password or the recovery key. Needs a fresh API database
# (reset.sh), because A must have no key bundle.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
EV="$(evidence_dir)"; OUT="$EV/keys-setup.txt"; HAR="$EV/keys-setup.har"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
js() { ab eval "$1" | jq -r .; }
h1() { js 'document.querySelector("h1")?.innerText'; }
alerts() { js '[...document.querySelectorAll("[role=alert]")].map(e => e.innerText).join("|")'; }
btn_disabled() { js "[...document.querySelectorAll('button')].find(b => b.innerText.trim() === '$1')?.disabled"; }
meter() { js 'document.querySelector("[role=meter][aria-label=\"Password strength\"]")?.getAttribute("aria-valuenow")'; }
PW="$VERIFY_THROWAWAY_MASTER_PASSWORD"

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"
n="$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select count(*) from user_keys where clerk_user_id='$UA'")"
[[ "$n" == 0 ]] || die "A already has a key bundle; run reset.sh"

log "== A signs in through the Clerk form and must be sent to /setup"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
wait_js 'location.pathname === "/setup" && document.querySelector("h1")' 20 || die "A was not sent to /setup"
check "path is /setup, heading is 'Create a master password', text is 'Step 1 of 3'" \
  '[[ "$(h1)" == "Create a master password" ]] && body_text | grep -qF "Step 1 of 3"'
shot a-01-setup-empty >/dev/null

log "== the dashboard and other signed-in routes are unreachable before setup"
for path in / /profile /categories; do
  ab open "$APP$path" >/dev/null
  wait_js 'location.pathname === "/setup" && document.querySelector("h1")?.innerText === "Create a master password"' 20 \
    && log "  ok: $path lands on /setup" || { log "  FAIL: $path did not land on /setup (at $(ab get url))"; fail=1; }
done
shot a-02-dashboard-redirected-to-setup >/dev/null
check "dashboard header never showed" '! body_text | grep -qx "Vault"'

log "== network capture starts here, before any password is typed"
ab network har start --content none >/dev/null
ab network requests --clear >/dev/null

log "== step 1: a weak password is refused"
ab find label "Master password" fill "password1" --exact >/dev/null
ab find label "Confirm master password" fill "password1" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")?.innerText === "Too weak. Add more words or characters."' 10
check "meter reads below 3 (got $(meter))" '[[ "$(meter)" -lt 3 ]]'
check "alert reads 'Too weak. Add more words or characters.'" '[[ "$(alerts)" == "Too weak. Add more words or characters." ]]'
check "Continue is disabled" '[[ "$(btn_disabled Continue)" == true ]]'
shot a-03-weak-password >/dev/null

log "== step 1: a strong password with a different confirmation is refused"
ab find label "Master password" fill "$PW" --exact >/dev/null
ab find label "Confirm master password" fill "${PW}x" --exact >/dev/null
wait_js 'document.querySelector("[role=alert]")?.innerText === "Passwords don'"'"'t match."' 10
check "meter reads 3 or more (got $(meter))" '[[ "$(meter)" -ge 3 ]]'
check "alert reads \"Passwords don't match.\"" '[[ "$(alerts)" == "Passwords don'"'"'t match." ]]'
check "Continue is disabled" '[[ "$(btn_disabled Continue)" == true ]]'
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
check "heading 'Save your recovery key', 'Step 2 of 3'" '[[ "$(h1)" == "Save your recovery key" ]] && body_text | grep -qF "Step 2 of 3"'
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
posts="$(ab network requests --method POST --filter /protected/keys | grep -c 'protected/keys' || true)"
check "no POST /protected/keys yet (count $posts)" '[[ "$posts" == 0 ]]'
check "no user_keys row yet" '[[ "$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select count(*) from user_keys where clerk_user_id='"'$UA'"'")" == 0 ]]'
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

log "== side effects"
log "[net] requests to /protected/keys:"; ab network requests --filter /protected/keys | sed 's/^/     /' | tee -a "$OUT"
row="$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select clerk_user_id, version, length(kdf_salt), length(wrapped_key_password), length(wrapped_key_recovery) from user_keys")"
log "[db] user_keys (clerk_user_id|version|salt bytes|pw copy bytes|recovery copy bytes): $row"
check "one row, A's, version 1, 16/60/60 bytes" '[[ "$row" == "$UA|1|16|60|60" ]]'
check "setup went straight to the dashboard, with no unlock prompt" '! body_text | grep -qF "Unlock your vault"'
ab reload >/dev/null
wait_js 'location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' 30 \
  && log "  ok: a reload asks for the master password, because the vault key was only in memory" || { log "  FAIL: no unlock screen after reload (at $(ab get url))"; fail=1; }
ab open "$APP/setup" >/dev/null
wait_js 'location.pathname === "/unlock"' 20 && log "  ok: /setup does not stay reachable for A with keys" || { log "  FAIL: /setup stayed reachable after setup (at $(ab get url))"; fail=1; }
"$S/unlock.sh" a | tee -a "$OUT" || { log "  FAIL: unlocking after setup"; fail=1; }

log "== no request carries the master password or the recovery key"
ab network har stop "$HAR" >/dev/null
nposts="$(jq '[.log.entries[] | select(.request.method == "POST" and (.request.url | endswith("/protected/keys")))] | length' "$HAR")"
check "HAR holds exactly one POST /protected/keys (got $nposts)" '[[ "$nposts" == 1 ]]'
log "  HAR: $(jq '.log.entries | length' "$HAR") requests, $(wc -c < "$HAR" | tr -d ' ') bytes"
LOWER="$(tr 'A-Z' 'a-z' <<<"$KEY")"
for pair in "master password:$PW" "recovery key:$KEY" "recovery key without dashes:${KEY//-/}" \
  "recovery key lowercase:$LOWER" "recovery key lowercase without dashes:${LOWER//-/}" \
  "wrong retype:$WRONG" "weak password:password1"; do
  label="${pair%%:*}"; needle="${pair#*:}"
  if grep -qiF -- "$needle" "$HAR"; then log "  FAIL: the HAR contains the $label"; fail=1; else log "  ok: the HAR does not contain the $label"; fi
done
body="$(jq -r '.log.entries[] | select(.request.method == "POST" and (.request.url | endswith("/protected/keys"))) | .request.postData.text' "$HAR")"
log "[body] POST /protected/keys has fields: $(jq -r 'keys | join(", ")' <<<"$body")"
check "body is exactly the bundle fields and the verifier" '[[ "$(jq -r "keys | join(\",\")" <<<"$body")" == "kdf_params,kdf_salt,verifier,version,wrapped_key_password,wrapped_key_recovery" ]]'
VER="$(jq -r .verifier <<<"$body")"
check "the verifier matches the API pattern (32 bytes, standard padded base64)" '[[ "$VER" =~ ^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$ ]]'
check "GET /keys reports has_verifier true and no hash field" '[[ "$(vault api.sh a good GET /keys | cut -d" " -f2- | jq -c "[.has_verifier, (keys | map(select(test(\"verifier\"))) | join(\",\"))]")" == "[true,\"has_verifier\"]" ]]'
check "DB: verifier_hash is the 32-byte SHA-256 of the verifier sent" '[[ "$(docker exec vault-verify-pg psql -U vault -d vault -tAc "select encode(verifier_hash, \$\$hex\$\$) from user_keys")" == "$(printf %s "$VER" | base64 -d | shasum -a 256 | cut -d" " -f1)" ]]'

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
