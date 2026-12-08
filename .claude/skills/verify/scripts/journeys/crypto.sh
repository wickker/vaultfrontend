#!/usr/bin/env bash
# Wire check and perf probe for src/crypto. A generated key bundle goes through the real
# API (POST, GET, unwrap with the module), then the unwrap is timed in the browser at 1x
# and 4x CPU throttling. Needs an empty user_keys row for A: run down.sh and up.sh first.
source "$(dirname "$0")/../lib.sh"
EV="$(evidence_dir)"; OUT="$EV/crypto.txt"; : > "$OUT"
log() { echo "$*" | tee -a "$OUT"; }
MEM="${1:-19456}"
W="$(mktemp -d)"; export WIRE_DIR="$W"
cd "$REPO"

log "== wire check as user A"
npx vite-node "$(dirname "$0")/../crypto/wire.ts" gen 2>&1 | { grep -v '🍀' || true; }
sent="$(jq -c --rawfile v "$W/verifier.txt" '. + {verifier: $v}' "$W/bundle.json")"
log "POST: $(vault api.sh a good POST /keys "$sent")"
got="$(vault api.sh a good GET /keys)"; log "GET:  $got"
[[ "${got%% *}" == 200 ]] || { log "== result: FAIL (GET status)"; exit 1; }
sed 's/^[0-9]* //' <<<"$got" | jq -c 'select(.has_verifier == true) | del(.has_verifier)' > "$W/get.json"
python3 -c "import json,sys;sys.exit(0 if json.load(open('$W/bundle.json'))==json.load(open('$W/get.json')) else 1)" \
  && log "GET equals the sent bundle and reports has_verifier true" || { log "== result: FAIL (GET differs)"; exit 1; }
npx vite-node "$(dirname "$0")/../crypto/wire.ts" check 2>&1 | { grep -v '🍀' || true; } | tee -a "$OUT"

log "== unwrap time in the browser, memory_kib=$MEM"
port="$(ab get cdp-url | sed 's#.*:\([0-9]*\)/devtools.*#\1#')"
node "$(dirname "$0")/../crypto/perf.mjs" "$port" "$MEM" | tee -a "$OUT"
log "== result: done (read the medians against the 3000 ms limit)"
