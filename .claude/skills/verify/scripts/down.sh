#!/usr/bin/env bash
# Tear down only what up.sh started. Evidence is kept.
source "$(dirname "$0")/lib.sh"
set +e

net_fail_stop
ab close >/dev/null 2>&1 && echo "closed browser session $AB_SESSION"

if [[ -f "$STATE/vite.pid" ]]; then
  pid="$(cat "$STATE/vite.pid")"
  kill "$pid" 2>/dev/null && echo "stopped vite pid $pid"
  for _ in $(seq 1 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
fi

if [[ "$(cat "$STATE/vault_owned" 2>/dev/null)" == yes ]]; then
  "$VAULT_SCRIPTS/down.sh"
else
  echo "left vault API running (this run did not start it)"
fi

ev="$(cat "$STATE/evidence_dir" 2>/dev/null)"
rm -rf "$STATE"
[[ -n "$ev" ]] && echo "evidence kept: $ev"
exit 0
