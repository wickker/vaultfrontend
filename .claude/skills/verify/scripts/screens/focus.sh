#!/usr/bin/env bash
# Walk every Tab stop of the main screens, dialogs and menus with real key presses and check
# that each one shows a focus indicator on screen.
#
#   screens/focus.sh <out-dir>
#
# Needs a fresh API database (reset.sh). It signs in as A,
# finishes setup and seeds two items and two records through the real screens.
#
# At each stop it takes two screenshots with the same element focused: `ring/` as the page
# draws it, and `none/` with the focused element's outline and box-shadow switched off by an
# injected style. If a parent with `overflow: hidden` clips the indicator, the two are
# pixel-identical and the stop fails. The `base0/` shot is the dashboard before the first
# Tab, for comparing a focused tile with the same tile unfocused.
#
# Locators are roles and accessible names, so run it on a branch that has them.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: focus.sh <out-dir>}"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
rm -rf "${OUT:?}/ring" "${OUT:?}/none" "${OUT:?}/base0"; mkdir -p "$OUT/ring" "$OUT/none" "$OUT/base0"
LOG="$OUT/focus.txt"; : > "$LOG"; : > "$OUT/stops.tsv"
log() { echo "$*" | tee -a "$LOG"; }
die() { log "FOCUS FAIL: $*"; exit 1; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
settle() {
  wait_dialogs "" 20 || die "a dialog stayed open"
  case "$(js location.pathname)" in
    /) wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard never loaded" ;;
    /items/*) wait_js "$JS_ITEM_READY" 20 || die "item page never loaded" ;;
  esac
}
text_present() { wait_text "$1" "${2:-15}" || die "text never showed: $1"; }
text_gone() { wait_gone "$1" "${2:-15}" || die "text never cleared: $1"; }
click_name() { click button "$1"; }
save() { click_name Save; }
# quiet: the page has stopped moving, so a shot sees the settled state.
quiet() { wait_js 'document.getAnimations().length === 0' 5 || true; frames; }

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
    ab press Tab >/dev/null; quiet
    info="$(js "$STOP_JS")"
    [[ "$(jq -r .tag <<<"$info")" == BODY ]] && break
    key="$(jq -r '[.tag, .name, .x, .y] | join("|")' <<<"$info")"
    [[ "$key" == "$first" ]] && break
    first="${first:-$key}"
    f="$screen-$(printf '%02d' "$i")"
    ab screenshot "$OUT/ring/$f.png" >/dev/null
    ab eval "$RING_OFF_JS" >/dev/null; frames
    ab screenshot "$OUT/none/$f.png" >/dev/null
    ab eval "$RING_ON_JS" >/dev/null
    printf '%s\t%s\n' "$f" "$info" >> "$OUT/stops.tsv"
    stops=$((stops + 1))
  done
  [[ "$i" -gt 1 ]] || die "no Tab stop on $screen"
  log "walked $screen: $((i - 1)) stops"
}
close_dialogs() { ab press Escape >/dev/null; frames; }

[[ "$(db "select count(*) from items")$(db "select count(*) from categories")" == 00 ]] || die "the API database is not fresh: run down.sh, then up.sh"
ab set viewport 390 844 >/dev/null
ab set media light reduced-motion >/dev/null

log "== sign in and seed"
"$S/signout.sh" >/dev/null
"$S/signin.sh" a >/dev/null || die "sign-in"
wait_js "$JS_DASHBOARD_READY" 60 || die "dashboard did not open"; settle
for name in Gmail Zoom; do
  click_name "Add item"; wait_dialogs "Add Item" 10 || die "Add Item did not open"
  fill_label Name "$name"
  save; text_present "$name"; text_gone "Add Item"; settle
done

log "== Add Item modal and its category menu"
click_name "Add item"; wait_dialogs "Add Item" 10 || die "Add Item did not open"
walk item-add 12
click_part button Category; wait_dialogs "Add Item|Category" 10 || die "category menu did not open"
walk item-category-menu 10
close_dialogs; close_dialogs; wait_dialogs "" 10 || die "Add Item did not close"

log "== dashboard"
ab mouse move 1 1 >/dev/null; ab find role heading click --name Vault >/dev/null
ab eval "$QUIET_JS" >/dev/null; ab mouse move 1 1 >/dev/null; quiet
ab screenshot "$OUT/base0/dashboard-00.png" >/dev/null
walk dashboard 30

log "== item page and records"
ab find role button click --name Gmail --exact >/dev/null
wait_js 'location.pathname.startsWith("/items/")' 10 || die "item page"; settle
for v in hunter2 hunter3; do
  click_name "Add record"; wait_dialogs "Add Record" 10 || die "Add Record did not open"
  fill_label Value "$v"
  save; text_gone "Add Record"; settle
done
ab find role heading click --name Gmail >/dev/null
walk item-page 30
click_name "Add record"; wait_dialogs "Add Record" 10 || die "Add Record did not open"
walk record-add 20
click_name "Type Password"; wait_dialogs "Add Record|Type" 10 || die "Type menu did not open"
walk record-type-menu 20
close_dialogs; wait_dialogs "Add Record" 10
click_name Generate; wait_dialogs "Add Record|Generate password" 10 || die "Generate menu did not open"
walk record-generate-menu 20
close_dialogs; close_dialogs; wait_dialogs "" 10 || die "Add Record did not close"
log "== record edit and delete confirm"
click_first button Password; wait_dialogs "Update Record" 10 || die "Update Record did not open"
walk record-edit 20
click_name "Delete Password"; wait_dialogs "Update Record|Are you sure?" 10 || die "delete confirm did not open"
walk record-delete-confirm 10
close_dialogs; close_dialogs; wait_dialogs "" 10 || die "Update Record did not close"
log "== toast"
click_first button "Copy Password"
text_present "Content copied"
ab press Shift >/dev/null
focus_button "Dismiss Success notification"; quiet
info="$(js "$STOP_JS")"
if [[ "$(jq -r .name <<<"$info")" == Dismiss* ]]; then
  ab mouse move 1 1 >/dev/null; ab eval "$QUIET_JS" >/dev/null
  ab screenshot "$OUT/ring/toast-01.png" >/dev/null
  ab eval "$RING_OFF_JS" >/dev/null; frames; ab screenshot "$OUT/none/toast-01.png" >/dev/null; ab eval "$RING_ON_JS" >/dev/null
  printf '%s\t%s\n' toast-01 "$info" >> "$OUT/stops.tsv"; stops=$((stops + 1)); log "walked toast: 1 stop"
else
  die "could not focus the toast's Dismiss button"
fi
text_gone "Content copied" 20
click_name Back; wait_js "$JS_DASHBOARD_READY" 20 || die "back to dashboard"

log "== categories"
click_name Profile; text_present Logout
click_part button Categories
wait_js "$JS_CATEGORIES_READY" 20 || die "categories"
ab find role heading click --name Categories >/dev/null
walk categories 12
click_name "Add category"; wait_dialogs "Add Category" 10 || die "Add Category did not open"
walk category-add 20
close_dialogs; wait_dialogs "" 10 || die "Add Category did not close"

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
