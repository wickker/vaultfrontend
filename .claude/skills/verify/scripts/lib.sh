set -euo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$LIB_DIR/../../../.." && pwd)"
STATE="$REPO/.verify/state"
EVIDENCE_ROOT="$REPO/.verify/evidence"

VAULT_REPO="$(cd "$REPO/../vault" && pwd)"
VAULT_SCRIPTS="$VAULT_REPO/.claude/skills/verify/scripts"

APP_PORT=5173
APP="http://localhost:${APP_PORT}"
API="http://localhost:9000"
AB_SESSION="vaultfe-verify"

# Clerk test emails (+clerk_test) skip real email; the dev instance accepts this fixed code.
CLERK_TEST_CODE=424242
VERIFY_THROWAWAY_MASTER_PASSWORD='lantern-orbit-velvet-quartz-7'
email_for() { echo "vault-verify-$1+clerk_test@example.com"; }

export AGENT_BROWSER_DEFAULT_TIMEOUT=5000
ab() { agent-browser --session "$AB_SESSION" "$@"; }

evidence_dir() {
  if [[ ! -f "$STATE/evidence_dir" ]]; then
    mkdir -p "$STATE"
    # <date>_<time>_<branch>_<label>, so a folder says which PR and feature it verified.
    local branch label
    branch="$(git -C "$REPO" branch --show-current 2>/dev/null | tr '/' '-')"
    label="${VERIFY_LABEL:-$(basename "$0" .sh)}"
    local d="$EVIDENCE_ROOT/$(date +%Y-%m-%d_%H%M)_${branch:-detached}_${label// /-}"
    mkdir -p "$d"; echo "$d" > "$STATE/evidence_dir"
  fi
  cat "$STATE/evidence_dir"
}

# wait_js <js-expression> [timeout_seconds]: block until the page expression is truthy.
# agent-browser polls it inside the page, so there is no fixed sleep and no round trip per poll.
wait_js() {
  local expr="$1" t="${2:-20}"
  # The daemon reads the timeout once, and a changed value restarts the browser, so it stays
  # constant (exported below) and a longer wait is a run of short ones.
  local n=$(((t + 4) / 5))
  while ((n-- > 0)); do
    ab wait --fn "!!($expr)" >/dev/null 2>&1 && return 0
  done
  echo "timed out after ${t}s waiting for: $expr" >&2; return 1
}

# Page expressions read the accessible name, role, text or state, never a class or the tree shape.
# Ready when the dashboard heading shows and Search and Add item are enabled (the first
# waits on the item list, the second on the categories, so the list and the + button are live).
JS_DASHBOARD_READY='location.pathname === "/" && document.querySelector("h1")?.innerText === "Vault" && ["Search", "Add item"].every((n) => { const b = document.querySelector(`button[aria-label="${n}"]`); return !!b && !b.disabled })'
JS_SIGNIN_FORM='!!document.querySelector("input[name=identifier]")'
js_signed_in_as() { echo "window.Clerk?.user?.primaryEmailAddress?.emailAddress === \"$(email_for "$1")\""; }
# The open dialogs and menus, outermost first, each by its accessible name, joined with "|".
JS_DIALOGS='[...document.querySelectorAll("[role=dialog]")].map((d) => d.getAttribute("aria-label") || document.getElementById(d.getAttribute("aria-labelledby"))?.innerText).join("|")'
JS_TOAST='document.querySelector("#modal-toasts")?.innerText.trim() ?? ""'
js_str() { jq -Rn --arg t "$1" '$t'; }

# The names of the rows on the page, read from the "Edit <name>" buttons every item tile and
# category row has: the dashboard's items, or /categories' categories, in screen order.
JS_EDIT_NAMES='[...document.querySelectorAll("button[aria-label^=\"Edit \"]")].map((b) => b.getAttribute("aria-label").slice(5)).join("|")'
# The categories page has loaded when its rows (at least the Default one) are there.
JS_CATEGORIES_READY='location.pathname === "/categories" && !!document.querySelector("button[aria-label^=\"Edit \"]")'
# The item page has loaded when its records, or its empty note, are there.
JS_ITEM_READY='location.pathname.startsWith("/items/") && (document.body.innerText.includes("No records yet!") || document.body.innerText.includes("Couldn\u0027t decrypt") || !!document.querySelector("button[aria-label^=\"Copy \"]"))'
# wait_names <names joined with |>: the rows on the page read exactly this, in this order.
wait_names() { wait_js "($JS_EDIT_NAMES) === $(js_str "$1")" "${2:-10}"; }
edit_names() { js "$JS_EDIT_NAMES"; }
# wait_edit_count <n> [seconds]: the page lists n rows.
wait_edit_count() { wait_js "document.querySelectorAll('button[aria-label^=\"Edit \"]').length === $1" "${2:-10}"; }

js() { ab eval "$1" | jq -r .; }
# wait_text <text> [seconds]: the text is on the page. wait_gone is the reverse.
wait_text() { wait_js "document.body.innerText.includes($(js_str "$1"))" "${2:-20}"; }
wait_gone() { wait_js "!document.body.innerText.includes($(js_str "$1"))" "${2:-20}"; }
# wait_path <pathname> [seconds]
wait_path() { wait_js "location.pathname === $(js_str "$1")" "${2:-20}"; }
# wait_dialogs <names joined with |, or empty for none> [seconds]: exactly these dialogs are open.
wait_dialogs() { wait_js "($JS_DIALOGS) === $(js_str "$1")" "${2:-10}"; }
# wait_toast_gone [seconds]: no toast is on screen (a toast covers the page for about 5 s).
wait_toast_gone() { wait_js "!($JS_TOAST)" "${1:-10}"; }
# dismiss_toasts: close an error toast with its Dismiss button instead of waiting out its 5 s.
dismiss_toasts() {
  has_control button "Dismiss Error notification" && click button "Dismiss Error notification"
  wait_toast_gone 8
}
# click <role> <name>: click the control with that role and exact accessible name.
click() { ab find role "$1" click --name "$2" --exact >/dev/null; }
# click_part <role> <name>: the same, matching a substring of the name.
click_part() { ab find role "$1" click --name "$2" >/dev/null; }
# has_control <role> <name>: the page lists a control with that role and exact accessible name
# (read from the accessibility tree, so it holds what a screen reader announces, value included).
has_control() { local tree; tree="$(ab snapshot -i)"; grep -qF -- "$1 \"$2\"" <<<"$tree"; }
# no_control <role> <name>: a snapshot came back and lists no such control. A failed or empty snapshot is not proof of absence.
no_control() { local tree; tree="$(ab snapshot -i)" && [[ -n "$tree" ]] || return 1; ! grep -qF -- "$1 \"$2\"" <<<"$tree"; }
# wait_control <role> <name> [seconds]
wait_control() { local i; for ((i = 0; i < ${3:-10} * 4; i++)); do has_control "$1" "$2" && return 0; sleep 0.25; done; echo "timed out waiting for $1 \"$2\"" >&2; return 1; }
# chip <chip name> <option name> [chip-exact] [option-exact]: open a filter or sort chip's menu,
# pick an option, and wait for the menu to close.
chip() {
  ab find role button click --name "$1" ${3:+--exact} >/dev/null
  wait_js 'document.querySelectorAll("[role=dialog]").length > 0' 10
  ab find role option click --name "$2" ${4:+--exact} >/dev/null
  wait_dialogs "" 10
}
# frames: let the page render two frames, so React has applied the state a key press or click set.
frames() { ab eval 'new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(() => r(true))))' >/dev/null; }
# JS_BYNAME defines byName(name): the first button whose accessible name is that, taken from
# aria-label, aria-labelledby or its text. Put it in front of an expression that reads the button.
JS_BYNAME='var nameOf = (e) => e.getAttribute("aria-label") || (e.getAttribute("aria-labelledby") ? e.getAttribute("aria-labelledby").split(" ").map((i) => document.getElementById(i)?.innerText.trim()).join(" ") : e.innerText.trim()); var byName = (n) => [...document.querySelectorAll("button")].find((b) => nameOf(b) === n);'
# focus_button <name> / focus_label <label>: put keyboard focus on a control, as a Tab would.
# agent-browser's find has no focus action.
focus_button() { js "$JS_BYNAME byName($(js_str "$1"))?.focus() ?? false" >/dev/null; }
focus_label() { js "(() => { const l = $(js_str "$1"); const e = [...document.querySelectorAll(\"label\")].find((x) => x.innerText.trim() === l)?.control ?? document.querySelector(\"[aria-label=\" + JSON.stringify(l) + \"]\"); e?.focus(); return !!e })()" >/dev/null; }
# click_first / click_last <role> <name>: when several controls share a name, as two records both
# named Password, or a modal's Cancel and the delete confirm's, click the first or last one in the
# tree. The last is the newest dialog's, because dialogs are portalled to the end of the page.
click_nth() {
  local pick="$1" ref; shift
  ref="$(ab snapshot -i | grep -F -- "$1 \"$2\"" | "$pick" -1 | grep -o 'ref=e[0-9]*' | cut -d= -f2)"
  [[ -n "$ref" ]] || { echo "no $1 \"$2\" on the page" >&2; return 1; }
  ab click "@$ref" >/dev/null
}
click_first() { click_nth head "$@"; }
click_last() { click_nth tail "$@"; }
# fill_label <label> <text>: type into the field with that label.
fill_label() { ab find label "$1" fill "$2" --exact >/dev/null; }

body_text() { ab eval 'document.body.innerText' | jq -r .; }

# vite_start <log-name> [VAR=value ...]: start vite on 5173 with the extra variables as process
# env (they beat .env.local, which stays untouched), and wait until it serves the app.
# With VERIFY_BUILD=1 it builds the app and serves that build, which is what users run. The dev
# server can hide a bug: StrictMode mounts twice there, which re-registers form fields.
# `--mode verify` keeps .env.production, and so the production API, out of the build.
# Run through node_modules/.bin/vite, not yarn, so the recorded pid is the listener.
vite_start() {
  local log="$(evidence_dir)/$1" serves='/@vite/client' args=() ; shift
  if [[ "${VERIFY_BUILD:-}" == 1 ]]; then
    serves='/assets/index-' args=(preview --outDir "$STATE/dist")
    ( cd "$REPO"; env ${1+"$@"} node_modules/.bin/vite build --mode verify --outDir "$STATE/dist" --emptyOutDir --bypass-lock ) > "$log.build" 2>&1 \
      || { echo "vite build failed; see $log.build" >&2; return 1; }
    grep -rqF "$API" "$STATE/dist/assets" || { echo "refusing: the build does not point at $API" >&2; return 1; }
  fi
  ( cd "$REPO"; env ${1+"$@"} nohup node_modules/.bin/vite ${args[@]+"${args[@]}"} --port "$APP_PORT" --strictPort > "$log" 2>&1 & echo $! > "$STATE/vite.pid" )
  local i
  for ((i = 0; i < 120; i++)); do curl -sf "$APP/" >/dev/null && break; sleep 0.25; done
  curl -sf "$APP/" | grep -q "$serves" || { echo "vite did not come up; see $log" >&2; return 1; }
}
# served_env <VITE_NAME>: the value the served app was started or built with.
served_env() {
  local src; src="$(curl -s "$APP/" | grep -o '/assets/index-[^"]*\.js' | head -1 || true)"
  curl -s "$APP${src:-/src/configs/index.ts}" | grep -oE "$1\"?: *[\"\`][^\"\`]*" | head -1 | sed 's/.*["`]//'
}
vite_stop() {
  local pid; pid="$(cat "$STATE/vite.pid" 2>/dev/null)" || return 0
  kill "$pid" 2>/dev/null || true
  local i; for ((i = 0; i < 40; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
}
# browser_fresh: a new agent-browser session on the sign-in page, with reduced motion on, so no
# Clerk cookie or service worker survives and no animation has to finish before a click.
browser_fresh() {
  ab close >/dev/null 2>&1 || true
  # Right after close the session daemon can still be exiting and drop the next command.
  local i; for i in 1 2 3 4 5; do ab open "$APP/" >/dev/null 2>&1 && break; sleep 1; done
  ab set viewport 390 844 >/dev/null
  ab set media light reduced-motion >/dev/null
  wait_js "$JS_SIGNIN_FORM" 30
}

# One evidence folder holds a whole run, so a shot is named for the script that took it.
shot() { local f; f="$(evidence_dir)/$(basename "$0" .sh)-$1.png"; ab screenshot "$f" >/dev/null && echo "$f"; }

# Vault's scripts read their own REPO from BASH_SOURCE, so run them as separate processes.
vault() { "$VAULT_SCRIPTS/$1" "${@:2}"; }

# net_fail_start <METHOD> <api path> <log-file>: every such request from the app tab now fails
# with a refused connection, and nothing else changes. The API keeps running, so a session
# sharing port 9000 never sees it go down. See cdp/fail-requests.mjs for why `ab network route`
# is not used. net_fail_stop lifts it. The log lists each request on that path as `fail` or `pass`.
# With a fourth argument, in ms, the requests are held that long instead of failed.
net_fail_start() {
  local port; port="$(ab get cdp-url | sed 's#.*:\([0-9]*\)/devtools.*#\1#')"
  node "$LIB_DIR/cdp/fail-requests.mjs" "$port" "$1" "$2" "$3" ${4:+"$4"} >> "$3.err" 2>&1 &
  echo $! > "$STATE/netfail.pid"
  local i; for ((i = 0; i < 40; i++)); do grep -qx ready "$3" 2>/dev/null && return 0; sleep 0.1; done
  echo "request interception did not start; see $3.err" >&2; return 1
}
net_fail_stop() {
  local pid; pid="$(cat "$STATE/netfail.pid" 2>/dev/null)" || return 0
  kill "$pid" 2>/dev/null || true
  local i; for ((i = 0; i < 20; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  rm -f "$STATE/netfail.pid"
}

# --- Journey helpers: auth.sh and smoke.sh share these. A journey calls `begin <name>` first and
# `finish` last, so its checks print as `  ok: ...` or `  FAIL: ...` and the exit code is 1 on any FAIL.
begin() { EV="$(evidence_dir)"; OUT="$EV/$1.txt"; : > "$OUT"; fail=0; }
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
finish() { log "== result: $([[ $fail == 0 ]] && echo PASS || echo FAIL)"; exit "$fail"; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
h1() { js 'document.querySelector("h1")?.innerText'; }
alerts() { js '[...document.querySelectorAll("[role=alert]")].map(e => e.innerText).join("|")'; }
status_text() { js '[...document.querySelectorAll("[role=status]:not(#modal-toasts)")].map(e => e.innerText).join("|")'; }
buttons() { js '[...document.querySelectorAll("button")].map(b => (b.innerText || b.getAttribute("aria-label")) + (b.disabled ? "!" : "")).join("|")'; }

# A negative check passes only when the thing it reads came back. A failed or empty read is not proof of absence,
# so no_text, no_line and net_count fail on a tool error, as no_control does.
# has_text <text> / no_text <text>: the page text holds / lacks that text. no_line <text>: no line of it is exactly that.
has_text() { local t; t="$(body_text)" && grep -qF -- "$1" <<<"$t"; }
no_text() { local t; t="$(body_text)" && [[ -n "$t" ]] || return 1; ! grep -qF -- "$1" <<<"$t"; }
no_line() { local t; t="$(body_text)" && [[ -n "$t" ]] || return 1; ! grep -qxF -- "$1" <<<"$t"; }
# net_lines <args of ab network requests>: the matching request lines. "No requests captured" is a real answer (nothing
# matched); an error from agent-browser or an empty reply is not.
net_lines() { local out; out="$(ab network requests "$@")" || return 1; [[ -n "$out" ]] || return 1; grep -v '^No requests captured' <<<"$out" || true; }
# net_count <args>: how many requests match, or a failure when the list could not be read.
net_count() { local l; l="$(net_lines "$@")" || return 1; if [[ -z "$l" ]]; then echo 0; else grep -c . <<<"$l"; fi; }

# JS_STORAGE reads everything a page could keep: local and session storage, cookies, the URL and every IndexedDB store.
JS_STORAGE='(async () => {
  const out = { localStorage: { ...localStorage }, sessionStorage: { ...sessionStorage }, cookie: document.cookie, url: location.href, indexedDB: [] }
  for (const { name } of await indexedDB.databases()) {
    const db = await new Promise((res, rej) => { const r = indexedDB.open(name); r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error) })
    const stores = {}
    for (const s of db.objectStoreNames) {
      const st = db.transaction(s, "readonly").objectStore(s)
      const get = (m) => new Promise((res) => { const r = st[m](); r.onsuccess = () => res(r.result) })
      stores[s] = { keys: await get("getAllKeys"), values: await get("getAll") }
    }
    db.close()
    out.indexedDB.push({ name, stores })
  }
  return JSON.stringify(out)
})()'
# dump_storage <file>: write the page's storage as JSON; fails when nothing readable came back.
dump_storage() { ab eval "$JS_STORAGE" | jq -r . > "$1" && jq -e '.localStorage' "$1" >/dev/null; }

# har_entries <har>: the number of requests in a HAR, so a needle search over an empty or missing file cannot pass.
har_entries() { jq '.log.entries | length' "$1" 2>/dev/null || echo 0; }
