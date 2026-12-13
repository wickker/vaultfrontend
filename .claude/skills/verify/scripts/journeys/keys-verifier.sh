#!/usr/bin/env bash
# The key verifier backfill and the failed-load screen. Needs a fresh API database (reset.sh):
# A signs in and finishes setup, which saves a bundle with a verifier, and B has none.
# A bundle without a verifier (verifier_hash set to NULL, as a bundle made before plan PR 19
# has) gets PUT /protected/keys/verifier at the next password unlock. With that PUT aborted the
# unlock still opens the dashboard and the next unlock tries again. The hash is set to NULL before
# the reload that reads GET /keys, because the app caches has_verifier from that read and sends
# the PUT only when it was false. The journey checks the PUT was sent and aborted. Once has_verifier is true
# no later unlock sends it. Then with GET /protected/keys failing, /setup, /unlock, /recover and /
# each show the global toast (hifi L-4), then the failed-load screen (L-3) with its boxes at
# 390x844. Retry while it still fails shows it again, and once it works loads the screen. Sign
# out signs out. The failure is a CDP interception of that one request (net_fail_start), so the
# API on port 9000 keeps running for anyone sharing it, and the journey checks that. L-3's Retry and Sign out are compared with Setup step 2's
# Continue and Unlock's Sign out.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
EV="$(evidence_dir)"; OUT="$EV/keys-verifier.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
has_verifier() { vault api.sh a good GET /keys | cut -d' ' -f2- | jq -r .has_verifier; }
nverifier() { ab network requests --filter /protected/keys/verifier | grep -c 'PUT .* 204$' || true; }
BOXES='JSON.stringify(Object.fromEntries([...document.querySelectorAll("h1, button")].map(e => { const r = e.getBoundingClientRect(); return [e.innerText || e.getAttribute("aria-label"), [Math.round(r.top), Math.round(r.bottom), Math.round(r.left), Math.round(r.right)]] })))'
SIG='(sel) => { const e = [...document.querySelectorAll("button")].find(b => b.innerText === sel); const c = getComputedStyle(e); const r = e.getBoundingClientRect(); const i = e.querySelector("svg"); const ic = i && getComputedStyle(i); return JSON.stringify({ h: Math.round(r.height), w: Math.round(r.width), bg: c.backgroundColor, color: c.color, radius: c.borderRadius, font: c.fontSize + "/" + c.fontWeight, pad: c.padding, gap: c.columnGap, icon: i ? [Math.round(i.getBoundingClientRect().width), ic.color].join("/") : "" }) }'
signin() { "$S/signin.sh" "$@" || { ab open "$APP/" >/dev/null; wait_js "$JS_SIGNIN_FORM" 20; "$S/signin.sh" "$@"; }; }
API_PID="$(lsof -nP -t -iTCP:9000 -sTCP:LISTEN)"
NF=0
# fail_keys: GET /protected/keys fails from now on. prove_failed: only that request failed, and
# the API process is the one that was running, still answering other calls.
trap net_fail_stop EXIT
fail_requests() { NF=$((NF + 1)); NFLOG="$EV/net-fail-$NF.log"; net_fail_start "$1" "$2" "$NFLOG" || die "could not intercept $1 $2"; }
fail_keys() { fail_requests GET /protected/keys; }
prove_failed() {
  local nfail nother; nfail="$(grep -c '^fail ' "$NFLOG" || true)"; nother="$(grep '^fail ' "$NFLOG" | grep -vc '^fail GET http://localhost:9000/protected/keys$' || true)"
  check "interception failed ${nfail} GET /protected/keys and nothing else (other failed: $nother)" '[[ "$nfail" -ge 1 && "$nother" == 0 ]]'
  check "the API is the same process on 9000 and still answers A (200)" '[[ "$(lsof -nP -t -iTCP:9000 -sTCP:LISTEN)" == "$API_PID" && "$(vault api.sh a good GET /categories | cut -c1-3)" == 200 ]]'
}
FAILED_TEXT='document.body.innerText.trim().split(/\n+/).join("|")'

ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$(db "select count(*) from user_keys where clerk_user_id='$UB'")" == 0 ]] || die "B must have no bundle; run reset.sh"

log "== A signs in (finishing setup on a fresh database), then the bundle loses its verifier and the page reloads"
signin a | tee -a "$OUT"
[[ "$(db "select count(*) from user_keys where clerk_user_id='$UA' and verifier_hash is not null")" == 1 ]] || die "A has no bundle with a verifier"
log "== backfill: a bundle with no verifier"
db "update user_keys set verifier_hash = NULL where clerk_user_id='$UA'" >/dev/null
check "API reports has_verifier false" '[[ "$(has_verifier)" == false ]]'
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
for _ in $(seq 1 20); do [[ "$(has_verifier)" == true ]] && break; sleep 0.5; done
check "the next unlock sent exactly one PUT /protected/keys/verifier, and it answered 204" '[[ "$(( $(nverifier) - N0 ))" == 1 ]]'
check "API reports has_verifier true" '[[ "$(has_verifier)" == true ]]'
check "DB: verifier_hash is 32 bytes" '[[ "$(db "select length(verifier_hash) from user_keys where clerk_user_id='"'$UA'"'")" == 32 ]]'
check "the dashboard is open" '[[ "$(js "$JS_DASHBOARD_READY")" == true ]]'
ab reload >/dev/null
"$S/unlock.sh" a | tee -a "$OUT"
check "a later unlock with has_verifier true sends no new PUT /protected/keys/verifier" '[[ "$(( $(nverifier) - N0 ))" == 1 ]]'

log "== failed load with GET /protected/keys failing (L-4 then L-3)"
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
"$S/signout.sh" >/dev/null
signin b --no-setup | tee -a "$OUT"
wait_js 'location.pathname === "/setup"' 20
fill_label "Master password" "$VERIFY_THROWAWAY_MASTER_PASSWORD"
fill_label "Confirm master password" "$VERIFY_THROWAWAY_MASTER_PASSWORD"
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Continue" && !b.disabled)' 10
click button Continue
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20
ab find label "I've saved my recovery key" check --exact >/dev/null
SIG_CONTINUE="$(js "($SIG)(\"Continue\")")"; log "  Setup 2's Continue: $SIG_CONTINUE"
shot b-02-setup-step2 >/dev/null
check "Retry has the same height, width, colour, radius and font as Setup 2's Continue" '[[ "$(jq -c "{h,w,bg,color,radius,font}" "$STATE/sig-retry.json")" == "$(jq -c "{h,w,bg,color,radius,font}" <<<"$SIG_CONTINUE")" ]]'

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit "$fail"
