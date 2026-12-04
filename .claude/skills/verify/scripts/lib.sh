set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
STATE="$REPO/.verify/state"
EVIDENCE_ROOT="$REPO/.verify/evidence"

VAULT_REPO="$(cd "$REPO/../vault" && pwd)"
VAULT_SCRIPTS="$VAULT_REPO/.claude/skills/verify/scripts"

APP_PORT=5173
APP="http://localhost:${APP_PORT}"
API="http://localhost:9000"
AB_SESSION="vaultfe-verify"

# Clerk test emails (+clerk_test) skip real email; the dev instance accepts this fixed code.
CLERK_TEST_CODE=424242
VERIFY_THROWAWAY_MASTER_PASSWORD='lantern-orbit-velvet-quartz-7'
email_for() { echo "vault-verify-$1+clerk_test@example.com"; }

ab() { agent-browser --session "$AB_SESSION" "$@"; }

evidence_dir() {
  if [[ ! -f "$STATE/evidence_dir" ]]; then
    mkdir -p "$STATE"
    # <date>_<time>_<branch>_<label>, so a folder says which PR and feature it verified.
    local branch label
    branch="$(git -C "$REPO" branch --show-current 2>/dev/null | tr '/' '-')"
    label="${VERIFY_LABEL:-$(basename "$0" .sh)}"
    local d="$EVIDENCE_ROOT/$(date +%Y-%m-%d_%H%M)_${branch:-detached}_${label// /-}"
    mkdir -p "$d"; echo "$d" > "$STATE/evidence_dir"
  fi
  cat "$STATE/evidence_dir"
}

# wait_js <js-expression> [timeout_seconds]: poll until the page expression is true.
wait_js() {
  local expr="$1" t="${2:-20}" i
  for ((i = 0; i < t * 4; i++)); do
    [[ "$(ab eval "Boolean($expr)" 2>/dev/null)" == true ]] && return 0
    sleep 0.25
  done
  echo "timed out after ${t}s waiting for: $expr" >&2; return 1
}

JS_DASHBOARD_READY='document.querySelector("h1")?.innerText === "Vault" && !document.querySelector(".animate-spin") && location.pathname === "/" && document.querySelector("button.rounded-full") && !document.querySelector("button.rounded-full").disabled'
JS_SIGNIN_FORM='!!document.querySelector("input[name=identifier]")'
js_signed_in_as() { echo "window.Clerk?.user?.primaryEmailAddress?.emailAddress === \"$(email_for "$1")\""; }

body_text() { ab eval 'document.body.innerText' | jq -r .; }

shot() { ab screenshot "$(evidence_dir)/$1.png" >/dev/null && echo "$(evidence_dir)/$1.png"; }

# Vault's scripts read their own REPO from BASH_SOURCE, so run them as separate processes.
vault() { "$VAULT_SCRIPTS/$1" "${@:2}"; }
