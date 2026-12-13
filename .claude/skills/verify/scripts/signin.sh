#!/usr/bin/env bash
# Sign in as test user a or b through the real Clerk <SignIn> form: email, then the
# fixed test code. Starts from whatever page the browser is on; it only reloads when the
# browser is not already on the app, so a sign-out -> sign-in keeps the SPA (and its
# query cache) alive, like a real user switching accounts.
#
#   signin.sh <a|b> [--no-setup]
#
# A user with no key bundle lands on /setup, and one with a bundle lands on /unlock (the
# vault key is only in memory). Unless --no-setup is given, this then runs setup.sh and
# unlock.sh, so the user ends on the dashboard either way.
source "$(dirname "$0")/lib.sh"
u="${1:-}"; no_setup="${2:-}"; [[ "$u" == a || "$u" == b ]] || { sed -n '2,12p' "$0"; exit 1; }

[[ "$(ab get url)" == "$APP"/* ]] || ab open "$APP/" >/dev/null
# Someone may already be signed in: the same user needs no form, another user is signed out first.
wait_js 'window.Clerk?.loaded' 20 || true
cur="$(js 'window.Clerk?.user?.primaryEmailAddress?.emailAddress ?? ""')"
if [[ "$cur" == "$(email_for "$u")" ]]; then
  echo "already signed in as $cur"
else
  [[ -z "$cur" ]] || "$(dirname "$0")/signout.sh" >/dev/null
  wait_js "$JS_SIGNIN_FORM" 20 || { echo "no sign-in form" >&2; exit 1; }
  ab fill 'input[name=identifier]' "$(email_for "$u")" >/dev/null
  click button Continue
  wait_js '!!document.querySelector("input[autocomplete=one-time-code], input[name=code]") || document.body.innerText.includes("Enter verification code")' 20
  # The code field shows about 400 ms before Clerk has sent the code. A code typed in that gap is
  # refused ("You need to send a verification code before attempting to verify"), and under load
  # the gap was hit, so the sign-in never finished. Wait until Clerk reports the code as sent.
  wait_js 'window.Clerk?.client?.signIn?.firstFactorVerification?.status === "unverified"' 20
  ab find label "Enter verification code" click >/dev/null
  ab keyboard type "$CLERK_TEST_CODE" >/dev/null
  wait_js "$(js_signed_in_as "$u")" 30
  echo "signed in as $(email_for "$u")"
fi
if [[ "$no_setup" != --no-setup ]]; then
  "$(dirname "$0")/setup.sh" "$u"
  "$(dirname "$0")/unlock.sh" "$u"
fi
