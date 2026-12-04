#!/usr/bin/env bash
# Sign out the way a user does: footer profile icon -> Profile page -> Logout.
# On /setup and /unlock, which have no footer, it clicks that screen's Sign out button instead.
# Ends on the sign-in form at /, without a page reload.
source "$(dirname "$0")/lib.sh"

if [[ "$(ab eval 'Boolean(window.Clerk?.user)')" != true ]]; then echo "already signed out"; exit 0; fi
path="$(ab eval 'location.pathname' | jq -r .)"
if [[ "$path" == /setup || "$path" == /unlock ]]; then
  ab find role button click --name 'Sign out' --exact >/dev/null
  wait_js "$JS_SIGNIN_FORM && !window.Clerk?.user" 20
  echo "signed out"; exit 0
fi
# Footer is the last row of the page grid; its second button is the profile icon (no label).
ab click 'div.grid > div:last-child > button:last-child' >/dev/null
wait_js 'location.pathname === "/profile" && document.body.innerText.includes("Logout")' 20
ab find role button click --name Logout >/dev/null
wait_js "$JS_SIGNIN_FORM && !window.Clerk?.user" 20
echo "signed out"
