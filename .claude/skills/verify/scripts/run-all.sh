#!/usr/bin/env bash
# Run every journey in the documented order against one stack: up.sh once, reset.sh before each
# journey, down.sh at the end. pwa-update needs no stack (its own port, state dir and browser
# session), so it runs beside the others from the moment the stack is up. Prints one line per journey with its exit code, its ok and FAIL
# counts and its seconds, then the total from before up.sh to after the last journey. Exits 1 if
# any journey exits non-zero.
#
#   run-all.sh [result-file]
S="$(cd "$(dirname "$0")" && pwd)"
RES="${1:-/dev/null}"; : > "$RES"
LOGS="$(mktemp -d)"
now() { python3 -c 'import time; print(f"{time.time():.3f}")'; }
secs() { python3 -c "print(round($(now) - $1, 1))"; }
rec() { echo "$*" | tee -a "$RES"; }
JOURNEYS=(a11y keys-setup keys-verifier keys-unlock cross-user records default-category keys-recover crypto keys-autolock)

"$S/down.sh" >/dev/null 2>&1
T0="$(now)"; bad=0
t="$(now)"; "$S/up.sh" all > "$LOGS/up" 2>&1; rc=$?; rec "up exit=$rc secs=$(secs "$t") $(tail -1 "$LOGS/up" | sed 's/.*evidence=/evidence=/')"
[[ $rc == 0 ]] || { rec "up failed"; exit 1; }
EVDIR="$(tail -1 "$LOGS/up" | sed 's/.*evidence=//')"
for j in "${JOURNEYS[@]}"; do
  t="$(now)"
  "$S/reset.sh" > "$LOGS/$j.reset" 2>&1 || { rec "reset before $j failed: $(cat "$LOGS/$j.reset")"; bad=1; continue; }
  # keys-autolock is last, so it leaves vite on its 5 s limit instead of restarting it.
  VERIFY_KEEP_SHORT_LOCK=1 "$S/journeys/$j.sh" > "$LOGS/$j.log" 2>&1; rc=$?
  [[ $rc == 0 ]] || bad=1
  [[ $j == a11y ]] && { ( TP="$(now)"; "$S/journeys/pwa-update.sh" > "$LOGS/pwa-update.log" 2>&1; rc=$?; echo "$rc $(secs "$TP")" > "$LOGS/pwa-update.rc"; exit "$rc" ) & PWA_PID=$!; }
  rec "journey $j exit=$rc ok=$(grep -c '^  ok' "$LOGS/$j.log") fail=$(grep -c 'FAIL' "$LOGS/$j.log") secs=$(secs "$t")"
done
wait "$PWA_PID"; rc=$?
[[ $rc == 0 ]] || bad=1
rec "journey pwa-update exit=$rc ok=$(grep -c '^  ok' "$LOGS/pwa-update.log") fail=$(grep -c 'FAIL' "$LOGS/pwa-update.log") secs=$(cut -d' ' -f2 "$LOGS/pwa-update.rc") (ran beside the others)"
"$S/down.sh" >/dev/null 2>&1
rec "TOTAL secs=$(secs "$T0") failed=$bad evidence=$EVDIR logs=$LOGS"
exit "$bad"
