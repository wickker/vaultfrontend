#!/usr/bin/env bash
# An installed PWA that stays open picks up a new release. Builds the production app with
# VITE_BUILD_MARKER=v1 and VITE_UPDATE_CHECK_SECONDS=5 into a scratch dir (test-only values,
# passed as process env, never written to a file), serves it with `vite preview` on a free
# port (not 5173) through pwa/preview.config.mjs, which logs each request, and opens it. Then builds v2 and v3 into the same dir and checks: the timed
# check finds v2 but a touched visible tab is not reloaded; typed input blocks a resume reload;
# once the field is empty a hide and show reloads into v2 with no manual refresh; v3 lands the
# same way. Needs no API and no sign-in, so it does not use up.sh or its port.
# The browser cannot really hide in this harness, so "hide" and "show" override
# document.visibilityState and dispatch visibilitychange, which is the event the app listens to.
source "$(dirname "$0")/../lib.sh"
EV="$(evidence_dir)"; OUT="$EV/pwa-update.txt"; : > "$OUT"
PWA_SESSION=vaultfe-pwa
abp() { agent-browser --session "$PWA_SESSION" "$@"; }
DIST="$(mktemp -d)/dist"
PORT="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')"
[[ "$PORT" != 5173 ]] || { echo "picked 5173, retry" >&2; exit 1; }
URL="http://localhost:$PORT"
fail=0; PREVIEW_PID=""
log() { echo "$*" | tee -a "$OUT"; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
js() { abp eval "$1" | jq -r .; }
cleanup() {
  abp close >/dev/null 2>&1 || true
  [[ -n "$PREVIEW_PID" ]] && kill "$PREVIEW_PID" 2>/dev/null
  rm -rf "$(dirname "$DIST")"
}
trap cleanup EXIT
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }

build() {
  log "== build $1"
  (cd "$REPO" && VITE_BUILD_MARKER="$1" VITE_UPDATE_CHECK_SECONDS=5 node_modules/.bin/vite build \
    --mode pwa-verify --outDir "$DIST" --emptyOutDir >"$EV/pwa-build-$1.log" 2>&1) || die "build $1 failed, see pwa-build-$1.log"
}
# The marker of the build the page is running: read from the entry script it loaded.
marker() { js 'fetch(document.querySelector("script[type=module][src]").src).then(r => r.text()).then(t => (t.match(/VITE_BUILD_MARKER:"([^"]*)"/) || [])[1])'; }
entry() { js 'document.querySelector("script[type=module][src]").getAttribute("src")'; }
waiting() { js 'navigator.serviceWorker.getRegistration().then(r => !!r?.waiting)'; }
sw_requests() { grep -c 'GET /sw.js' "$REQ_LOG" || true; }
hide() { abp eval 'Object.defineProperty(document, "visibilityState", { configurable: true, get: () => "hidden" }); document.dispatchEvent(new Event("visibilitychange"))' >/dev/null; }
show() { abp eval 'delete document.visibilityState; document.dispatchEvent(new Event("visibilitychange"))' >/dev/null; }
sentinel_alive() { [[ "$(js 'window.__sentinel === 1')" == true ]]; }
plant() { abp eval 'window.__sentinel = 1' >/dev/null; }

build v1
REQ_LOG="$EV/pwa-requests.log"; : > "$REQ_LOG"
(cd "$REPO" && PWA_REQUEST_LOG="$REQ_LOG" exec node_modules/.bin/vite preview --config "$(dirname "$0")/../pwa/preview.config.mjs" \
  --outDir "$DIST" --port "$PORT" --strictPort >"$EV/pwa-preview.log" 2>&1) &
PREVIEW_PID=$!
for _ in $(seq 1 40); do curl -sf "$URL/" >/dev/null && break; sleep 0.25; done
curl -sf "$URL/" >/dev/null || die "preview did not come up on $PORT"
log "preview on $URL (pid $PREVIEW_PID), 5 s update check"

log "== open v1, and reload once so the service worker controls the page, as an installed app does"
abp close >/dev/null 2>&1 || true
for _ in 1 2 3 4 5; do abp open "$URL/" >/dev/null 2>&1 && break; sleep 1; done
wait_js_p() { local i; for ((i = 0; i < ${2:-20} * 4; i++)); do [[ "$(abp eval "Boolean($1)" 2>/dev/null)" == true ]] && return 0; sleep 0.25; done; return 1; }
wait_js_p 'navigator.serviceWorker.controller || false' 2 || true
wait_js_p 'navigator.serviceWorker.getRegistration().then(r => !!r?.active)' 5 || true
sleep 1
abp open "$URL/" >/dev/null
wait_js_p '!!navigator.serviceWorker.controller' 20 || die "page never came under service worker control"
wait_js_p '!!document.querySelector("input[name=identifier]")' 30 || die "sign-in form never showed"
E1="$(entry)"; M1="$(marker)"
log "[v1] entry script $E1, marker $M1"
check "running v1" '[[ "$M1" == v1 ]]'
shot pwa-01-v1 >/dev/null
plant
S0="$(sw_requests)"; log "sw.js requests so far: $S0"

log "== touched, visible tab: the timed check finds v2 but does not reload"
abp press Shift >/dev/null
build v2
wait_js_p 'navigator.serviceWorker.getRegistration().then(r => !!r?.waiting)' 30 || die "timed check never found v2 (no waiting worker)"
sleep 12
S1="$(sw_requests)"; log "sw.js requests now: $S1"
check "the timed check fetched sw.js again ($S0 -> $S1)" '[[ "$S1" -gt "$S0" ]]'
check "a v2 worker is waiting" '[[ "$(waiting)" == true ]]'
check "the page did not reload (sentinel alive)" 'sentinel_alive'
check "still running v1" '[[ "$(marker)" == v1 && "$(entry)" == "$E1" ]]'
shot pwa-02-held >/dev/null

log "== typed input: hide and show does not reload"
abp find role textbox fill "typed@example.com" >/dev/null 2>&1 || abp fill 'input[name=identifier]' 'typed@example.com' >/dev/null
check "the field holds typed text" '[[ "$(js "document.querySelector(\"input[name=identifier]\").value")" == typed@example.com ]]'
hide; sleep 1; show; sleep 4
check "no reload while the field is non-empty" 'sentinel_alive'
check "still running v1" '[[ "$(marker)" == v1 ]]'
shot pwa-03-typed-held >/dev/null

log "== field emptied: hide and show reloads into v2"
abp fill 'input[name=identifier]' '' >/dev/null
hide; sleep 1; show
wait_js_p 'window.__sentinel !== 1' 20 || true
wait_js_p '!!document.querySelector("input[name=identifier]")' 30 || die "no sign-in form after the reload"
check "the page reloaded (sentinel gone)" '! sentinel_alive'
E2="$(entry)"; M2="$(marker)"
log "[v2] entry script $E2, marker $M2"
check "now running v2, with a new entry script" '[[ "$M2" == v2 && "$E2" != "$E1" ]]'
S2="$(sw_requests)"; log "sw.js requests after the resume: $S2"
shot pwa-04-v2 >/dev/null

log "== resume with nothing typed: v3 lands on the show alone"
plant
abp press Shift >/dev/null
build v3
hide; sleep 1; show
wait_js_p 'window.__sentinel !== 1' 30 || true
wait_js_p '!!document.querySelector("input[name=identifier]")' 30 || die "no sign-in form after the second reload"
E3="$(entry)"; M3="$(marker)"
log "[v3] entry script $E3, marker $M3"
check "now running v3" '[[ "$M3" == v3 && "$E3" != "$E2" ]]'
shot pwa-05-v3 >/dev/null

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
