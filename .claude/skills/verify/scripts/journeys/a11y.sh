#!/usr/bin/env bash
# PR 9 live check: the keyboard and screen-reader behaviour of dialogs, menus, lists and
# tiles. Drives real key presses (agent-browser `press`) and reads the accessible names
# and roles the page exposes. Needs a fresh API database (down.sh, up.sh), because it
# signs A in through setup.
#
# Checks: focus moves into a dialog and returns to its opener; Escape closes the newest
# dialog only; Tab and Shift+Tab stay inside; the browser's Back button and Cancel still
# close a route modal; arrow keys move between options; a switch toggles with Space; an
# item tile opens with Enter; landmarks, dialog names and the toast live region exist.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
EV="$(evidence_dir)"; OUT="$EV/a11y.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
js() { ab eval "$1" | jq -r .; }
settle() { wait_js '!document.querySelector(".animate-spin")' 20; sleep 0.5; }
press() { ab press "$1" >/dev/null; sleep 0.25; }
# The accessible name of the focused element, and the dialogs on the page.
focused() { js '(() => { const e = document.activeElement; return e?.getAttribute("aria-label") || e?.innerText?.trim() || e?.tagName })()'; }
in_dialog() { js '(() => { const d = [...document.querySelectorAll("[role=dialog]")].pop(); return Boolean(d && d.contains(document.activeElement)) })()'; }
dialogs() { js '[...document.querySelectorAll("[role=dialog]")].map(d => d.getAttribute("aria-label") || document.getElementById(d.getAttribute("aria-labelledby"))?.innerText).join("|")'; }
wait_dialogs() { wait_js "[...document.querySelectorAll('[role=dialog]')].map(d => d.getAttribute('aria-label') || document.getElementById(d.getAttribute('aria-labelledby'))?.innerText).join('|') === $(jq -Rn --arg t "$1" '$t')" 10 || die "dialogs never read '$1' (now '$(dialogs)')"; sleep 0.4; }
open_dialog_button() { ab find role button click --name "$1" --exact >/dev/null; }
tab_stays_inside() { # tab_stays_inside <Tab|Shift+Tab> <count>
  local i bad=0
  for ((i = 0; i < $2; i++)); do press "$1"; [[ "$(in_dialog)" == true ]] || bad=1; done
  [[ $bad == 0 ]]
}

E="$(date +%s)"; ITEM="kbd-item-$E"
log "== A signs in and finishes key setup"
"$S/signout.sh" | tee -a "$OUT"
"$S/signin.sh" a | tee -a "$OUT" || die "sign-in as A"
wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not load"

log "== landmarks and names on the dashboard"
check "one main landmark and a nav named Main" '[[ "$(js "document.querySelectorAll(\"main\").length + \"|\" + document.querySelector(\"nav\")?.getAttribute(\"aria-label\")")" == "1|Main" ]]'
check "the Home link is the current page" '[[ "$(js "document.querySelector(\"nav [aria-current=page]\")?.getAttribute(\"aria-label\")")" == Home ]]'
check "the toast container is a polite status region" '[[ "$(js "document.querySelector(\"#modal-toasts\")?.getAttribute(\"role\") + \"|\" + document.querySelector(\"#modal-toasts\")?.getAttribute(\"aria-live\")")" == "status|polite" ]]'

log "== Add Item: focus goes in, Escape closes it, focus returns to the + button"
open_dialog_button "Add item"; wait_dialogs "Add Item"
check "the dialog is modal and named by its title" '[[ "$(js "document.querySelector(\"[role=dialog]\").getAttribute(\"aria-modal\")")" == true ]]'
check "focus is inside the dialog, on the Name input" '[[ "$(in_dialog)" == true && "$(js "document.activeElement.tagName")" == INPUT ]]'
check "Name is labelled and linked to its label" '[[ "$(js "document.activeElement.labels[0]?.innerText")" == Name ]]'
check "Tab stays inside the dialog (12 presses)" 'tab_stays_inside Tab 12'
check "Shift+Tab stays inside the dialog (12 presses)" 'tab_stays_inside Shift+Tab 12'
press Escape
wait_js 'document.querySelectorAll("[role=dialog]").length === 0 && location.pathname === "/"' 10 || { log "  FAIL: Escape did not close Add Item"; fail=1; }
check "Escape closed it and left the dashboard" '[[ "$(dialogs)" == "" && "$(js location.pathname)" == / ]]'
check "focus is back on the + button" '[[ "$(focused)" == "Add item" ]]'

log "== the browser's Back button and Cancel still close the route modal"
open_dialog_button "Add item"; wait_dialogs "Add Item"
ab back >/dev/null; wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Back did not close the modal"; fail=1; }
check "Back closed the modal and stayed on the dashboard" '[[ "$(dialogs)" == "" && "$(js location.pathname)" == / ]]'
open_dialog_button "Add item"; wait_dialogs "Add Item"
ab find role button click --name Cancel --exact >/dev/null
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Cancel did not close the modal"; fail=1; }
check "Cancel closed it, and focus is back on the + button" '[[ "$(dialogs)" == "" && "$(focused)" == "Add item" ]]'

log "== Add Item: Enter in Name saves, with the category chosen from a keyboard-reachable listbox"
open_dialog_button "Add item"; wait_dialogs "Add Item"
ab fill 'form input' "$ITEM" >/dev/null
check "the category select names itself from its label and shows its value" '[[ "$(js "document.querySelector(\"form button\")?.getAttribute(\"aria-haspopup\") + \"|\" + document.querySelector(\"form button\")?.getAttribute(\"aria-expanded\")")" == "dialog|false" ]]'
ab press Tab >/dev/null; sleep 0.2
check "Tab from Name lands on the category select" '[[ "$(js "document.activeElement.getAttribute(\"aria-labelledby\") !== null && document.activeElement.innerText.trim()")" == Default ]]'
press Enter
wait_dialogs "Add Item|Category"
check "Enter opened the Category menu over the modal, and the select says it is expanded" '[[ "$(js "document.querySelector(\"form button\").getAttribute(\"aria-expanded\")")" == true ]]'
check "focus moved into the menu" '[[ "$(in_dialog)" == true ]]'
check "the menu holds a named listbox whose options are named, one selected" '[[ "$(js "const l = document.querySelector(\"[role=listbox]\"); l?.getAttribute(\"aria-label\") + \"|\" + [...l.querySelectorAll(\"[role=option]\")].map(o => o.innerText.trim() + \":\" + o.getAttribute(\"aria-selected\")).join(\",\")")" == "Category|Default:true" ]]'
check "Tab stays inside the menu (6 presses)" 'tab_stays_inside Tab 6'
press Escape
wait_dialogs "Add Item"
check "Escape closed only the menu; the modal stays" '[[ "$(dialogs)" == "Add Item" ]]'
check "focus is back on the category select, now collapsed" '[[ "$(js "document.activeElement.getAttribute(\"aria-haspopup\") + \"|\" + document.activeElement.getAttribute(\"aria-expanded\")")" == "dialog|false" ]]'
ab focus 'form input' >/dev/null
press Enter
wait_js "[...document.querySelectorAll('div.grid-stack')].length === 1 || document.body.innerText.includes($(jq -Rn --arg t "$ITEM" '$t'))" 20 || die "Enter in Name did not save"
settle
check "Enter saved the item and the modal closed" '[[ "$(dialogs)" == "" ]] && body_text | grep -qF "$ITEM"'

log "== the item tile has two named buttons and opens from the keyboard"
check "the tile has a button for the item and one named Edit <item>" '[[ "$(js "[...document.querySelectorAll(\"div.grid-stack button\")].map(b => b.getAttribute(\"aria-label\") || b.innerText.trim()).join(\"|\")")" == "$ITEM|Edit $ITEM" ]]'
check "a text search for Delete finds no control: the swipe label is hidden" '[[ "$(js "[...document.querySelectorAll(\"div.grid-stack\")].filter(d => d.querySelector(\"[aria-hidden=true]\")?.innerText.includes(\"Delete\")).length")" == 1 ]]'
open_dialog_button "Edit $ITEM"; wait_dialogs "Update Item"
check "the Update Item trash button names its item" '[[ "$(js "[...document.querySelectorAll(\"[role=dialog] button\")].map(b => b.getAttribute(\"aria-label\")).filter(Boolean).join(\"|\")")" == "Delete $ITEM" ]]'
open_dialog_button "Delete $ITEM"; wait_dialogs "Update Item|Are you sure?"
check "the confirm is a dialog described by its text, focus is inside it" '[[ "$(in_dialog)" == true && "$(js "document.getElementById(\"modal-confirm-delete\").getAttribute(\"aria-describedby\") && document.getElementById(document.getElementById(\"modal-confirm-delete\").getAttribute(\"aria-describedby\")).innerText.startsWith(\"Do you really want\")")" == true ]]'
check "Tab stays inside the confirm (6 presses)" 'tab_stays_inside Tab 6'
press Escape
wait_dialogs "Update Item"
check "Escape closed only the confirm; focus is back on the trash button" '[[ "$(dialogs)" == "Update Item" && "$(focused)" == "Delete $ITEM" ]]'
press Escape
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Escape did not close Update Item"; fail=1; }
check "Escape closed Update Item, and focus is back on Edit <item>" '[[ "$(dialogs)" == "" && "$(focused)" == "Edit $ITEM" ]]'
ab focus 'div.grid-stack button.font-semibold' >/dev/null
press Enter
wait_js 'location.pathname.startsWith("/items/")' 10 || { log "  FAIL: Enter on the tile did not open the item"; fail=1; }
check "Enter on the focused tile opened the item page" '[[ "$(js location.pathname)" == /items/* ]]'

log "== Add Record: the Type select, and the Generate menu with named fields and switches"
settle
open_dialog_button "Add record"; wait_dialogs "Add Record"
check "the Type select names itself 'Type Password' and is collapsed" '[[ "$(js "const b = document.querySelector(\"form button\"); b.getAttribute(\"aria-labelledby\") !== null && b.innerText.trim() + \"|\" + b.getAttribute(\"aria-expanded\")")" == "Password|false" ]]'
ab focus 'form button' >/dev/null
press Enter
wait_dialogs "Add Record|Type"
press Tab
check "in the Type menu, Tab from Close lands on the first option, Address" '[[ "$(focused)" == Address ]]'
press ArrowDown; check "ArrowDown moves to the next option" '[[ "$(focused)" == Birthday ]]'
press End; check "End moves to the last option" '[[ "$(focused)" == Username ]]'
press ArrowDown; check "ArrowDown at the last option stays on it" '[[ "$(focused)" == Username ]]'
press Home; check "Home moves to the first option" '[[ "$(focused)" == Address ]]'
press ArrowUp; check "ArrowUp at the first option stays on it" '[[ "$(focused)" == Address ]]'
press Escape
wait_dialogs "Add Record"
open_dialog_button Generate; wait_dialogs "Add Record|Generate password"
check "Generate is expanded, and every field in the menu has a name" '[[ "$(js "[...document.querySelectorAll(\"button\")].find(b => b.innerText.trim() === \"Generate\").getAttribute(\"aria-expanded\")")" == true ]] && [[ "$(js "[...[...document.querySelectorAll(\"[role=dialog]\")].pop().querySelectorAll(\"input\")].map(i => i.getAttribute(\"aria-label\") || i.labels[0]?.innerText).join(\"|\")")" == "Generated password|Characters|Numbers|Symbols" ]]'
ab find label Numbers focus >/dev/null 2>&1 || ab focus 'input[type=checkbox]' >/dev/null
check "the Numbers switch is a checkbox named Numbers, on" '[[ "$(js "document.activeElement.type + \"|\" + document.activeElement.labels[0]?.innerText + \"|\" + document.activeElement.checked")" == "checkbox|Numbers|true" ]]'
press Space
check "Space turned it off" '[[ "$(js "document.activeElement.checked")" == false ]]'
ab click 'label:has(input[type=checkbox]) > div' >/dev/null
check "a click on the switch track turns it back on" '[[ "$(js "document.activeElement.checked")" == true ]]'
press Escape
wait_dialogs "Add Record"
check "Escape closed the Generate menu, and focus is back on Generate" '[[ "$(dialogs)" == "Add Record" && "$(focused)" == Generate ]]'
ab fill 'form input' "hunter2-$E" >/dev/null
ab find role button click --name Save --exact >/dev/null
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 20 || { log "  FAIL: Add Record did not close after Save"; fail=1; }
settle
check "Save closed Add Record, and focus is back on the + button" '[[ "$(dialogs)" == "" && "$(focused)" == "Add record" ]]'

log "== the record tile: named buttons, a keyboard-reachable tile, and a toast announced in a live region"
check "the tile has buttons Password, Show Password and Copy Password, in that order" '[[ "$(js "[...document.querySelectorAll(\"div.scrollbar button\")].map(b => b.getAttribute(\"aria-label\") || b.innerText.trim()).join(\"|\")")" == "Password|Show Password|Copy Password" ]]'
check "Show Password is a toggle that starts off, and the value is hidden" '[[ "$(js "document.querySelector(\"[aria-label=\\\"Show Password\\\"]\").getAttribute(\"aria-pressed\")")" == false ]] && ! body_text | grep -qF "hunter2-$E"'
ab find role button click --name "Show Password" --exact >/dev/null; sleep 0.4
check "pressing it shows the value and sets aria-pressed" '[[ "$(js "document.querySelector(\"[aria-label=\\\"Show Password\\\"]\").getAttribute(\"aria-pressed\")")" == true ]] && body_text | grep -qF "hunter2-$E"'
ab find role button click --name "Copy Password" --exact >/dev/null
wait_js 'document.querySelector("#modal-toasts")?.innerText.includes("Content copied")' 10 || { log "  FAIL: no copy toast"; fail=1; }
check "the toast sits in the status region, with no heading, and a named Dismiss button" '[[ "$(js "const t = document.querySelector(\"#modal-toasts\"); t.getAttribute(\"role\") + \"|\" + t.querySelectorAll(\"h1\").length + \"|\" + t.querySelector(\"button\")?.getAttribute(\"aria-label\")")" == "status|0|Dismiss Success notification" ]]'
shot a11y-toast >/dev/null
ab find role button click --name "Dismiss Success notification" --exact >/dev/null
check "Dismiss removes the toast" 'wait_js "!document.querySelector(\"#modal-toasts\")?.innerText.trim()" 5'
ab focus 'div.scrollbar button' >/dev/null
press Enter
wait_dialogs "Update Record"
check "Enter on the focused record tile opened Update Record, and the trash button names its record" '[[ "$(js "[...document.querySelectorAll(\"[role=dialog] button\")].map(b => b.getAttribute(\"aria-label\")).filter(Boolean).join(\"|\")")" == "Delete Password" ]]'
press Escape
wait_js 'document.querySelectorAll("[role=dialog]").length === 0' 10 || { log "  FAIL: Escape did not close Update Record"; fail=1; }
check "Escape closed it, and focus is back on the tile's button" '[[ "$(focused)" == Password ]]'

if [[ $fail == 0 ]]; then log "== result: PASS"; else log "== result: FAIL"; fi
exit $fail
