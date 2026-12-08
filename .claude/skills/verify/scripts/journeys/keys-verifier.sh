#!/usr/bin/env bash
# The key verifier backfill and the failed-load screen. Needs A with a key bundle that was
# saved with a verifier (run keys-setup.sh first, on a fresh API database) and B with none.
# A bundle without a verifier (verifier_hash set to NULL, as a bundle made before plan PR 19
# has) gets PUT /protected/keys/verifier at the next password unlock. With that PUT aborted the
# unlock still opens the dashboard and the next unlock tries again. Once has_verifier is true
# no later unlock sends it. Then with the API stopped, /setup, /unlock, /recover and / each
# show the global toast (hifi L-4), then the failed-load screen (L-3) with its boxes at
# 390x844. Retry with the API still down shows it again, and with the API back loads the
# screen. Sign out signs out. L-3's Retry and Sign out are compared with Setup step 2's
# Continue and Unlock's Sign out.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/keys-verifier.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
js() { ab eval "$1" | jq -r .; }
has_verifier() { vault api.sh a good GET /keys | cut -d' ' -f2- | jq -r .has_verifier; }
nverifier() { ab network requests --filter /protected/keys/verifier | grep -c 'PUT .* 204$' || true; }
api_stop() { kill "$(cat "$VAULT_REPO/.verify/state/server.pid")"; for _ in $(seq 1 20); do curl -sf "$API/" >/dev/null 2>&1 || return 0; sleep 0.25; done; return 1; }
api_start() {
  bash -c 'source "$1/lib.sh"
    cd "$STATE/run"
    ENV=dev DATABASE_URL="$PG_URL" FRONTEND_ORIGINS="$ALLOWED_ORIGIN" ENCRYPTION_KEY="$(cat "$STATE/encryption_key")" CLERK_SECRET_KEY="$(clerk_secret)" \
      nohup ./vault-server >> "$(evidence_dir)/server.log" 2>&1 &
    echo $! > "$STATE/server.pid"' _ "$VAULT_SCRIPTS"
  for _ in $(seq 1 30); do curl -sf "$API/" >/dev/null 2>&1 && break; sleep 0.5; done
  for _ in $(seq 1 5); do [[ "$(vault api.sh a good GET /categories | cut -c1-3)" == 200 ]] && return 0; sleep 1; done
  return 1
}
BOXES='JSON.stringify(Object.fromEntries([...document.querySelectorAll("h1, button")].map(e => { const r = e.getBoundingClientRect(); return [e.innerText || e.getAttribute("aria-label"), [Math.round(r.top), Math.round(r.bottom), Math.round(r.left), Math.round(r.right)]] })))'
SIG='(sel) => { const e = [...document.querySelectorAll("button")].find(b => b.innerText === sel); const c = getComputedStyle(e); const r = e.getBoundingClientRect(); return JSON.stringify({ cls: e.className, h: Math.round(r.height), w: Math.round(r.width), bg: c.backgroundColor, color: c.color, radius: c.borderRadius, font: c.fontSize + "/" + c.fontWeight, pad: c.padding, gap: c.columnGap, svg: e.querySelector("svg")?.getAttribute("class") ?? "" }) }'
signin() { "$S/signin.sh" "$@" || { ab open "$APP/" >/dev/null; sleep 2; "$S/signin.sh" "$@"; }; }
FAILED_TEXT='document.body.innerText.trim().split(/\n+/).join("|")'

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id='$UA' and verifier_hash is not null")" == 1 ]] || die "A needs a bundle with a verifier; run keys-setup.sh on a fresh database first"
[[ "$(db "select count(*) from user_keys where clerk_user_id='$UB'")" == 0 ]] || die "B must have no bundle"
ab set viewport 390 844 >/dev/null

log "== backfill: a bundle with no verifier"
db "update user_keys set verifier_hash = NULL where clerk_user_id='$UA'" >/dev/null
check "API reports has_verifier false" '[[ "$(has_verifier)" == false ]]'
N0="$(nverifier)"
ab network route '**/protected/keys/verifier' --abort >/dev/null
signin a | tee -a "$OUT"
shot b-01-unlocked-with-put-aborted >/dev/null
check "with the PUT aborted the unlock still opened the dashboard" '[[ "$(js location.pathname)" == / ]]'
sleep 1
check "the aborted PUT left the bundle without a verifier" '[[ "$(db "select count(*) from user_keys where verifier_hash is null")" == 1 ]]'
"$S/signout.sh" >/dev/null
ab network unroute >/dev/null
ab reload >/dev/null
wait_js "$JS_SIGNIN_FORM" 20
signin a | tee -a "$OUT"
for _ in $(seq 1 20); do [[ "$(has_verifier)" == true ]] && break; sleep 0.5; done
check "the next unlock sent exactly one PUT /protected/keys/verifier, and it answered 204" '[[ "$(( $(nverifier) - N0 ))" == 1 ]]'
check "API reports has_verifier true" '[[ "$(has_verifier)" == true ]]'
check "DB: verifier_hash is 32 bytes" '[[ "$(db "select length(verifier_hash) from user_keys where clerk_user_id='"'$UA'"'")" == 32 ]]'
check "the dashboard is open" '[[ "$(js "$JS_DASHBOARD_READY")" == true ]]'
ab reload >/dev/null
"$S/unlock.sh" a | tee -a "$OUT"
check "a later unlock with has_verifier true sends no new PUT /protected/keys/verifier" '[[ "$(( $(nverifier) - N0 ))" == 1 ]]'

log "== failed load with the API stopped (L-4 then L-3)"
"$S/signout.sh" >/dev/null || true
ab reload >/dev/null; wait_js "$JS_SIGNIN_FORM" 20
signin a --no-setup | tee -a "$OUT"
wait_js 'location.pathname === "/unlock"' 20
n=0
for path in /setup /unlock /recover /; do
  n=$((n + 1)); tag="L3-$n-$(tr -d / <<<"${path:-root}")"; tag="${tag%-}"
  log "-- $path"
  api_stop || die "API did not stop"
  ab open "$APP$path" >/dev/null
  wait_js 'document.querySelector("#modal-toasts")?.innerText.trim()' 15 || { log "  FAIL: no toast on $path"; fail=1; }
  toast="$(js 'document.querySelector("#modal-toasts")?.innerText.trim()')"
  shot "$tag-L4-toast" >/dev/null
  log "  toast: $toast"
  check "L-4: the global toast shows over the failed screen" '[[ -n "$toast" ]]'
  wait_js '!document.querySelector("#modal-toasts")?.innerText.trim()' 15
  check "L-3: the h1 reads Couldn't load your keys" '[[ "$(js "document.querySelector(\"h1\")?.innerText")" == "Couldn'"'"'t load your keys" ]]'
  check "L-3: only the h1, Retry and Sign out are on the page" '[[ "$(js "$FAILED_TEXT")" == "Couldn'"'"'t load your keys|Retry|Sign out" ]]'
  boxes="$(js "$BOXES")"; log "  boxes (top,bottom,left,right): $boxes"
  check "L-3: h1 y 64-96, Retry y 112-152, Sign out y 788-828" '[[ "$(jq -c "[.[\"Couldn'"'"'t load your keys\"][0:2], .Retry[0:2], .[\"Sign out\"][0:2]]" <<<"$boxes")" == "[[64,96],[112,152],[788,828]]" ]]'
  SIG_RETRY="$(js "($SIG)(\"Retry\")")"; SIG_OUT="$(js "($SIG)(\"Sign out\")")"
  log "  Retry: $SIG_RETRY"; log "  Sign out: $SIG_OUT"
  if [[ $n == 1 ]]; then echo "$SIG_RETRY" > "$STATE/sig-retry.json"; echo "$SIG_OUT" > "$STATE/sig-signout.json"; fi
  shot "$tag-L3" >/dev/null
  if [[ $n == 2 ]]; then
    ab find role button click --name Retry --exact >/dev/null
    wait_js 'document.querySelector("h1")?.innerText === "Couldn'"'"'t load your keys" && document.querySelector("#modal-toasts")?.innerText.trim()' 15 \
      && log "  ok: Retry with the API still down shows L-3 again with a fresh toast" || { log "  FAIL: Retry with the API down did not return to L-3 with a toast"; fail=1; }
    wait_js '!document.querySelector("#modal-toasts")?.innerText.trim()' 15
  fi
  api_start || die "API did not start"
  ab find role button click --name Retry --exact >/dev/null
  case "$path" in
    /recover) want='document.querySelector("h1")?.innerText === "Use your recovery key"' ;;
    /) want='location.pathname === "/unlock"' ;;
    *) want='location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Unlock your vault"' ;;
  esac
  wait_js "$want" 20 && log "  ok: Retry with the API back loads the screen (at $(ab get url))" || { log "  FAIL: Retry with the API back did not load the screen (at $(ab get url))"; fail=1; }
  shot "$tag-after-retry" >/dev/null
done

log "== Sign out on L-3"
api_stop || die "API did not stop"
ab open "$APP/" >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Couldn'"'"'t load your keys"' 20
wait_js '!document.querySelector("#modal-toasts")?.innerText.trim()' 15
ab find role button click --name "Sign out" --exact >/dev/null
wait_js "$JS_SIGNIN_FORM && !window.Clerk?.user" 20 && log "  ok: Sign out signed out and showed the sign-in form" || { log "  FAIL: Sign out did not sign out"; fail=1; }
api_start || die "API did not start"

log "== the same controls elsewhere"
ab reload >/dev/null; wait_js "$JS_SIGNIN_FORM" 20
signin a --no-setup | tee -a "$OUT"
wait_js 'location.pathname === "/unlock"' 20
SIG_UNLOCK_OUT="$(js "($SIG)(\"Sign out\")")"; log "  Unlock's Sign out: $SIG_UNLOCK_OUT"
check "Sign out on L-3 has the same classes, size, colour and icon as Unlock's, apart from its y position" '[[ "$(jq -c . "$STATE/sig-signout.json")" == "$(jq -c . <<<"$SIG_UNLOCK_OUT")" ]]'
"$S/signout.sh" >/dev/null
signin b --no-setup | tee -a "$OUT"
wait_js 'location.pathname === "/setup"' 20
ab find label "Master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
ab find label "Confirm master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Continue" && !b.disabled)' 10
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20
ab find label "I've saved my recovery key" check --exact >/dev/null
SIG_CONTINUE="$(js "($SIG)(\"Continue\")")"; log "  Setup 2's Continue: $SIG_CONTINUE"
shot b-02-setup-step2 >/dev/null
check "Retry has the same classes, height, width, colour and radius as Setup 2's Continue" '[[ "$(jq -c "del(.pad,.gap)|.cls" "$STATE/sig-retry.json")" == "$(jq -c "del(.pad,.gap)|.cls" <<<"$SIG_CONTINUE")" && "$(jq -c "{h,w,bg,color,radius,font}" "$STATE/sig-retry.json")" == "$(jq -c "{h,w,bg,color,radius,font}" <<<"$SIG_CONTINUE")" ]]'
"$S/signout.sh" >/dev/null || true

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit "$fail"
