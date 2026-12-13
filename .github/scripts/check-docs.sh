#!/usr/bin/env bash
set -euo pipefail

BASE="${1:-origin/main}"
cd "$(git rev-parse --show-toplevel)"

MB="$(git merge-base "$BASE" HEAD)"
CHANGED="$( { git diff --name-only "$MB"; git ls-files --others --exclude-standard; } | sort -u)"

FEATURES_RE='\.claude/skills/verify/features'
FEATURES_DIR='.claude/skills/verify/features'

missing=()
rule() {
  local trigger="$1" doc="$2" message="$3"
  if grep -Eq "$trigger" <<<"$CHANGED" && ! grep -Eq "$doc" <<<"$CHANGED"; then
    missing+=("$message")
  fi
}

rule "^src/(@types/|services/index\.ts$)" "^$FEATURES_RE/" "API calls or shapes changed: update the feature files for the resources you changed ($FEATURES_DIR/)"
rule "^src/utils/constants/enums\.ts$" "^$FEATURES_RE/" "Routes or enums changed: update the feature files whose paths change ($FEATURES_DIR/)"
rule "^src/(components/Main/(index\.tsx|Login/)|components/Profile/|components/commons/AuthRequired/|App\.tsx$)" "^$FEATURES_RE/auth\.md$" "Sign-in, sign-out or route guards changed: update $FEATURES_DIR/auth.md"
rule "^src/(hooks/useTokenInterceptor\.ts|utils/constants/queryKeys\.ts)$" "^$FEATURES_RE/cross-user-isolation\.md$" "Auth header or query keys changed: update $FEATURES_DIR/cross-user-isolation.md"
rule "^src/(components/Main/Dashboard/|hooks/queries/useItem\.ts$)" "^$FEATURES_RE/items\.md$" "Items changed: update $FEATURES_DIR/items.md"
rule "^src/(components/Item/|hooks/queries/useRecord\.ts$)" "^$FEATURES_RE/records\.md$" "Records changed: update $FEATURES_DIR/records.md"
rule "^src/(components/Categories/|hooks/queries/useCategory\.ts$)" "^$FEATURES_RE/categories\.md$" "Categories changed: update $FEATURES_DIR/categories.md"
rule "^(src/configs/index\.ts|\.env\.local|\.env\.production)$" "^CLAUDE\.md$" "Env config changed: update the Env section of CLAUDE.md"
rule "^(package\.json|vite\.config\.ts)$" "^(README|CLAUDE)\.md$" "Commands or build config changed: update README.md and CLAUDE.md"
rule "^\.claude/skills/verify/scripts/" "^\.claude/skills/verify/SKILL\.md$" "Verify scripts changed: update .claude/skills/verify/SKILL.md"

if [[ ${#missing[@]} -eq 0 ]]; then
  echo "docs check: ok"
  exit 0
fi

if grep -Eqi '^[[:space:]]*Docs:[[:space:]]*none,[[:space:]]*[^[:space:]]' <<<"${PR_BODY:-}"; then
  echo "docs check: skipped by 'Docs: none' in the PR description. Would have asked for:"
  printf '  - %s\n' "${missing[@]}"
  exit 0
fi

echo "docs check: FAILED. This change touches code that these docs describe:"
printf '  - %s\n' "${missing[@]}"
echo
echo "Update them in this PR. If none of them needs a change, add a line"
echo "'Docs: none, <reason>' to the PR description."
exit 1
