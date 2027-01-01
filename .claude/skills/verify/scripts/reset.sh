#!/usr/bin/env bash
# Put both test users back to "never signed in" without restarting anything: delete their
# records, record types, items, categories and key bundles from the verify Postgres, drop the recovery keys
# a journey saved, and reload the browser. It replaces down.sh then up.sh between journeys that
# need a fresh API database. The API, Postgres and vite keep running.
#
# It only ever touches the container vault's verify skill creates (vault-verify-pg, on a
# throwaway volume), and only the two test users' rows. Never point it at another database.
source "$(dirname "$0")/lib.sh"

PG=vault-verify-pg
docker inspect -f '{{.State.Running}}' "$PG" 2>/dev/null | grep -qx true \
  || { echo "refusing: container $PG is not running; run up.sh" >&2; exit 2; }
ids="$(vault token.sh ensure-users)"
UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"
[[ "$UA" == user_* && "$UB" == user_* ]] || { echo "refusing: unexpected Clerk ids '$ids'" >&2; exit 2; }

# One transaction, children first. Rows of any other user are not matched.
docker exec -i "$PG" psql -v ON_ERROR_STOP=1 -q -U vault -d vault <<SQL >/dev/null
begin;
delete from records where item_id in (select id from items where clerk_user_id in ('$UA', '$UB'));
delete from record_types where clerk_user_id in ('$UA', '$UB');
delete from items where clerk_user_id in ('$UA', '$UB');
delete from categories where clerk_user_id in ('$UA', '$UB');
delete from user_keys where clerk_user_id in ('$UA', '$UB');
commit;
SQL

rm -f "$STATE"/recovery-*.txt "$STATE"/manifest-*.json
# A page that was open keeps the old user's query cache and vault key in memory.
if [[ "$(ab get url 2>/dev/null)" == "$APP"/* ]]; then ab open "$APP/" >/dev/null; wait_js "window.Clerk?.loaded" 20 || true; fi

left="$(docker exec "$PG" psql -U vault -d vault -tAc "select (select count(*) from items where clerk_user_id in ('$UA','$UB')) + (select count(*) from categories where clerk_user_id in ('$UA','$UB')) + (select count(*) from user_keys where clerk_user_id in ('$UA','$UB')) + (select count(*) from record_types where clerk_user_id in ('$UA','$UB')) + (select count(*) from records where item_id in (select id from items where clerk_user_id in ('$UA','$UB')))")"
[[ "$left" == 0 ]] || { echo "reset left $left rows" >&2; exit 1; }
echo "reset: A and B have no keys, categories, items, records or record types"
