#!/usr/bin/env bash
# Capture a fixed set of screenshots of every screen and state the app can reach, at
# 390x844 with reduced motion and a fixed seed, for a pixel diff against another branch.
#
#   screens/capture.sh <out-dir>
#
# Each shot also saves the page's interactive accessibility tree (`snapshot -i`) as
# <shot>.snap.txt, and the run ends by listing every button, link, input or option in them
# that has no accessible name. The run still exits 0 when there are some: read names.txt.
#
# Needs a fresh API database (reset.sh). It signs in as A,
# finishes setup and seeds two categories, three items and four records through the real
# screens, so the same names show on every run. Then pngdiff.mjs <base-dir> <new-dir> diffs
# two capture folders.
#
# Volatile pixels are pinned before each shot: the recovery key, dates, the generated
# password, the avatar colour, the caret and CSS animations. Everything else is the app's.
# Locators are roles and accessible names (PR 9 gave every control one), so it needs a base at
# PR 9 or later. The only page JS reads a role, a name or text, or pins a volatile pixel.
source "$(dirname "$0")/../lib.sh"
S="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: capture.sh <out-dir>}"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"; rm -f "${OUT:?}"/*.png "${OUT:?}"/*.snap.txt
LOG="$OUT/capture.txt"; : > "$LOG"
n=0
log() { echo "$*" | tee -a "$LOG"; }
die() { log "CAPTURE FAIL: $*"; exit 1; }
js() { ab eval "$1" | jq -r .; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }

FILL_JS='(() => {
  if (!document.getElementById("capture-style")) {
    const s = document.createElement("style"); s.id = "capture-style";
    s.textContent = "*,*::before,*::after{caret-color:transparent!important;animation:none!important;transition:none!important}";
    document.head.append(s);
  }
  const re = /\b\d{1,2} (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) \d{4}\b/g;
  const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  for (let t; (t = w.nextNode()); ) if (re.test(t.nodeValue)) { re.lastIndex = 0; t.nodeValue = t.nodeValue.replace(re, "1 Jan 2026"); }
  const k = document.querySelector("[data-testid=recovery-key]");
  if (k) k.textContent = k.textContent.replace(/[A-Z0-9]/g, "X");
  if (location.pathname === "/profile")
    document.querySelectorAll("[style*=background-color]").forEach((d) => { if (/^[A-Z]$/.test(d.innerText.trim())) d.style.backgroundColor = "rgb(230, 230, 240)"; });
  const g = document.querySelector("input[aria-label=\"Generated password\"]");
  if (g && /^.{10}$/.test(g.value) && !g.dataset.pinned) {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(g, "Abcdef1!xy");
    g.dispatchEvent(new Event("input", { bubbles: true })); g.dataset.pinned = "1";
  }
  return true;
})()'

# settle: nothing is loading on the page the script is on.
settle() {
  wait_dialogs "" 20 || die "a dialog stayed open"
  case "$(js location.pathname)" in
    /) wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard never loaded" ;;
    /categories) wait_js "$JS_CATEGORIES_READY" 20 || die "categories never loaded" ;;
    /items/*) wait_js "$JS_ITEM_READY" 20 || die "item page never loaded" ;;
  esac
}
shot() {
  n=$((n + 1)); local f; f="$(printf '%02d-%s' "$n" "$1")"
  ab eval "$FILL_JS" >/dev/null; ab mouse move 1 1 >/dev/null
  wait_js 'document.getAnimations().length === 0' 5 || true; frames
  ab screenshot "$OUT/$f.png" >/dev/null; log "shot $f"
  ab snapshot -i > "$OUT/$f.snap.txt"
}
text_present() { wait_text "$1" "${2:-15}" || die "text never showed: $1"; }
text_gone() { wait_gone "$1" "${2:-15}" || die "text never cleared: $1"; }
dialogs_are() { wait_dialogs "$1" 10 || die "dialogs never read '$1' (now '$(js "$JS_DIALOGS")')"; }
go_home() { click button Home; wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard did not open"; }
go_profile() { click button Profile; text_present Logout; }
save() { click button Save; }
# Cancel in a modal. The delete confirm has its own Cancel, which is the newest in the tree.
cancel_modal() { click button Cancel; wait_dialogs "" 10 || die "the modal did not close"; }
cancel_confirm() { click_last button Cancel; }
go_profile_categories() { # from /profile
  click_part button Categories
  wait_js "$JS_CATEGORIES_READY" 20 || die "categories"
}
open_modal() { # open_modal <button name> <dialog name>: click a button and wait for its dialog
  click button "$1"; dialogs_are "$2"
}
pick_option() { # in a Select or FilterChip menu: click the option named $1, then wait for the dialogs in $2
  click option "$1"; wait_dialogs "$2" 10 || die "the menu did not close (dialogs now '$(js "$JS_DIALOGS")')"
}

[[ "$(db "select count(*) from items")$(db "select count(*) from categories")" == 00 ]] || die "the API database is not fresh: run reset.sh"
ab set viewport 390 844 >/dev/null
ab set media light reduced-motion >/dev/null

log "== setup screens"
"$S/signout.sh" >/dev/null
"$S/signin.sh" a --no-setup >/dev/null || die "sign-in"
wait_js 'location.pathname === "/setup"' 20 || die "not on /setup"
shot setup-1-empty
ab find label "Master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
ab find label "Confirm master password" fill "mismatch-mismatch-mismatch" --exact >/dev/null
shot setup-1-mismatch
ab find label "Confirm master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
shot setup-1-filled
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Continue" && !b.disabled)' 10
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20
KEY="$(js 'document.querySelector("[data-testid=recovery-key]").innerText')"
shot setup-2-key
ab find label "I've saved my recovery key" check --exact >/dev/null
shot setup-2-saved
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Confirm your recovery key"' 10
shot setup-3-empty
ab find label "Recovery key" fill "WRONG-WRONG" --exact >/dev/null
ab find role button click --name "Finish setup" --exact >/dev/null
text_present "That doesn't match"
shot setup-3-mismatch
ab find label "Recovery key" fill "$KEY" --exact >/dev/null
ab find role button click --name "Finish setup" --exact >/dev/null
wait_js "$JS_DASHBOARD_READY" 60 || die "dashboard did not open after setup"
settle
shot dashboard-empty

log "== profile, categories and the category modal"
go_profile; shot profile
go_profile_categories
shot categories-default
open_modal "Add category" "Add Category"
shot category-add-empty
save; wait_js '!!document.querySelector("[aria-invalid=true]")' 5 || die "no validation error showed"
shot category-add-error
fill_label Name "Banking"
click button Red
shot category-add-filled
save; text_present Banking; text_gone "Add Category"; settle
# The API lists categories ORDER BY their sealed name, which is random per run, and an edit
# updates the app's cached list in place without moving the row. So read the real order from
# the database, re-save the two rows in turn (each save is a new random seal, and re-saving
# Banking alone never helps when Default's seal is near the bottom) until Banking sorts
# first, then leave /categories and open it again so the screen shows what the API now returns.
banking_first() { [[ "$(db "select (select id from categories order by name limit 1) = (select max(id) from categories)")" == t ]]; }
resaves=0
for i in $(seq 1 40); do
  banking_first && break
  resaves=$i
  who=Banking; [[ $((i % 2)) == 0 ]] && who=Default
  open_modal "Edit $who" "Update Category"
  save; wait_dialogs "" 20 || die "Update Category stayed open"; settle
done
banking_first || die "the database never sorted Banking before Default"
log "categories sort Banking first after $resaves re-saves"
click button Back; wait_path /profile 10 || die "back to profile"
go_profile_categories
wait_names "Banking|Default" 15 || die "categories list reads $(edit_names), not Banking|Default"
shot categories-two
open_modal "Edit Banking" "Update Category"
shot category-edit
open_modal "Delete Banking" "Update Category|Are you sure?"
shot category-delete-confirm
cancel_confirm; dialogs_are "Update Category"
cancel_modal
click button Back; wait_path /profile 10 || die "back to profile"

log "== item modal and the dashboard"
go_home
open_modal "Add item" "Add Item"
shot item-add-empty
save; wait_js '!!document.querySelector("[aria-invalid=true]")' 5 || die "no validation error showed"
shot item-add-error
fill_label Name "Gmail"
click_part button Category; dialogs_are "Add Item|Category"
shot item-category-menu
pick_option Default "Add Item"
shot item-add-filled
save; text_present Gmail; text_gone "Add Item"; settle
for pair in "Alpha Bank|Banking" "Zoom|Default"; do
  name="${pair%%|*}"; cat="${pair##*|}"
  open_modal "Add item" "Add Item"
  fill_label Name "$name"
  if [[ "$cat" != Default ]]; then click_part button Category; dialogs_are "Add Item|Category"; pick_option "$cat" "Add Item"; fi
  save; text_present "$name"; text_gone "Add Item"; settle
done
shot dashboard-items
open_modal "Edit Alpha Bank" "Update Item"
shot item-edit
open_modal "Delete Alpha Bank" "Update Item|Are you sure?"
shot item-delete-confirm
cancel_confirm; dialogs_are "Update Item"
cancel_modal; settle
# Filter, sort and search
open_modal All Category
shot filter-menu
pick_option Banking ""; settle
shot dashboard-filtered
open_modal Banking Category; pick_option All ""; settle
open_modal Sort Sort
shot sort-menu
pick_option "Name (desc)" ""; settle
shot dashboard-sorted
click button Search; wait_js '!!document.querySelector("input[aria-label=\"Search items\"]")' 5 || die "search did not open"
ab find label "Search items" fill "zoom" >/dev/null; wait_names Zoom 10 || die "search did not narrow"
shot search-results
ab find label "Search items" fill "nothing-matches" >/dev/null; text_present "No search results found" 10
shot search-empty
click button "Close search"; settle; wait_text "Alpha Bank" 10 || die "the list did not come back after closing search"

log "== item page, records and the record modal"
click button "Alpha Bank"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item page"; settle
shot item-no-records
open_modal "Add record" "Add Record"
shot record-add-empty
save; wait_js '!!document.querySelector("[aria-invalid=true]")' 5 || die "no validation error showed"
shot record-add-error
open_modal "Type Password" "Add Record|Type"
shot record-type-menu
pick_option Password "Add Record"
fill_label Value "hunter2-demo"
open_modal Generate "Add Record|Generate password"
shot record-generate-menu
click_last button Close; dialogs_are "Add Record"
shot record-add-filled
save; text_gone "Add Record"; settle
for pair in "Pin|4321" "Username|alice"; do
  open_modal "Add record" "Add Record"
  click button "Type Password"; dialogs_are "Add Record|Type"; pick_option "${pair%%|*}" "Add Record"
  fill_label Value "${pair##*|}"
  save; text_gone "Add Record"; settle
done
shot item-records
click button "Show Pin"; wait_js 'document.querySelector("button[aria-label=\"Show Pin\"]").getAttribute("aria-pressed") === "true"' 5
shot item-record-revealed
click button "Copy Password"; text_present "Content copied"
shot item-copy-toast
text_gone "Content copied" 10
open_modal Pin "Update Record"
shot record-edit
open_modal "Delete Pin" "Update Record|Are you sure?"
shot record-delete-confirm
cancel_confirm; dialogs_are "Update Record"
cancel_modal
log "== a record whose second save fails"
ab network route '**/protected/records/*' --abort >/dev/null
open_modal "Add record" "Add Record"
click button "Type Password"; dialogs_are "Add Record|Type"; pick_option Secret "Add Record"
fill_label Value "half-saved"
save; text_present "Not fully saved"
shot record-unreadable-toast
text_gone "Not fully saved" 10; settle
ab network unroute >/dev/null
shot item-records-unreadable
open_modal "Couldn't decrypt" "Update Record"
shot record-edit-unreadable
cancel_modal
click button Back; wait_js "$JS_DASHBOARD_READY" 20 || die "back to dashboard"

log "== not found, unlock, recover and the failed key load"
ab eval 'history.pushState({}, "", "/no-such-page"), dispatchEvent(new PopStateEvent("popstate"))' >/dev/null; text_present "Page not found"
shot not-found
ab open "$APP/" >/dev/null; wait_path /unlock 20 || die "no unlock after reload"; wait_js 'document.querySelector("h1")?.innerText === "Unlock your vault"' 10
shot unlock
fill_label "Master password" "wrong-password-wrong"
click button Unlock
text_present "Wrong master password"; shot unlock-wrong
click button "Forgot master password?"
wait_path /recover 10 || die "recover"; wait_js 'document.querySelector("h1")?.innerText === "Use your recovery key"' 10
shot recover-1-empty
fill_label "Recovery key" "WRONG-WRONG"
click button Continue
text_present "doesn't open this vault"; shot recover-1-wrong
fill_label "Recovery key" "$KEY"
click button Continue
text_present "Set a new master password"
shot recover-2-empty
fill_label "New master password" "$VERIFY_THROWAWAY_MASTER_PASSWORD"
fill_label "Confirm new master password" "different-different-1"
shot recover-2-mismatch
click button Back; wait_js 'document.querySelector("h1")?.innerText === "Use your recovery key"' 10
click button Back
wait_path /unlock 10 || die "back to unlock"
# GET /protected/keys fails from the browser while the API keeps running (see lib.sh net_fail_start).
net_fail_start GET /protected/keys "$OUT/net-fail.log" || die "could not intercept GET /protected/keys"
ab open "$APP/" >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Couldn'"'"'t load your keys"' 40 || die "no failed-load screen"
wait_toast_gone 15
shot keys-load-failed
net_fail_stop
# Interactive roles with no name between the role and its [ref] are unnamed.
UNNAMED='^[[:space:]]*- (button|link|textbox|searchbox|checkbox|switch|radio|combobox|listbox|option|slider|spinbutton|tab|menuitem)( \[|$)'
{ { grep -HEc "$UNNAMED" "$OUT"/*.snap.txt || true; } | sed "s|$OUT/||; s|\.snap\.txt||" | awk -F: '$2 > 0 { n += $2; print "  " $1 ": " $2 " unnamed" } END { print "total unnamed controls: " n + 0 }'; } | tee "$OUT/names.txt"
echo "$n screenshots in $OUT" | tee -a "$LOG"
