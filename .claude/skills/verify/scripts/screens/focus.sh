#!/usr/bin/env bash
# Walk every Tab stop of the main screens, dialogs and menus with real key presses and check
# that each one shows a focus indicator on screen.
#
#   screens/focus.sh <out-dir>
#
# Needs a fresh API database (down.sh, then up.sh with vault-owned=yes). It signs in as A,
# finishes setup and seeds two items and two records through the real screens.
#
# At each stop it takes two screenshots with the same element focused: `ring/` as the page
# draws it, and `none/` with the focused element's outline and box-shadow switched off by an
# injected style. If a parent with `overflow: hidden` clips the indicator, the two are
# pixel-identical and the stop fails. The `base0/` shot is the dashboard before the first
# Tab, for comparing a focused tile with the same tile unfocused.
#
# Locators are accessible names, so run it on a branch that has them.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
OUT="${1:?usage: focus.sh <out-dir>}"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
rm -rf "${OUT:?}/ring" "${OUT:?}/none" "${OUT:?}/base0"; mkdir -p "$OUT/ring" "$OUT/none" "$OUT/base0"
LOG="$OUT/focus.txt"; : > "$LOG"; : > "$OUT/stops.tsv"
log() { echo "$*" | tee -a "$LOG"; }
die() { log "FOCUS FAIL: $*"; exit 1; }
js() { ab eval "$1" | jq -r .; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
settle() { wait_js '!document.querySelector(".animate-spin")' 20 || die "spinner never cleared"; }
text_present() { wait_js "document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-15}" || die "text never showed: $1"; }
text_gone() { wait_js "!document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-15}" || die "text never cleared: $1"; }
click_name() { ab find role button click --name "$1" --exact >/dev/null; }
save() { sleep 0.5; click_name Save; }

QUIET_JS='(() => {
  if (!document.getElementById("capture-style")) {
    const s = document.createElement("style"); s.id = "capture-style";
    s.textContent = "*,*::before,*::after{caret-color:transparent!important;animation:none!important;transition:none!important}";
    document.head.append(s);
  }
  return true;
})()'
RING_OFF_JS='(() => {
  const s = document.createElement("style"); s.id = "ring-off";
  s.textContent = ":focus-visible,:focus-visible::before,:focus-visible::after,:focus-visible~*{outline:none!important;box-shadow:none!important}";
  document.head.append(s); return true;
})()'
RING_ON_JS='(() => { document.getElementById("ring-off")?.remove(); return true; })()'
STOP_JS='(() => {
  const e = document.activeElement, r = e.getBoundingClientRect();
  const name = e.getAttribute("aria-label") || e.labels?.[0]?.innerText || e.innerText?.trim().slice(0, 30) || "";
  return JSON.stringify({ tag: e.tagName, name, fv: e.matches(":focus-visible"), x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.width), h: Math.round(r.height) });
})()'

fails=0; stops=0
# walk <screen> <max-stops>: press Tab until the focus cycle repeats, and shoot each stop.
walk() {
  local screen="$1" max="${2:-30}" i first="" info key f
  ab eval "$QUIET_JS" >/dev/null; ab mouse move 1 1 >/dev/null
  for ((i = 1; i <= max; i++)); do
    ab press Tab >/dev/null; sleep 0.35
    info="$(js "$STOP_JS")"
    [[ "$(jq -r .tag <<<"$info")" == BODY ]] && break
    key="$(jq -r '[.tag, .name, .x, .y] | join("|")' <<<"$info")"
    [[ "$key" == "$first" ]] && break
    first="${first:-$key}"
    f="$screen-$(printf '%02d' "$i")"
    ab screenshot "$OUT/ring/$f.png" >/dev/null
    ab eval "$RING_OFF_JS" >/dev/null; sleep 0.2
    ab screenshot "$OUT/none/$f.png" >/dev/null
    ab eval "$RING_ON_JS" >/dev/null
    printf '%s\t%s\n' "$f" "$info" >> "$OUT/stops.tsv"
    stops=$((stops + 1))
  done
  [[ "$i" -gt 1 ]] || die "no Tab stop on $screen"
  log "walked $screen: $((i - 1)) stops"
}
close_dialogs() { ab press Escape >/dev/null; sleep 0.5; }

[[ "$(db "select count(*) from items")$(db "select count(*) from categories")" == 00 ]] || die "the API database is not fresh: run down.sh, then up.sh"
ab set viewport 390 844 >/dev/null
ab set media light reduced-motion >/dev/null

log "== sign in and seed"
"$S/signout.sh" >/dev/null
"$S/signin.sh" a >/dev/null || die "sign-in"
wait_js "$JS_DASHBOARD_READY" 60 || die "dashboard did not open"; settle
for name in Gmail Zoom; do
  click_name "Add item"; text_present "Add Item"; sleep 0.6
  ab fill 'form input' "$name" >/dev/null
  save; text_present "$name"; text_gone "Add Item"; settle
done

log "== Add Item modal and its category menu"
click_name "Add item"; text_present "Add Item"; sleep 0.6
walk item-add 12
ab click 'form button' >/dev/null; sleep 0.8
walk item-category-menu 10
close_dialogs; close_dialogs; text_gone "Add Item"

log "== dashboard"
ab mouse move 1 1 >/dev/null; ab click 'h1' >/dev/null
ab eval "$QUIET_JS" >/dev/null; ab mouse move 1 1 >/dev/null; sleep 0.8
ab screenshot "$OUT/base0/dashboard-00.png" >/dev/null
walk dashboard 30

log "== item page and records"
ab find role button click --name Gmail --exact >/dev/null
wait_js 'location.pathname.startsWith("/items/")' 10 || die "item page"; settle
for v in hunter2 hunter3; do
  click_name "Add record"; text_present "Add Record"; sleep 0.6
  ab fill 'form input' "$v" >/dev/null
  save; text_gone "Add Record"; settle
done
ab click 'h1' >/dev/null
walk item-page 30
click_name "Add record"; text_present "Add Record"; sleep 0.6
walk record-add 20
ab click 'form button' >/dev/null; sleep 0.8
walk record-type-menu 20
close_dialogs
ab find role button click --name Generate --exact >/dev/null; sleep 0.8
walk record-generate-menu 20
close_dialogs; close_dialogs; text_gone "Add Record"
log "== record edit and delete confirm"
ab click 'div.scrollbar > div:nth-child(1)' >/dev/null; text_present "Update Record"; sleep 0.6
walk record-edit 20
ab click 'button:has(> svg.text-app-danger)' >/dev/null; text_present "Are you sure?"; sleep 0.6
walk record-delete-confirm 10
close_dialogs; close_dialogs; text_gone "Update Record"
log "== toast"
ab find role button click --name 'Copy Password' >/dev/null 2>&1 || ab click 'div.scrollbar > div:nth-child(1) div.gap-x-3 button:last-child' >/dev/null
text_present "Content copied"
ab press Shift >/dev/null
ab eval 'document.querySelector("#modal-toasts button")?.focus()' >/dev/null; sleep 0.3
info="$(js "$STOP_JS")"
if [[ "$(jq -r .name <<<"$info")" == Dismiss* ]]; then
  ab mouse move 1 1 >/dev/null; ab eval "$QUIET_JS" >/dev/null
  ab screenshot "$OUT/ring/toast-01.png" >/dev/null
  ab eval "$RING_OFF_JS" >/dev/null; sleep 0.2; ab screenshot "$OUT/none/toast-01.png" >/dev/null; ab eval "$RING_ON_JS" >/dev/null
  printf '%s\t%s\n' toast-01 "$info" >> "$OUT/stops.tsv"; stops=$((stops + 1)); log "walked toast: 1 stop"
else
  die "could not focus the toast's Dismiss button"
fi
text_gone "Content copied" 20
ab click 'button.rounded-full' >/dev/null; wait_js "$JS_DASHBOARD_READY" 20 || die "back to dashboard"

log "== categories"
ab find role button click --name Profile --exact >/dev/null; text_present Logout
ab find role button click --name Categories >/dev/null
wait_js 'location.pathname === "/categories" && !document.querySelector(".animate-spin")' 20 || die "categories"
ab click 'h1' >/dev/null
walk categories 12
click_name "Add category"; text_present "Add Category"; sleep 0.6
walk category-add 20
close_dialogs; text_gone "Add Category"

log "== the Tab-stop results"
# A stop passes when the page draws something at it: the two shots must differ.
node "$S/screens/pngdiff.mjs" "$OUT/none" "$OUT/ring" "$OUT/diff" > "$OUT/focus-diff.txt" || true
while IFS=$'\t' read -r f info; do
  line="$(grep -F " $f.png" "$OUT/focus-diff.txt" | head -1)"
  label="$(jq -r '[.tag, .name, "fv=" + (.fv | tostring)] | join(" ")' <<<"$info")"
  if [[ "$line" == DIFF* ]]; then log "  ok:   $f  $label  ${line#*: }"
  else log "  FAIL: $f  $label  indicator not visible (${line%% *})"; fails=$((fails + 1)); fi
  [[ "$(jq -r .fv <<<"$info")" == true ]] || { log "  FAIL: $f was not :focus-visible"; fails=$((fails + 1)); }
done < "$OUT/stops.tsv"
log "$stops Tab stops, $fails failed"
ab press Escape >/dev/null || true
[[ "$fails" == 0 ]]
