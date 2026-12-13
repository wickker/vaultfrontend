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
# Needs a fresh API database (down.sh, then up.sh with vault-owned=yes). It signs in as A,
# finishes setup and seeds two categories, three items and four records through the real
# screens, so the same names show on every run. Then pngdiff.mjs <base-dir> <new-dir> diffs
# two capture folders.
#
# Volatile pixels are pinned before each shot: the recovery key, dates, the generated
# password, the avatar colour, the caret and CSS animations. Everything else is the app's.
# Locators are CSS that works on branches before and after PR 9's accessible names, so the
# same script can capture both sides of a diff.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
OUT="${1:?usage: capture.sh <out-dir>}"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"; rm -f "${OUT:?}"/*.png "${OUT:?}"/*.snap.txt
LOG="$OUT/capture.txt"; : > "$LOG"
n=0
log() { echo "$*" | tee -a "$LOG"; }
die() { log "CAPTURE FAIL: $*"; exit 1; }
js() { ab eval "$1" | jq -r .; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }

FOOTER='[class*="h-[52px]"]'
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
  document.querySelectorAll("div.h-24.w-24").forEach((d) => (d.style.backgroundColor = "rgb(230, 230, 240)"));
  const g = document.querySelector("div.mt-6 input");
  if (g && /^.{10}$/.test(g.value) && !g.dataset.pinned) {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(g, "Abcdef1!xy");
    g.dispatchEvent(new Event("input", { bubbles: true })); g.dataset.pinned = "1";
  }
  return true;
})()'

settle() { wait_js '!document.querySelector(".animate-spin")' 20 || die "spinner never cleared"; }
shot() {
  n=$((n + 1)); local f; f="$(printf '%02d-%s' "$n" "$1")"
  ab eval "$FILL_JS" >/dev/null; ab mouse move 1 1 >/dev/null; sleep 0.8
  ab screenshot "$OUT/$f.png" >/dev/null; log "shot $f"
  ab snapshot -i > "$OUT/$f.snap.txt"
}
text_present() { wait_js "document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-15}" || die "text never showed: $1"; }
text_gone() { wait_js "!document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-15}" || die "text never cleared: $1"; }
click_text() { ab find text "$1" click --exact >/dev/null; }
go_home() { ab click "$FOOTER > button:first-child" >/dev/null; wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard did not open"; }
go_profile() { ab click "$FOOTER > button:last-child" >/dev/null; text_present Logout; }
save() { sleep 0.5; ab find role button click --name Save --exact >/dev/null; }
cancel_modal() { ab find role button click --name Cancel --exact >/dev/null; sleep 0.5; }
go_profile_categories() { # from /profile
  ab find role button click --name Categories >/dev/null
  wait_js 'location.pathname === "/categories" && !document.querySelector(".animate-spin")' 20 || die "categories"
}
add_fab() { ab click "$1" >/dev/null; sleep 0.5; }
pick_option() { # in a Select or FilterChip menu: click the option whose text is $1
  local i; sleep 0.5
  i="$(js "[...document.querySelectorAll('div.px-6.pb-6 button')].findIndex(b => b.innerText.trim() === $(jq -Rn --arg t "$1" '$t'))")"
  [[ "$i" -ge 0 ]] || die "no option $1"
  ab find nth "$i" 'div.px-6.pb-6 button' click >/dev/null; sleep 0.5
}

[[ "$(db "select count(*) from items")$(db "select count(*) from categories")" == 00 ]] || die "the API database is not fresh: run down.sh, then up.sh"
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
add_fab 'div.absolute button'; text_present "Add Category"; sleep 0.6
shot category-add-empty
save; sleep 0.6
shot category-add-error
ab fill 'input' "Banking" >/dev/null
ab click 'button[style*="rgb(191, 82, 104)"]' >/dev/null
shot category-add-filled
save; text_present Banking; text_gone "Add Category"; settle
# The API lists categories ORDER BY their sealed name, which is random per run, and an edit
# updates the app's cached list in place without moving the row. So read the real order from
# the database, re-save the two rows in turn (each save is a new random seal, and re-saving
# Banking alone never helps when Default's seal is near the bottom) until Banking sorts
# first, then leave /categories and open it again so the screen shows what the API now returns.
categories_names() { js '[...document.querySelectorAll("div.scrollbar > div p")].map(p => p.innerText).join("|")'; }
banking_first() { [[ "$(db "select (select id from categories order by name limit 1) = (select max(id) from categories)")" == t ]]; }
resaves=0
for i in $(seq 1 40); do
  banking_first && break
  resaves=$i
  who=Banking; [[ $((i % 2)) == 0 ]] && who=Default
  row="$(js "[...document.querySelectorAll('div.scrollbar > div p')].findIndex(p => p.innerText === '$who') + 1")"
  [[ "$row" -ge 1 ]] || die "no $who row to re-save"
  ab click "div.scrollbar > div:nth-child($row) button" >/dev/null; text_present "Update Category"; sleep 0.6
  save; text_gone "Update Category"; settle
done
banking_first || die "the database never sorted Banking before Default"
log "categories sort Banking first after $resaves re-saves"
ab click 'button.rounded-full' >/dev/null; wait_js 'location.pathname === "/profile"' 10 || die "back to profile"
go_profile_categories
wait_js '[...document.querySelectorAll("div.scrollbar > div p")].map(p => p.innerText).join("|") === "Banking|Default"' 15 || die "categories list reads $(categories_names), not Banking|Default"
shot categories-two
ab click 'div.scrollbar > div:nth-child(1) button' >/dev/null; text_present "Update Category"; sleep 0.6
shot category-edit
ab click 'button:has(> svg.text-app-danger)' >/dev/null; text_present "Are you sure?"; sleep 0.6
shot category-delete-confirm
ab click '#modal-confirm-delete .justify-around button:first-child' >/dev/null; text_gone "Are you sure?"; sleep 0.5
cancel_modal; text_gone "Update Category"
ab click 'button.rounded-full' >/dev/null; wait_js 'location.pathname === "/profile"' 10 || die "back to profile"

log "== item modal and the dashboard"
go_home
add_fab 'button.rounded-full'; text_present "Add Item"; sleep 0.6
shot item-add-empty
save; sleep 0.6
shot item-add-error
ab fill 'form input' "Gmail" >/dev/null
ab click 'form button' >/dev/null; sleep 0.8
shot item-category-menu
pick_option Default
shot item-add-filled
save; text_present Gmail; text_gone "Add Item"; settle
for pair in "Alpha Bank|Banking" "Zoom|Default"; do
  name="${pair%%|*}"; cat="${pair##*|}"
  add_fab 'button.rounded-full'; text_present "Add Item"; sleep 0.6
  ab fill 'form input' "$name" >/dev/null
  if [[ "$cat" != Default ]]; then ab click 'form button' >/dev/null; sleep 0.8; pick_option "$cat"; fi
  save; text_present "$name"; text_gone "Add Item"; settle
done
shot dashboard-items
ab click 'div.grid-stack:nth-child(1) div.grid > button' >/dev/null; text_present "Update Item"; sleep 0.6
shot item-edit
ab click 'button:has(> svg.text-app-danger)' >/dev/null; text_present "Are you sure?"; sleep 0.6
shot item-delete-confirm
ab click '#modal-confirm-delete .justify-around button:first-child' >/dev/null; text_gone "Are you sure?"; sleep 0.5
cancel_modal; text_gone "Update Item"; settle
# Filter, sort and search
ab click 'div.gap-x-2.px-6 > button:nth-of-type(1)' >/dev/null; sleep 0.8
shot filter-menu
pick_option Banking; settle
shot dashboard-filtered
ab click 'div.gap-x-2.px-6 > button:nth-of-type(1)' >/dev/null; sleep 0.8; pick_option All; settle
ab click 'div.gap-x-2.px-6 > button:nth-of-type(2)' >/dev/null; sleep 0.8
shot sort-menu
pick_option "Name (desc)"; settle
shot dashboard-sorted
ab click 'div[class*="h-[92px]"] button' >/dev/null; sleep 0.6
ab fill 'div[class*="h-[92px]"] input' "zoom" >/dev/null; sleep 1
shot search-results
ab fill 'div[class*="h-[92px]"] input' "nothing-matches" >/dev/null; sleep 1
shot search-empty
ab click 'div[class*="h-[92px]"] button' >/dev/null; sleep 0.8; settle

log "== item page, records and the record modal"
click_text "Alpha Bank"; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item page"; settle
shot item-no-records
add_fab 'div.absolute button'; text_present "Add Record"; sleep 0.6
shot record-add-empty
save; sleep 0.6
shot record-add-error
ab click 'form button' >/dev/null; sleep 0.8
shot record-type-menu
pick_option Password
ab fill 'form input' "hunter2-demo" >/dev/null
ab find role button click --name Generate --exact >/dev/null; sleep 0.8
shot record-generate-menu
ab click 'div.justify-end.pt-6 button' >/dev/null; sleep 0.8
shot record-add-filled
save; text_gone "Add Record"; settle
for pair in "Pin|4321" "Username|alice"; do
  add_fab 'div.absolute button'; text_present "Add Record"; sleep 0.6
  ab click 'form button' >/dev/null; sleep 0.8; pick_option "${pair%%|*}"
  ab fill 'form input' "${pair##*|}" >/dev/null
  save; text_gone "Add Record"; settle
done
shot item-records
ab click 'div.scrollbar > div:nth-child(2) div.gap-x-3 button:first-child' >/dev/null; sleep 0.6
shot item-record-revealed
ab click 'div.scrollbar > div:nth-child(1) div.gap-x-3 button:last-child' >/dev/null; text_present "Content copied"; sleep 0.6
shot item-copy-toast
text_gone "Content copied" 10
ab click 'div.scrollbar > div:nth-child(2)' >/dev/null; text_present "Update Record"; sleep 0.6
shot record-edit
ab click 'button:has(> svg.text-app-danger)' >/dev/null; text_present "Are you sure?"; sleep 0.6
shot record-delete-confirm
ab click '#modal-confirm-delete .justify-around button:first-child' >/dev/null; text_gone "Are you sure?"; sleep 0.5
cancel_modal; text_gone "Update Record"
log "== a record whose second save fails"
ab network route '**/protected/records/*' --abort >/dev/null
add_fab 'div.absolute button'; text_present "Add Record"; sleep 0.6
ab click 'form button' >/dev/null; sleep 0.8; pick_option Secret
ab fill 'form input' "half-saved" >/dev/null
save; text_present "Not fully saved"; sleep 0.6
shot record-unreadable-toast
text_gone "Not fully saved" 10; settle
ab network unroute >/dev/null
shot item-records-unreadable
ab click 'div.scrollbar > div.bg-red-50' >/dev/null; text_present "Update Record"; sleep 0.6
shot record-edit-unreadable
cancel_modal; text_gone "Update Record"
ab click 'button.rounded-full' >/dev/null; wait_js "$JS_DASHBOARD_READY" 20 || die "back to dashboard"

log "== not found, unlock, recover and the failed key load"
ab eval 'history.pushState({}, "", "/no-such-page"), dispatchEvent(new PopStateEvent("popstate"))' >/dev/null; text_present "Page not found"
shot not-found
ab open "$APP/" >/dev/null; wait_js 'location.pathname === "/unlock"' 20 || die "no unlock after reload"; sleep 0.5
shot unlock
ab find label "Master password" fill "wrong-password-wrong" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
text_present "Wrong master password"; shot unlock-wrong
ab find role button click --name "Forgot master password?" --exact >/dev/null
wait_js 'location.pathname === "/recover"' 10 || die "recover"; sleep 0.5
shot recover-1-empty
ab find label "Recovery key" fill "WRONG-WRONG" --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
text_present "doesn't open this vault"; shot recover-1-wrong
ab find label "Recovery key" fill "$KEY" --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
text_present "Set a new master password"; sleep 0.5
shot recover-2-empty
ab find label "New master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
ab find label "Confirm new master password" fill "different-different-1" --exact >/dev/null
shot recover-2-mismatch
ab find role button click --name Back --exact >/dev/null; sleep 0.5
ab find role button click --name Back --exact >/dev/null
wait_js 'location.pathname === "/unlock"' 10 || die "back to unlock"
api_stop() { kill "$(cat "$VAULT_REPO/.verify/state/server.pid")"; for _ in $(seq 1 20); do curl -sf "$API/" >/dev/null 2>&1 || return 0; sleep 0.25; done; return 1; }
api_start() { # same as journeys/keys-verifier.sh
  bash -c 'source "$1/lib.sh"
    cd "$STATE/run"
    ENV=dev DATABASE_URL="$PG_URL" FRONTEND_ORIGINS="$ALLOWED_ORIGIN" ENCRYPTION_KEY="$(cat "$STATE/encryption_key")" CLERK_SECRET_KEY="$(clerk_secret)" \
      nohup ./vault-server >> "$(evidence_dir)/server.log" 2>&1 &
    echo $! > "$STATE/server.pid"' _ "$VAULT_SCRIPTS"
  for _ in $(seq 1 30); do curl -sf "$API/" >/dev/null 2>&1 && break; sleep 0.5; done
  for _ in $(seq 1 5); do [[ "$(vault api.sh a good GET /categories | cut -c1-3)" == 200 ]] && return 0; sleep 1; done
  return 1
}
api_stop || die "API did not stop"
ab open "$APP/" >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Couldn'"'"'t load your keys"' 40 || die "no failed-load screen"
wait_js '!document.querySelector("#modal-toasts")?.innerText.trim()' 15
shot keys-load-failed
api_start || die "API did not start"
# Interactive roles with no name between the role and its [ref] are unnamed.
UNNAMED='^[[:space:]]*- (button|link|textbox|searchbox|checkbox|switch|radio|combobox|listbox|option|slider|spinbutton|tab|menuitem)( \[|$)'
{ { grep -HEc "$UNNAMED" "$OUT"/*.snap.txt || true; } | sed "s|$OUT/||; s|\.snap\.txt||" | awk -F: '$2 > 0 { n += $2; print "  " $1 ": " $2 " unnamed" } END { print "total unnamed controls: " n + 0 }'; } | tee "$OUT/names.txt"
echo "$n screenshots in $OUT" | tee -a "$LOG"
