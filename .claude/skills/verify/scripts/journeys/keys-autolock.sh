#!/usr/bin/env bash
# The vault locks after VITE_AUTO_LOCK_SECONDS without input. The journey restarts vite with
# VITE_AUTO_LOCK_SECONDS=5 as process env (it beats .env.local, which is never edited), starts a
# fresh browser session, and restores vite and the session when it ends (unless VERIFY_KEEP_SHORT_LOCK=1). A has no bundle on a
# fresh API database, so sign-in finishes setup first. Unlocks A, checks that input keeps the vault
# open, then idles past the limit and expects "Vault locked".
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
EV="$(evidence_dir)"; OUT="$EV/keys-autolock.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
h1() { js 'document.querySelector("h1")?.innerText'; }
status_text() { js '[...document.querySelectorAll("[role=status]:not(#modal-toasts)")].map(e => e.innerText).join("|")'; }

# VERIFY_KEEP_SHORT_LOCK=1 leaves the 5 s limit on, for a caller that runs nothing after this journey.
restore() { [[ "${VERIFY_KEEP_SHORT_LOCK:-}" == 1 ]] || { vite_stop; vite_start vite.log && browser_fresh || true; }; }
trap restore EXIT
vite_stop
vite_start vite-autolock.log VITE_AUTO_LOCK_SECONDS=5 || die "vite did not restart"
browser_fresh || die "no sign-in form after the restart"
N="$(curl -s "$APP/src/configs/index.ts" | grep -o 'VITE_AUTO_LOCK_SECONDS": *"[0-9]*"' | grep -o '[0-9]*' | head -1)"
[[ -n "$N" && "$N" -le 30 ]] || die "vite is not serving VITE_AUTO_LOCK_SECONDS <= 30 (got '${N:-unset}')"
log "VITE_AUTO_LOCK_SECONDS served by vite: $N"

log "== A signs in and unlocks"
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
ab open "$APP/profile" >/dev/null
wait_path /unlock 20 || die "no /unlock"
check "a normal unlock shows 'Unlock your vault' and no banner" '[[ "$(h1)" == "Unlock your vault" && -z "$(status_text)" ]]'
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock"
check "on /profile, unlocked" '[[ "$(js location.pathname)" == /profile ]]'
shot a-01-unlocked >/dev/null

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
shot a-02-vault-locked >/dev/null

log "== unlocking goes back to the route that was showing"
"$S/unlock.sh" a | tee -a "$OUT" || die "unlock after the idle lock"
check "back on /profile" '[[ "$(js location.pathname)" == /profile ]]'
shot a-03-back-on-profile >/dev/null

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
