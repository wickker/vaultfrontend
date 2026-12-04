#!/usr/bin/env bash
# Finish key setup for the signed-in user through the real /setup screens: master password,
# recovery key, type the key back. A no-op when the browser is already on the dashboard or
# on /unlock (the user has a key bundle). Setup puts the new vault key in memory, so the
# user ends on the dashboard without unlocking. Saves the recovery key to
# $STATE/recovery-<user>.txt for later journeys. A user with version 1 rows then passes through
# /migrate, and the script waits for the dashboard after it, unless given --no-wait.
#
#   setup.sh <a|b> [--no-wait]
source "$(dirname "$0")/lib.sh"
u="${1:-}"; [[ "$u" == a || "$u" == b ]] || { sed -n '2,8p' "$0"; exit 1; }

wait_js "$JS_DASHBOARD_READY || location.pathname === \"/setup\" || location.pathname === \"/unlock\"" 30 || { echo "neither the dashboard nor /setup showed" >&2; exit 1; }
if [[ "$(ab eval 'location.pathname' | jq -r .)" != /setup ]]; then echo "setup not needed for $(email_for "$u")"; exit 0; fi

mkdir -p "$STATE"
ab find label "Master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
ab find label "Confirm master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
wait_js '[...document.querySelectorAll("button")].some(b => b.innerText === "Continue" && !b.disabled)' 10
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("[data-testid=recovery-key]")' 20
key="$(ab eval 'document.querySelector("[data-testid=recovery-key]").innerText' | jq -r .)"
printf '%s\n' "$key" > "$STATE/recovery-$u.txt"
ab find label "I've saved my recovery key" check --exact >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js 'document.querySelector("h1")?.innerText === "Confirm your recovery key"' 10
ab find label "Recovery key" fill "$key" --exact >/dev/null
ab find role button click --name "Finish setup" --exact >/dev/null
[[ "${2:-}" == --no-wait ]] && { echo "setup submitted for $(email_for "$u")"; exit 0; }
wait_js "$JS_DASHBOARD_READY" 60 || { echo "dashboard did not open after setup" >&2; exit 1; }
echo "setup done for $(email_for "$u")"
