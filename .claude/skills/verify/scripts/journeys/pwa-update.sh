#!/usr/bin/env bash
# An installed PWA picks up new releases (registerType autoUpdate, as on main). Builds with
# VITE_BUILD_MARKER into one scratch dir (VITE_UPDATE_CHECK_SECONDS=5 is a test-only value, passed as
# process env, never written to a file), serves it with `vite preview` on a free port (not 5173)
# through pwa/preview.config.mjs, which logs each request, and checks:
#  (a) rollout: a client built from c0eff9f, from before the explicit registerSW call, reaches this
#      branch's build on one plain reload;
#  (b) typed input: with text in the email field, a resume and the timer start no update (no sw.js
#      request, page and text untouched); once it is empty a resume picks up the next build;
#  (c) two tabs: a tab that loads a release reloads the other tab, typed text included. That is
#      main's behavior and is recorded, not blocked.
# Needs no API and no sign-in, so it does not use up.sh or its port.
# The browser cannot really hide in this harness, so "hide" and "show" override
# document.visibilityState and dispatch visibilitychange, which is the event the app listens to.
source "$(dirname "$0")/../lib.sh"
EV="$(evidence_dir)"; OUT="$EV/pwa-update.txt"; : > "$OUT"
PWA_SESSION=vaultfe-pwa
abp() { agent-browser --session "$PWA_SESSION" "$@"; }
shot() { abp screenshot "$EV/$1.png" >/dev/null && echo "$EV/$1.png"; }
DIST="$(mktemp -d)/dist"
BASE_SRC="$(mktemp -d)"
BASE_REV=c0eff9f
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
  rm -rf "$(dirname "$DIST")" "$BASE_SRC"
}
trap cleanup EXIT
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }

build() {
  log "== build $1"
  (cd "$REPO" && VITE_BUILD_MARKER="$1" VITE_UPDATE_CHECK_SECONDS=5 node_modules/.bin/vite build \
    --mode pwa-verify --outDir "$DIST" --emptyOutDir >"$EV/pwa-build-$1.log" 2>&1) || die "build $1 failed, see pwa-build-$1.log"
}
# An older client: c0eff9f's source, installed from its own yarn.lock (it still imports packages
# this branch removed), built into the same dir.
build_base() {
  log "== build $BASE_REV as $1 (an older client)"
  git -C "$REPO" archive "$BASE_REV" | tar -x -C "$BASE_SRC" || die "git archive $BASE_REV failed"
  (cd "$BASE_SRC" && yarn install --frozen-lockfile --prefer-offline --ignore-scripts >"$EV/pwa-install-$1.log" 2>&1) \
    || die "yarn install for $BASE_REV failed, see pwa-install-$1.log"
  (cd "$BASE_SRC" && VITE_BUILD_MARKER="$1" node_modules/.bin/vite build \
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

build_base base
REQ_LOG="$EV/pwa-requests.log"; : > "$REQ_LOG"
(cd "$REPO" && PWA_REQUEST_LOG="$REQ_LOG" exec node_modules/.bin/vite preview --config "$(dirname "$0")/../pwa/preview.config.mjs" \
  --outDir "$DIST" --port "$PORT" --strictPort >"$EV/pwa-preview.log" 2>&1) &
PREVIEW_PID=$!
for _ in $(seq 1 40); do curl -sf "$URL/" >/dev/null && break; sleep 0.25; done
curl -sf "$URL/" >/dev/null || die "preview did not come up on $PORT"
log "preview on $URL (pid $PREVIEW_PID)"
wait_js_p() { local i; for ((i = 0; i < ${2:-20} * 4; i++)); do [[ "$(abp eval "Boolean($1)" 2>/dev/null)" == true ]] && return 0; sleep 0.25; done; return 1; }
form() { wait_js_p '!!document.querySelector("input[name=identifier]")' 30 || die "sign-in form never showed"; }
open_app() { abp open "$URL/" >/dev/null; form; }
field() { js 'document.querySelector("input[name=identifier]")?.value'; }

log "== (a) rollout: $BASE_REV client, then this branch's build, one plain reload"
abp close >/dev/null 2>&1 || true
for _ in 1 2 3 4 5; do abp open "$URL/" >/dev/null 2>&1 && break; sleep 1; done
wait_js_p 'navigator.serviceWorker.getRegistration().then(r => !!r?.active)' 5 || true
sleep 1
open_app
wait_js_p '!!navigator.serviceWorker.controller' 20 || die "page never came under service worker control"
M0="$(marker)"; log "[base] marker $M0"
check "the older client is running" '[[ "$M0" == base ]]'
plant
build v1
sleep 2
open_app
for _ in $(seq 1 40); do [[ "$(marker)" == v1 ]] && break; sleep 0.5; done
M1="$(marker)"; log "[after one plain reload] marker $M1"
check "one plain reload reached this branch's build" '[[ "$M1" == v1 ]]'
shot pwa-01-rollout >/dev/null
wait_js_p '!!navigator.serviceWorker.controller' 20 || die "v1 page not controlled"

log "== (b) typed input: resume and the timer start no update"
plant
abp press Shift >/dev/null
abp fill 'input[name=identifier]' 'typed@example.com' >/dev/null
check "the field holds typed text" '[[ "$(field)" == typed@example.com ]]'
sleep 7 # the load-time registration and an in-flight tick finish before the count is taken
S0="$(sw_requests)"; log "sw.js requests so far: $S0"
build v2
sleep 12
hide; sleep 1; show; sleep 4
S1="$(sw_requests)"; log "sw.js requests after 16 s (3 timer ticks) and a resume: $S1"
check "no update check while text is typed ($S0 -> $S1)" '[[ "$S1" == "$S0" ]]'
check "no worker is waiting and none installed" '[[ "$(waiting)" == false ]]'
check "the page kept running (sentinel alive)" 'sentinel_alive'
check "the typed text is still there" '[[ "$(field)" == typed@example.com ]]'
check "still running v1" '[[ "$(marker)" == v1 ]]'
shot pwa-02-typed-held >/dev/null
log "== field emptied: a resume finds v2 and the page reloads into it"
abp fill 'input[name=identifier]' '' >/dev/null
hide; sleep 1; show
for _ in $(seq 1 40); do [[ "$(marker)" == v2 ]] && break; sleep 0.5; done
form
S2="$(sw_requests)"; log "sw.js requests after the resume: $S2"
check "the resume checked for an update ($S1 -> $S2)" '[[ "$S2" -gt "$S1" ]]'
check "the page reloaded (sentinel gone)" '! sentinel_alive'
check "now running v2" '[[ "$(marker)" == v2 ]]'
shot pwa-03-v2 >/dev/null

log "== (c) two tabs: tab B loads a release while tab A holds typed text (main does the same)"
plant
abp press Shift >/dev/null
abp fill 'input[name=identifier]' 'typed@example.com' >/dev/null
build v3
sleep 8
check "tab A kept its text and v2 while it held text" '[[ "$(field)" == typed@example.com && "$(marker)" == v2 ]] && sentinel_alive'
abp tab new "$URL/" >/dev/null 2>&1
form; sleep 8
log "[tab B] marker $(marker)"
abp tab t1 >/dev/null 2>&1; sleep 3
CA="value='$(field)' sentinel=$(js 'window.__sentinel === 1') marker=$(marker)"
log "[tab A after tab B loaded v3] $CA"
check "recorded: tab A was reloaded into v3 and lost its text (as on main)" '[[ "$(field)" == "" && "$(marker)" == v3 ]] && ! sentinel_alive'
shot pwa-04-two-tabs >/dev/null

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
