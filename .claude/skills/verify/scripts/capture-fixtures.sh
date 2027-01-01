#!/usr/bin/env bash
# Captures one real response per API call the frontend parses, from the running
# local API as test user A, into src/@types/fixtures/. Run it on a fresh API
# database after up.sh. Names and values are random base64, never real data.
# The unit test in src/services/responses.test.ts feeds each file to its schema.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../../.." && pwd)"
API_SH="$ROOT/../vault/.claude/skills/verify/scripts/api.sh"
OUT="$ROOT/src/@types/fixtures"
mkdir -p "$OUT"
b64() { openssl rand "$1" | openssl base64 -A; }

# call <file> <status> METHOD PATH [JSON]: asserts the status, saves the body.
call() {
  local file="$1" want="$2" r; shift 2
  r="$("$API_SH" a good "$@")"
  [[ "${r%% *}" == "$want" ]] || { echo "FAIL $file: got ${r%% *}, want $want: $r" >&2; exit 1; }
  jq -S . <<<"${r#* }" > "$OUT/$file.json"
  echo "ok $file"
}

VERIFIER="$(b64 32)"
BUNDLE="$(jq -cn --arg s "$(b64 16)" --arg p "$(b64 60)" --arg r "$(b64 60)" \
  '{version:1,kdf_params:{algorithm:"argon2id",memory_kib:19456,iterations:2,parallelism:1},kdf_salt:$s,wrapped_key_password:$p,wrapped_key_recovery:$r}')"
call keys-created 201 POST /keys "$BUNDLE"
call keys-read 200 GET /keys
"$API_SH" a good PUT /keys/verifier "{\"verifier\":\"$VERIFIER\"}" >/dev/null
call keys-password-updated 200 PUT /keys/password "$(jq -cn --arg s "$(b64 16)" --arg p "$(b64 60)" --arg v "$VERIFIER" \
  '{kdf_params:{algorithm:"argon2id",memory_kib:47104,iterations:3,parallelism:1},kdf_salt:$s,wrapped_key_password:$p,verifier:$v}')"

# A category in the palette and one the palette doesn't hold: the API stores any color.
call category-created 201 POST /categories "$(jq -cn --arg n "$(b64 48)" '{name:$n,color:"#F4C578",enc_version:2}')"
CAT="$(jq -r .id "$OUT/category-created.json")"
call category-off-palette-created 201 POST /categories "$(jq -cn --arg n "$(b64 48)" '{name:$n,color:"#fff",enc_version:2}')"
call category-updated 200 PUT "/categories/$CAT" "$(jq -cn --arg n "$(b64 48)" '{name:$n,color:"#54856B",enc_version:2}')"
call categories-list 200 GET /categories

call item-created 201 POST /items "$(jq -cn --arg n "$(b64 100)" --argjson c "$CAT" '{name:$n,category_id:$c,enc_version:2}')"
ITEM="$(jq -r .id "$OUT/item-created.json")"
call item-updated 200 PUT "/items/$ITEM" "$(jq -cn --arg n "$(b64 100)" --argjson c "$CAT" '{name:$n,category_id:$c,enc_version:2}')"
call items-list 200 GET '/items?order_by=name_asc'

call record-created 201 POST /records "$(jq -cn --arg n "$(b64 40)" --arg v "$(b64 64)" --argjson i "$ITEM" '{name:$n,value:$v,item_id:$i,enc_version:2}')"
REC="$(jq -r .id "$OUT/record-created.json")"
# A type of the user's own, so the update and the list carry a record_type that isn't null.
call record-type-created 201 POST /record-types "$(jq -cn --arg n "$(b64 48)" '{name:$n,is_hidden:true,enc_version:2}')"
TYPE="$(jq -r .id "$OUT/record-type-created.json")"
call record-type-updated 200 PUT "/record-types/$TYPE" "$(jq -cn --arg n "$(b64 48)" '{name:$n,is_hidden:false,enc_version:2}')"
call record-updated 200 PUT "/records/$REC" "$(jq -cn --arg n "$(b64 40)" --arg v "$(b64 64)" --argjson t "$TYPE" '{name:$n,value:$v,record_type_id:$t,enc_version:2}')"
call records-by-item 200 GET "/records?itemId=$ITEM"
call record-types-list 200 GET /record-types
