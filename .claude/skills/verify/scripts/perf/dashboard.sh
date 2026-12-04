#!/usr/bin/env bash
# Dashboard open to first list render under CPU throttling, in the verify browser. The
# browser must be signed in as the user who owns the items, with the vault unlocked and
# the dashboard showing.
#
#   dashboard.sh <label> <expected-tiles> [runs=7] [rate=4]
#
# Writes <evidence>/perf-<label>.json and exits 3 when the tile count is not the expected.
source "$(dirname "$0")/../lib.sh"
label="${1:?label}"; expected="${2:?expected tiles}"; runs="${3:-7}"; rate="${4:-4}"
wait_js "$JS_DASHBOARD_READY" 30
port="$(ab get cdp-url | sed 's#.*:\([0-9]*\)/devtools.*#\1#')"
echo "load: $(uptime | sed 's/.*load averages*: //')  cores: $(sysctl -n hw.ncpu)"
node "$(dirname "$0")/dashboard.mjs" "$port" "$expected" "$runs" "$rate" | tee "$(evidence_dir)/perf-$label.json"
