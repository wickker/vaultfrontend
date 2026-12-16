#!/usr/bin/env bash
# Sign out the way a user does: footer profile icon -> Profile page -> Logout.
# On /setup and /unlock, which have no footer, it clicks that screen's Sign out button instead.
# On /items/<id> and /categories, which have no footer either, it presses Back first.
# Ends on the sign-in form at /, without a page reload.
source "$(dirname "$0")/lib.sh"

# A page that just loaded has no Clerk user until Clerk finishes loading.
wait_js 'window.Clerk?.loaded' 20 || true
if [[ "$(js 'Boolean(window.Clerk?.user)')" != true ]]; then echo "already signed out"; exit 0; fi
path="$(js location.pathname)"
if [[ "$path" == /setup || "$path" == /unlock ]]; then
  click button 'Sign out'
  wait_js "$JS_SIGNIN_FORM && !window.Clerk?.user" 20
  echo "signed out"; exit 0
fi
# Back goes from /items/<id> to the dashboard and from /categories to /profile. A toast covers it
# for 5 s, so wait for toasts to clear.
for _ in 1 2 3; do
  path="$(js location.pathname)"
  [[ "$path" == /items/* || "$path" == /categories ]] || break
  wait_toast_gone 8 || true
  click button Back
  wait_js "location.pathname !== $(js_str "$path")" 10
done
if [[ "$(js location.pathname)" != /profile ]]; then
  click button Profile
  wait_path /profile 20
fi
wait_text Logout 20
click_part button Logout
wait_js "$JS_SIGNIN_FORM && !window.Clerk?.user" 20
echo "signed out"
