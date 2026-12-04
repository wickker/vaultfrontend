#!/usr/bin/env bash
# Unlock the vault of the signed-in user through the real /unlock screen. A no-op when the
# browser is already past it. Waits until the app has left /unlock, and for the dashboard
# when it returns to /.
#
#   unlock.sh <a|b> [password]
source "$(dirname "$0")/lib.sh"
u="${1:-}"; pw="${2:-$VERIFY_THROWAWAY_MASTER_PASSWORD}"
[[ "$u" == a || "$u" == b ]] || { sed -n '2,8p' "$0"; exit 1; }

wait_js "$JS_DASHBOARD_READY || location.pathname === \"/unlock\" || location.pathname === \"/setup\"" 30 || { echo "neither the dashboard nor /unlock showed" >&2; exit 1; }
if [[ "$(ab eval 'location.pathname' | jq -r .)" != /unlock ]]; then echo "unlock not needed for $(email_for "$u")"; exit 0; fi

ab find label "Master password" fill "$pw" --exact >/dev/null
ab find role button click --name Unlock --exact >/dev/null
wait_js 'location.pathname !== "/unlock"' 30 || { echo "still on /unlock: $(ab eval 'document.querySelector("[role=alert]")?.innerText' | jq -r .)" >&2; exit 1; }
wait_js "location.pathname !== \"/\" || ($JS_DASHBOARD_READY)" 30 || { echo "dashboard did not open after unlock" >&2; exit 1; }
echo "unlocked $(email_for "$u")"
