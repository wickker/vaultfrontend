#!/usr/bin/env bash
# Read-only health check. Exit 0 means the instance is worth driving.
source "$(dirname "$0")/lib.sh"
set +e
ok=0
check() { if eval "$2" >/dev/null 2>&1; then echo "ok   $1"; else echo "FAIL $1"; ok=1; fi; }

pid="$(cat "$STATE/vite.pid" 2>/dev/null)"
check "vite pid file present and alive"            "[[ -n '$pid' ]] && kill -0 '$pid'"
check "port $APP_PORT owned by our vite pid"       "lsof -nP -t -iTCP:$APP_PORT -sTCP:LISTEN | grep -qx '$pid'"
check "$APP serves the dev client or a build"      "curl -sf $APP/ | grep -qE '/@vite/client|/assets/index-'"
check ".env.local points at $API with a pk_test key" "grep -q '^VITE_BE_BASE_URL=$API\$' '$REPO/.env.local' && grep -q '^VITE_CLERK_PUBLISHABLE_KEY=pk_test_' '$REPO/.env.local'"
check "browser session $AB_SESSION is on $APP"     "[[ \$(agent-browser --session $AB_SESSION get url) == $APP/* ]]"
echo "--- vault API (its own doctor):"
"$VAULT_SCRIPTS/doctor.sh" | sed 's/^/     /'
[[ ${PIPESTATUS[0]} == 0 ]] || ok=1
exit $ok
