#!/usr/bin/env bash
# Sign in as test user a or b through the real Clerk <SignIn> form: email, then the
# fixed test code. Starts from whatever page the browser is on; it only reloads when the
# browser is not already on the app, so a sign-out -> sign-in keeps the SPA (and its
# query cache) alive, like a real user switching accounts.
#
#   signin.sh <a|b>
source "$(dirname "$0")/lib.sh"
u="${1:-}"; [[ "$u" == a || "$u" == b ]] || { sed -n '2,8p' "$0"; exit 1; }

[[ "$(ab get url)" == "$APP"/* ]] || ab open "$APP/" >/dev/null
wait_js "$JS_SIGNIN_FORM" 20 || { echo "no sign-in form: is someone already signed in? run signout.sh" >&2; exit 1; }

ab fill 'input[name=identifier]' "$(email_for "$u")" >/dev/null
ab find role button click --name Continue --exact >/dev/null
wait_js '!!document.querySelector("input[autocomplete=one-time-code], input[name=code]") || document.body.innerText.includes("Enter verification code")' 20
ab find label "Enter verification code" click >/dev/null
ab keyboard type "$CLERK_TEST_CODE" >/dev/null
wait_js "$(js_signed_in_as "$u")" 30
echo "signed in as $(email_for "$u")"
