#!/usr/bin/env bash
# Start the stack for verification: vault API (via vault's own verify skill), vite on 5173,
# and a fresh agent-browser session on the sign-in page.
source "$(dirname "$0")/lib.sh"

grep -q '^VITE_BE_BASE_URL=http://localhost:9000$' "$REPO/.env.local" \
  || { echo "refusing: .env.local VITE_BE_BASE_URL is not http://localhost:9000" >&2; exit 2; }
grep -q '^VITE_CLERK_PUBLISHABLE_KEY=pk_test_' "$REPO/.env.local" \
  || { echo "refusing: .env.local Clerk key is not a dev (pk_test_) key" >&2; exit 2; }
command -v agent-browser >/dev/null || { echo "agent-browser is not installed" >&2; exit 2; }
[[ -x "$VAULT_SCRIPTS/up.sh" ]] || { echo "vault verify skill not found at $VAULT_SCRIPTS" >&2; exit 2; }

if [[ -f "$STATE/vite.pid" ]] && kill -0 "$(cat "$STATE/vite.pid")" 2>/dev/null; then
  echo "already up (vite pid $(cat "$STATE/vite.pid")). Run down.sh first for a fresh instance."; exit 0
fi
if lsof -nP -iTCP:"$APP_PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "port $APP_PORT is held by a process this skill did not start:" >&2
  lsof -nP -iTCP:"$APP_PORT" -sTCP:LISTEN >&2
  echo "the API only accepts tokens from $APP, so verification needs this port. Ask the owner to stop it." >&2; exit 1
fi

export VERIFY_LABEL="${1:-}"
[[ -n "$VERIFY_LABEL" ]] || { echo "usage: up.sh <feature>, such as auth or hifi-screens; it names the evidence folder" >&2; exit 2; }

mkdir -p "$STATE"
EV="$(evidence_dir)"

# 1. API. Reuse a healthy vault verify instance; otherwise start one and remember we own it.
if vault doctor.sh >/dev/null 2>&1; then
  echo no > "$STATE/vault_owned"; echo "reusing running vault verify instance"
else
  vault up.sh
  echo yes > "$STATE/vault_owned"
fi

# 2. Frontend. Process env beats .env.local, so a variable passed here (see the idle-lock phase of auth.sh) never
#    touches the tracked file. Extra variables come from the VITE_* names in this script's env.
vite_start vite.log || exit 1

# 3. Browser. A fresh session means no Clerk cookies and no service worker from earlier runs.
browser_fresh

echo "up: app=$APP api=$API browser-session=$AB_SESSION vite-pid=$(cat "$STATE/vite.pid") vault-owned=$(cat "$STATE/vault_owned") evidence=$EV"
