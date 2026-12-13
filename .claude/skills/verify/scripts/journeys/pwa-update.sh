#!/usr/bin/env bash
# An installed PWA picks up new releases (registerType autoUpdate, as on main). Builds v1, v2 and v3
# with VITE_BUILD_MARKER side by side, in parallel (VITE_UPDATE_CHECK_SECONDS=2 is a test-only value,
# passed as process env, never written to a file), and publishes each into one served dir when the
# check needs a new release. The older client is built once from c0eff9f and cached under
# .verify/cache. `vite preview` serves the dir on a free port (not 5173) through
# pwa/preview.config.mjs, which logs each request, and checks:
#  (a) rollout: a client built from c0eff9f, from before the explicit registerSW call, reaches this
#      branch's build on one plain reload;
#  (b) typed input: with text in the email field, a resume and the timer start no update (no sw.js
#      request, page and text untouched); once it is empty a resume picks up the next build;
#  (c) two tabs: a tab that loads a release reloads the other tab, typed text included. That is
#      main's behavior and is recorded, not blocked.
# Needs no API and no sign-in, so it does not use up.sh or its port. It keeps its own state dir
# (.verify/state-pwa) and browser session, so it runs beside a running up.sh stack and neither
# one touches the other's evidence folder or state.
# The browser cannot really hide in this harness, so "hide" and "show" override
# document.visibilityState and dispatch visibilitychange, which is the event the app listens to.
source "$(dirname "$0")/../lib.sh"
STATE="$REPO/.verify/state-pwa"; mkdir -p "$STATE"; export VERIFY_LABEL=pwa-update
EV="$(evidence_dir)"; OUT="$EV/pwa-update.txt"; : > "$OUT"
PWA_SESSION=vaultfe-pwa
abp() { agent-browser --session "$PWA_SESSION" "$@"; }
shot() { abp screenshot "$EV/$1.png" >/dev/null && echo "$EV/$1.png"; }
WORK="$(mktemp -d)"; DIST="$WORK/dist"; mkdir -p "$DIST"
BASE_REV=c0eff9f
BASE_CACHE="$REPO/.verify/cache/pwa-base-$BASE_REV"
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
  rm -rf "$WORK" "$STATE"
}
trap cleanup EXIT
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }

# Every build is deterministic apart from its marker, so v1, v2 and v3 are built up front and
# in parallel, and `publish` copies one into the served dir when the check needs a new release.
build_all() {
  log "== build v1, v2 and v3 in parallel"
  local v pids=()
  for v in v1 v2 v3; do
    (cd "$REPO" && VITE_BUILD_MARKER="$v" VITE_UPDATE_CHECK_SECONDS=2 node_modules/.bin/vite build \
      --mode pwa-verify --outDir "$WORK/dist-$v" --emptyOutDir >"$EV/pwa-build-$v.log" 2>&1) & pids+=($!)
  done
  local pid; for pid in "${pids[@]}"; do wait "$pid" || die "a build failed, see pwa-build-*.log"; done
}
# No --delete: like a CDN, a release leaves the previous release's hashed files in place, so a page still running one can read its entry script.
publish() { rsync -rl "$WORK/dist-$1/" "$DIST/"; log "published $1"; }
# An older client: c0eff9f's source, installed from its own yarn.lock (it still imports packages
# this branch removed), built once and kept in .verify/cache.
build_base() {
  if [[ -f "$BASE_CACHE/index.html" ]]; then log "== older client $BASE_REV from the cache"; rsync -rl --delete "$BASE_CACHE/" "$DIST/"; return; fi
  log "== build $BASE_REV as base (an older client), cold cache"
  local src; src="$(mktemp -d)"
  git -C "$REPO" archive "$BASE_REV" | tar -x -C "$src" || die "git archive $BASE_REV failed"
  (cd "$src" && yarn install --frozen-lockfile --prefer-offline --ignore-scripts >"$EV/pwa-install-base.log" 2>&1) \
    || die "yarn install for $BASE_REV failed, see pwa-install-base.log"
  (cd "$src" && VITE_BUILD_MARKER=base node_modules/.bin/vite build \
    --mode pwa-verify --outDir "$DIST" --emptyOutDir >"$EV/pwa-build-base.log" 2>&1) || die "build base failed, see pwa-build-base.log"
  mkdir -p "$BASE_CACHE" && rsync -rl --delete "$DIST/" "$BASE_CACHE/"; rm -rf "$src"
}
# The marker of the build the page is running: read from the entry script it loaded.
marker() { js 'fetch(document.querySelector("script[type=module][src]").src).then(r => r.text()).then(t => (t.match(/VITE_BUILD_MARKER:"([^"]*)"/) || [])[1])'; }
entry() { js 'document.querySelector("script[type=module][src]").getAttribute("src")'; }
waiting() { js 'navigator.serviceWorker.getRegistration().then(r => !!r?.waiting)'; }
sw_requests() { grep -c 'GET /sw.js' "$REQ_LOG" || true; }
hide() { abp eval 'Object.defineProperty(document, "visibilityState", { configurable: true, get: () => "hidden" }); document.dispatchEvent(new Event("visibilitychange"))' >/dev/null; }
show() { abp eval 'delete document.visibilityState; document.dispatchEvent(new Event("visibilitychange"))' >/dev/null; }
frames_p() { abp eval 'new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(() => r(true))))' >/dev/null; }
sentinel_alive() { [[ "$(js 'window.__sentinel === 1')" == true ]]; }
plant() { abp eval 'window.__sentinel = 1' >/dev/null; }

build_base
build_all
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
wait_js_p 'navigator.serviceWorker.getRegistration().then(r => !!r?.active)' 10 || true
open_app
wait_js_p '!!navigator.serviceWorker.controller' 20 || die "page never came under service worker control"
M0="$(marker)"; log "[base] marker $M0"
check "the older client is running" '[[ "$M0" == base ]]'
plant
publish v1
open_app
for _ in $(seq 1 80); do [[ "$(marker)" == v1 ]] && break; sleep 0.25; done
M1="$(marker)"; log "[after one plain reload] marker $M1"
check "one plain reload reached this branch's build" '[[ "$M1" == v1 ]]'
shot pwa-01-rollout >/dev/null
wait_js_p '!!navigator.serviceWorker.controller' 20 || die "v1 page not controlled"

log "== (b) typed input: resume and the timer start no update"
plant
abp press Shift >/dev/null
abp fill 'input[name=identifier]' 'typed@example.com' >/dev/null
check "the field holds typed text" '[[ "$(field)" == typed@example.com ]]'
# The load-time registration and an in-flight tick finish before the count is taken: it is stable.
sw_stable() { local s0 s; s0="$(sw_requests)"; for _ in $(seq 1 20); do sleep 1.5; s="$(sw_requests)"; [[ "$s" == "$s0" ]] && break; s0="$s"; done; echo "$s0"; }
S0="$(sw_stable)"
log "sw.js requests so far: $S0"
publish v2
# Proving an update check does NOT happen takes real time: 3 timer ticks (2 s each), a resume, then a margin.
sleep 6.5
hide; frames_p; show; sleep 2
S1="$(sw_requests)"; log "sw.js requests after 8.5 s (3 timer ticks) and a resume: $S1"
check "no update check while text is typed ($S0 -> $S1)" '[[ "$S1" == "$S0" ]]'
check "no worker is waiting and none installed" '[[ "$(waiting)" == false ]]'
check "the page kept running (sentinel alive)" 'sentinel_alive'
check "the typed text is still there" '[[ "$(field)" == typed@example.com ]]'
check "still running v1" '[[ "$(marker)" == v1 ]]'
shot pwa-02-typed-held >/dev/null
log "== field emptied: a resume finds v2 and the page reloads into it"
abp fill 'input[name=identifier]' '' >/dev/null
hide; frames_p; show
for _ in $(seq 1 80); do [[ "$(marker)" == v2 ]] && break; sleep 0.25; done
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
sw_stable >/dev/null
publish v3
sleep 6.5 # three timer ticks pass while tab A holds text
check "tab A kept its text and v2 while it held text" '[[ "$(field)" == typed@example.com && "$(marker)" == v2 ]] && sentinel_alive'
abp tab new "$URL/" >/dev/null 2>&1
form
log "[tab B] marker $(marker)"
abp tab t1 >/dev/null 2>&1
for _ in $(seq 1 60); do [[ "$(field)" == "" && "$(marker)" == v3 ]] && break; sleep 0.25; done
CA="value='$(field)' sentinel=$(js 'window.__sentinel === 1') marker=$(marker)"
log "[tab A after tab B loaded v3] $CA"
check "recorded: tab A was reloaded into v3 and lost its text (as on main)" '[[ "$(field)" == "" && "$(marker)" == v3 ]] && ! sentinel_alive'
shot pwa-04-two-tabs >/dev/null

log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"
exit $fail
