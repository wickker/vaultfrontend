#!/usr/bin/env bash
# PR 15 live check. A test user's version 1 categories, items and records are inserted with psql
# before key setup (the API refuses every version 1 write). The user then finishes setup in the browser,
# lands on /migrate, and every row must end as version 2 with the same names and values.
#
#   migration.sh clean    A: one uninterrupted run. Progress rises while /migration/status falls,
#                         and no write carries plaintext.
#   migration.sh resume   B: the tab reloads partway through. The next unlock finishes the rest with
#                         no duplicate and no changed value. A forced local compare failure
#                         on one record is skipped and listed, its row untouched. The next unlock
#                         with no failure forced upgrades it.
#   migration.sh lock     C: the vault locks mid-run (idle lock). The run must write nothing after the
#                         lock, even with a slow decrypt in flight. After unlocking the run resumes and
#                         ends at total 0 with every value byte-identical to the seed. Needs
#                         VITE_AUTO_LOCK_SECONDS=5 in .env.local and a vite restart (see keys-autolock.sh),
#                         a fresh database, and only user A. Not part of "all", which needs the default.
#   migration.sh          clean then resume, A then B, on one database.
#
# Needs a fresh API database (down.sh, up.sh), because the users must have no key bundle.
# The compare failure is forced from the page: the journey wraps SubtleCrypto.decrypt so one
# record's value opens wrong while the URL is /migrate. It also adds a delay per decrypt on /migrate
# so the run is long enough to interrupt. Neither is in the app.
source "$(dirname "$0")/../lib.sh"
S="$(dirname "$0")/.."
MODE="${1:-all}"
[[ "$MODE" == clean || "$MODE" == resume || "$MODE" == lock || "$MODE" == all ]] || { sed -n '2,22p' "$0"; exit 1; }
EV="$(evidence_dir)"; OUT="$EV/migration.txt"; : > "$OUT"
fail=0
log() { echo "$*" | tee -a "$OUT"; }
die() { log "SETUP FAIL: $*"; log "== result: FAIL"; exit 1; }
check() { if eval "$2"; then log "  ok: $1"; else log "  FAIL: $1"; fail=1; fi; }
db() { docker exec vault-verify-pg psql -U vault -d vault -tAc "$1"; }
js() { ab eval "$1" | jq -r .; }
tile_names() { js '[...document.querySelectorAll("div.grid[class*=\"h-[80px]\"] p.font-semibold")].map(p => p.innerText).sort().join("|")'; }
waitfor_text() { wait_js "document.body.innerText.includes($(jq -Rn --arg t "$1" '$t'))" "${2:-20}" || die "text never showed: $1"; }
status_total() { vault api.sh "$1" good GET /migration/status | sed 's/^[0-9]* //' | jq -r .total; }
status_line() { vault api.sh "$1" good GET /migration/status; }
v1_count() { db "select (select count(*) from categories where clerk_user_id='$1' and enc_version=1 and deleted_at is null)+(select count(*) from items where clerk_user_id='$1' and enc_version=1 and deleted_at is null)+(select count(*) from records r join items i on i.id=r.item_id where i.clerk_user_id='$1' and r.enc_version=1 and r.deleted_at is null)"; }
v2_count() { db "select (select count(*) from categories where clerk_user_id='$1' and enc_version=2 and deleted_at is null)+(select count(*) from items where clerk_user_id='$1' and enc_version=2 and deleted_at is null)+(select count(*) from records r join items i on i.id=r.item_id where i.clerk_user_id='$1' and r.enc_version=2 and r.deleted_at is null)"; }
all_rows() { db "select (select count(*) from categories where clerk_user_id='$1')+(select count(*) from items where clerk_user_id='$1')+(select count(*) from records r join items i on i.id=r.item_id where i.clerk_user_id='$1')"; }
progress() { js 'JSON.stringify((() => { const p = document.querySelector("[role=progressbar]"); return p && { label: p.getAttribute("aria-label"), now: +p.getAttribute("aria-valuenow"), max: +p.getAttribute("aria-valuemax") } })())'; }
# The API refuses every version 1 write, so seed version 1 rows with SQL, as vault's own migration.sh does.
sq() { printf %s "${1//\'/\'\'}"; }
sql_seed() { db "insert into $1 ($2) values ($3) returning id" | head -1; }

# hooks <delay_ms> <value-to-open-wrong or empty> [anywhere]: only while the path is /migrate,
# unless the third argument is "anywhere" (the lock scenario, where the path leaves /migrate).
hooks() {
  ab eval "(() => { const orig = window.__vtOrig || SubtleCrypto.prototype.decrypt; window.__vtOrig = orig; const delay = $1; const force = $(jq -Rn --arg v "$2" '$v'); const anywhere = $([[ "${3:-}" == anywhere ]] && echo true || echo false); SubtleCrypto.prototype.decrypt = async function (...a) { const out = await orig.apply(this, a); if (location.pathname !== '/migrate' && !anywhere) return out; await new Promise((r) => setTimeout(r, delay)); if (force && new TextDecoder().decode(out) === force) { const b = new Uint8Array(out.slice(0)); b[0] ^= 1; return b.buffer } return out }; return 'hooks on' })()" | jq -r .
}

SPECIAL='é ☕ "q" <b>&</b>'
BIG="$(printf 'long-%.0s' $(seq 1 60))"

# seed <user> <manifest-file> <cats> <items-per-cat> <records-per-item> <force-record: 0|1>
seed() {
  local u="$1" mf="$2" ncat="$3" nitem="$4" nrec="$5" force="$6" c i r r2 cid iid uid
  [[ "$u" == a ]] && uid="$UA" || uid="$UB"
  local types=(Username Email Address Birthday Key Secret)
  local cats='[]' items='[]'
  for ((c = 1; c <= ncat; c++)); do
    local cname="fe-mig-cat$c-$E $SPECIAL" color="#BF5268"
    cid="$(sql_seed categories 'name, color, clerk_user_id, enc_version' "'$(sq "$cname")', '$color', '$uid', 1")"; log "[sql] category $c: id $cid"
    [[ "$cid" =~ ^[0-9]+$ ]] || die "category seed failed"
    cats="$(jq -c --arg n "$cname" --arg c "$color" '. + [{name:$n,color:$c}]' <<<"$cats")"
    for ((i = 1; i <= nitem; i++)); do
      local iname="fe-mig-item$c.$i-$E $SPECIAL" recs='[]'
      iid="$(sql_seed items 'name, clerk_user_id, category_id, enc_version' "'$(sq "$iname")', '$uid', $cid, 1")"
      [[ "$iid" =~ ^[0-9]+$ ]] || die "item seed failed"
      for ((r = 1; r <= nrec; r++)); do
        local rt="${types[$(((r - 1) % 6))]}" rv="fe-mig-val$c.$i.$r-$E $SPECIAL"
        [[ $r == 1 ]] && rv="$rv $BIG"
        [[ $force == 1 && $c == 1 && $i == 1 && $r == 2 ]] && { rt=Secret; rv="$FORCE_VALUE"; }
        r2="$(sql_seed records 'name, value, item_id, enc_version' "'$rt', '$(sq "$rv")', $iid, 1")"
        [[ "$r2" =~ ^[0-9]+$ ]] || die "record seed failed"
        [[ "$rv" == "$FORCE_VALUE" ]] && { FORCE_ID="$r2"; FORCE_ITEM="$iid"; }
        recs="$(jq -c --arg n "$rt" --arg v "$rv" '. + [{name:$n,value:$v}]' <<<"$recs")"
      done
      items="$(jq -c --arg n "$iname" --arg c "$cname" --argjson r "$recs" '. + [{name:$n,category:$c,records:$r}]' <<<"$items")"
    done
  done
  jq -n --argjson c "$cats" --argjson i "$items" '{categories:$c,items:$i}' > "$mf"
  log "[seed] $u: $(jq -c '{categories:(.categories|length), items:(.items|length), records:([.items[].records|length]|add)}' "$mf")"
}

check_rows() { # check_rows <user> <manifest> <expected v1>
  local out; out="$(cd "$S/migration" && "$REPO/node_modules/.bin/vite-node" check-rows.ts "$1" "$2" "$3" 2>&1)"; local rc=$?
  log "  [check-rows] $(tail -n 3 <<<"$out" | tr '\n' ' ')"
  return $rc
}

needles() { jq -r '[.items[] | .name, (.records[] | .value)] | map(split(" ")[0]) | unique | .[]' "$1"; }

ui_values() { # open each item named in the manifest and require every record name and value on the page
  local mf="$1" n idx name okall=1
  n="$(jq '.items | length' "$mf")"
  for idx in "${@:2}"; do
    name="$(jq -r ".items[$idx].name" "$mf")"
    ab find text "$name" click >/dev/null; wait_js 'location.pathname.startsWith("/items/")' 10 || die "item $idx did not open"
    wait_js '!document.querySelector(".animate-spin")' 20; sleep 0.5
    local page; page="$(body_text)"
    grep -qF -- "$name" <<<"$page" || okall=0
    while IFS=$'\t' read -r rn rv; do
      grep -qF -- "${rn}" <<<"$page" || okall=0
      grep -qF -- "$rv" <<<"$page" || { [[ "$rn" == Password || "$rn" == Pin ]] || okall=0; }
    done < <(jq -r ".items[$idx].records[] | [.name, .value] | @tsv" "$mf")
    shot "$USERTAG-item-$idx" >/dev/null
    ab eval 'document.querySelector("h1").parentElement.querySelector("button").click()' >/dev/null
    wait_js "$JS_DASHBOARD_READY" 20 || die "dashboard did not reopen"
  done
  [[ $okall == 1 ]]
}

E="$(date +%s)"
FORCE_VALUE="fe-mig-FORCEFAIL-$E-value"
ids="$(vault token.sh ensure-users)"; UA="$(sed 's/.*a=\([^ ]*\).*/\1/' <<<"$ids")"; UB="$(sed 's/.*b=\([^ ]*\).*/\1/' <<<"$ids")"

reset_browser_user() { "$S/signout.sh" | tee -a "$OUT"; }

scenario_clean() {
  local u=a U="$UA" mf="$EV/migration-a-manifest.json" USERTAG=a
  [[ "$(db "select count(*) from user_keys where clerk_user_id='$U'")$(db "select count(*) from categories where clerk_user_id='$U'")" == 00 ]] || die "A already has keys or categories; run down.sh and up.sh for a fresh database"
  log "== clean: A has version 1 data inserted with psql, then finishes setup"
  reset_browser_user
  "$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
  seed a "$mf" 2 2 2 0
  log "== clean: v5.sql gives A a version 1 Default, as it did for owners whose items pointed at another user's category"
  local foreign item0
  foreign="$(db "insert into categories (name, color, clerk_user_id, enc_version) values ('fe-mig-foreign-$E', '#000000', 'user_fe_mig_foreign', 1) returning id" | head -1)"
  item0="$(db "select id from items where clerk_user_id='$U' order by id limit 1")"
  db "update items set category_id=$foreign where id=$item0" >/dev/null
  docker exec -i vault-verify-pg psql -U vault -d vault -v ON_ERROR_STOP=1 -q < "$VAULT_REPO/db/schemas/v5.sql" >/dev/null || die "v5.sql failed"
  check "v5.sql gave A a version 1 Default and repointed the item (item $item0 now in $(db "select name from categories where id=(select category_id from items where id=$item0)"))" '[[ "$(db "select c.name||c.enc_version||c.clerk_user_id from items i join categories c on c.id=i.category_id where i.id=$item0")" == "Default1$U" ]]'
  jq '.categories += [{name:"Default",color:"#F4C578"}] | .items[0].category = "Default"' "$mf" > "$mf.tmp" && mv "$mf.tmp" "$mf"
  local total; total="$(jq '(.categories|length) + (.items|length) + ([.items[].records|length]|add)' "$mf")"
  check "the API counts $total version 1 rows for A before setup" '[[ "$(status_total a)" == "$total" ]]'
  log "[api] status before: $(status_line a)"
  local rows0; rows0="$(all_rows "$U")"
  ab network har start --content text >/dev/null
  wait_js 'location.pathname === "/setup"' 20 || die "A is not on /setup"
  hooks 250 "" | tee -a "$OUT"
  "$S/setup.sh" a --no-wait | tee -a "$OUT"
  wait_js 'location.pathname === "/migrate" && document.querySelector("h1")?.innerText === "Upgrading your encryption"' 30 || die "A did not land on /migrate"
  shot a-01-migrating >/dev/null
  check "the progress bar is labelled Records upgraded and its max is $total" '[[ "$(progress)" == *"\"label\":\"Records upgraded\""* && "$(progress)" == *"\"max\":$total"* ]]'
  local samples="" stat="" last=-1 rising=1 falling=1 prevstat=999999 k
  for k in 1 2 3 4 5 6; do
    sleep 1
    local p; p="$(progress)"; [[ "$p" == null ]] && break
    local now; now="$(jq -r .now <<<"$p")"; local st; st="$(status_total a)"
    samples="$samples $now"; stat="$stat $st"
    (( now >= last )) || rising=0; last=$now
    (( st <= prevstat )) || falling=0; prevstat=$st
  done
  log "[samples] aria-valuenow:$samples ; /migration/status total:$stat"
  check "aria-valuenow never fell while it ran" '[[ $rising == 1 ]]'
  check "/migration/status total never rose while it ran" '[[ $falling == 1 ]]'
  wait_js "$JS_DASHBOARD_READY" 90 || die "the dashboard did not open after the migration"
  shot a-02-dashboard-after >/dev/null
  check "no stop at an Upgrade finished screen when nothing was skipped" '[[ "$(js "location.pathname")" == "/" ]]'
  check "DB: every one of A's rows is version 2" '[[ "$(v1_count "$U")" == 0 && "$(v2_count "$U")" == "$total" ]]'
  check "DB: no row was added or removed ($rows0 rows)" '[[ "$(all_rows "$U")" == "$rows0" ]]'
  check "/migration/status reads total 0" '[[ "$(status_total a)" == 0 ]]'
  log "[api] status after: $(status_line a)"
  check "DB: the Default is now version 2 with a sealed name, and the foreign category is untouched" '[[ "$(db "select enc_version||(name <> '"'Default'"')::text from categories where clerk_user_id='"'$U'"' and color='"'#F4C578'"'")" == "2true" && "$(db "select enc_version||name from categories where id=$foreign")" == "1fe-mig-foreign-$E" ]]'
  check "the dashboard shows the same item names" '[[ "$(tile_names)" == "$(jq -r "[.items[].name] | sort | join(\"|\")" "$mf")" ]]'
  check "each item page shows the same record names and values" 'ui_values "$mf" 0 1 2 3'
  check "outside check: every row opens with the vault key to the seeded name and value" 'check_rows a "$mf" 0'
  ab network har stop "$EV/migration-a.har" >/dev/null
  check_wire "$EV/migration-a.har" "$mf" "$total"
  hunt_leaks "$mf"
  check "/migrate is not reached again after a reload and unlock" 'reload_unlock a && [[ "$(js "location.pathname")" == "/" ]]'
  reset_browser_user
}

check_wire() { # check_wire <har> <manifest> <expected PUTs>
  local har="$1" mf="$2" want="$3" bad puts bodies n
  puts="$(jq '[.log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/(categories|items|records)/")))] | length' "$har")"
  bad="$(jq '[.log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/(categories|items|records)/"))) | .request.postData.text | fromjson | select(.enc_version != 2)] | length' "$har")"
  posts="$(jq '[.log.entries[] | select(.request.method == "POST" and (.request.url | test("/protected/(categories|items|records)")))] | length' "$har")"
  check "the HAR holds $want PUTs (one per row, no repeats): $puts" '[[ "$puts" == "$want" ]]'
  check "every PUT is enc_version 2 (bad: $bad)" '[[ "$bad" == 0 ]]'
  check "the migration sent no POST (no duplicate rows): $posts" '[[ "$posts" == 0 ]]'
  bodies="$(jq -r '.log.entries[] | select(.request.method == "PUT" or .request.method == "POST") | .request.postData.text // empty' "$har")"
  while read -r n; do
    grep -qF -- "$n" <<<"$bodies" && { log "  FAIL: a write body holds $n"; fail=1; }
  done < <(needles "$mf")
  log "  every write body checked against $(needles "$mf" | wc -l | tr -d ' ') needles"
  check "no PUT URL is the same row twice" '[[ "$(jq -r "[.log.entries[] | select(.request.method == \"PUT\" and (.request.url | test(\"/protected/(categories|items|records)/\"))) | .request.url] | length - (unique | length)" "$har")" == 0 ]]'
}

hunt_leaks() { # console, storage, toasts and the URL hold no plaintext
  local mf="$1" n cons store
  cons="$(ab console 2>&1)"
  store="$(ab eval '(async () => { const out = { l: { ...localStorage }, s: { ...sessionStorage }, c: document.cookie, i: [] }; for (const { name } of await indexedDB.databases()) out.i.push(name); return JSON.stringify(out) })()' | jq -r .)"
  while read -r n; do
    grep -qF -- "$n" <<<"$cons" && { log "  FAIL: console holds $n"; fail=1; }
    grep -qF -- "$n" <<<"$store" && { log "  FAIL: storage holds $n"; fail=1; }
  done < <(needles "$mf")
  log "  console and storage checked against $(needles "$mf" | wc -l | tr -d ' ') needles; storage: $(jq -c '{local: (.l | keys), session: (.s | keys), idb: .i}' <<<"$store")"
  check "the URL carries no plaintext" '[[ "$(ab get url)" != *fe-mig* ]]'
}

reload_unlock() {
  ab reload >/dev/null; sleep 1
  "$S/unlock.sh" "$1" >/dev/null || die "$1 could not unlock after a reload"
  wait_js "$JS_DASHBOARD_READY" 30
}

scenario_resume() {
  local u=b U="$UB" mf="$EV/migration-b-manifest.json" USERTAG=b
  [[ "$(db "select count(*) from user_keys where clerk_user_id='$U'")$(db "select count(*) from categories where clerk_user_id='$U'")" == 00 ]] || die "B already has keys or categories; run down.sh and up.sh for a fresh database"
  log "== resume: B has version 1 data inserted with psql (one record is forced to fail its compare), then finishes setup"
  reset_browser_user
  "$S/signin.sh" b --no-setup | tee -a "$OUT" || die "sign-in as B"
  seed b "$mf" 2 3 4 1
  local total; total="$(jq '(.categories|length) + (.items|length) + ([.items[].records|length]|add)' "$mf")"
  check "the API counts $total version 1 rows for B before setup" '[[ "$(status_total b)" == "$total" ]]'
  local rows0; rows0="$(all_rows "$U")"
  ab network har start --content text >/dev/null
  wait_js 'location.pathname === "/setup"' 20 || die "B is not on /setup"
  hooks 300 "$FORCE_VALUE" | tee -a "$OUT"
  "$S/setup.sh" b --no-wait | tee -a "$OUT"
  wait_js 'location.pathname === "/migrate"' 30 || die "B did not land on /migrate"
  shot b-01-migrating >/dev/null

  log "== resume: reload the tab partway through"
  local k=0 mid1 mid2
  until (( $(v2_count "$U") >= 4 && $(v1_count "$U") >= 6 )); do
    sleep 0.2; k=$((k + 1)); (( k < 300 )) || die "never caught the run partway"
  done
  mid1="$(v2_count "$U")"; shot b-02-before-reload >/dev/null
  ab network har stop "$EV/migration-b-run1.har" >/dev/null
  ab reload >/dev/null; sleep 1
  mid2="$(v2_count "$U")"
  log "[db] version 2 rows at the reload: $mid1 (then $mid2 once the in-flight write landed), version 1 rows left: $(v1_count "$U") of $total"
  check "the run was caught partway: some rows version 2, some version 1" '(( mid1 > 0 && $(v1_count "$U") > 0 ))'
  wait_js 'location.pathname === "/unlock"' 30 || die "reload did not land on /unlock"
  local left; left="$(status_total b)"
  log "[api] /migration/status after the reload: total $left"
  check "/migration/status reports the remaining rows ($left of $total)" '(( left > 0 && left < total ))'
  ab network har start --content text >/dev/null
  hooks 100 "$FORCE_VALUE" | tee -a "$OUT"
  "$S/unlock.sh" b >/dev/null 2>&1 || true
  wait_js 'document.querySelector("h1")?.innerText === "Upgrade finished"' 120 || die "the second run never finished"
  shot b-03-finished-with-skip >/dev/null
  local skipped_items; skipped_items="$(js '[...document.querySelectorAll("[data-testid=skipped-rows] li")].map(l => l.innerText).join("|")')"
  local want_label; want_label="$(jq -r '.items[0].name + " › Secret"' "$mf")"
  log "[ui] skipped-rows: $skipped_items"
  check "skipped-rows lists exactly the forced record, as Item › Record" '[[ "$skipped_items" == "$want_label" ]]'
  check "the finished screen says $((left - 1)) of $left records upgraded" 'body_text | grep -qF "$((left - 1)) of $left records upgraded."'
  check "DB: only the forced record (id $FORCE_ID) is still version 1" '[[ "$(v1_count "$U")" == 1 && "$(db "select enc_version from records where id=$FORCE_ID")" == 1 ]]'
  check "DB: no row was added or removed ($rows0 rows)" '[[ "$(all_rows "$U")" == "$rows0" ]]'
  check "the skipped record still reads back, through the API, as exactly the seeded value" '[[ "$(vault api.sh b good GET "/records?itemId=$FORCE_ITEM" | sed "s/^[0-9]* //" | jq -r ".records[] | select(.id == $FORCE_ID) | .value")" == "$FORCE_VALUE" ]]'
  check "/migration/status reports 1 row left" '[[ "$(status_total b)" == 1 ]]'
  check "outside check: every row opens to its seeded values, one is still version 1" 'check_rows b "$mf" 1'
  ab network har stop "$EV/migration-b-run2.har" >/dev/null
  check "run 2 sent no POST, and no PUT for the forced record" '[[ "$(jq "[.log.entries[] | select(.request.method == \"POST\" and (.request.url | test(\"/protected/(categories|items|records)\")))] | length" "$EV/migration-b-run2.har")" == 0 && "$(jq -r "[.log.entries[] | select(.request.method == \"PUT\") | .request.postData.text] | map(select(contains(\"$FORCE_VALUE\"))) | length" "$EV/migration-b-run2.har")" == 0 ]]'
  ab find role button click --name "Go to my vault" --exact >/dev/null
  wait_js "$JS_DASHBOARD_READY" 30 || die "Go to my vault did not open the dashboard"
  check "Go to my vault opens the dashboard, which stays open (no loop back to /migrate)" 'sleep 2; [[ "$(js "location.pathname")" == "/" ]]'
  check "the dashboard shows the same item names" '[[ "$(tile_names)" == "$(jq -r "[.items[].name] | sort | join(\"|\")" "$mf")" ]]'
  check "the forced record's item still shows its other records" 'ui_values "$mf" 0 5'

  log "== resume: unlock again with nothing forced; the skipped record is retried"
  ab network har start --content text >/dev/null
  ab reload >/dev/null; sleep 1
  wait_js 'location.pathname === "/unlock"' 30 || die "reload did not land on /unlock"
  hooks 100 "" | tee -a "$OUT"
  "$S/unlock.sh" b >/dev/null 2>&1 || true
  wait_js "$JS_DASHBOARD_READY" 30 || die "dashboard did not open"
  ab network har stop "$EV/migration-b-run3.har" >/dev/null
  shot b-04-dashboard-after-retry >/dev/null
  check "run 3 sent exactly one PUT, for the record" '[[ "$(jq "[.log.entries[] | select(.request.method == \"PUT\" and (.request.url | test(\"/protected/records/\")))] | length" "$EV/migration-b-run3.har")" == 1 && "$(jq "[.log.entries[] | select(.request.method == \"PUT\")] | length" "$EV/migration-b-run3.har")" == 1 ]]'
  check "DB: every one of B's rows is version 2" '[[ "$(v1_count "$U")" == 0 && "$(v2_count "$U")" == "$total" ]]'
  check "DB: no row was added or removed ($rows0 rows)" '[[ "$(all_rows "$U")" == "$rows0" ]]'
  check "/migration/status reads total 0" '[[ "$(status_total b)" == 0 ]]'
  check "outside check: every row opens to its seeded values, none is version 1" 'check_rows b "$mf" 0'
  check "the dashboard shows the same item names" '[[ "$(tile_names)" == "$(jq -r "[.items[].name] | sort | join(\"|\")" "$mf")" ]]'
  check "the retried record's item shows its values" 'ui_values "$mf" 0 5'
  hunt_leaks "$mf"
  for f in b-run1 b-run2 b-run3; do
    bodies="$(jq -r '.log.entries[] | select(.request.method == "PUT" or .request.method == "POST") | .request.postData.text // empty' "$EV/migration-$f.har")"
    while read -r n; do grep -qF -- "$n" <<<"$bodies" && { log "  FAIL: $f write body holds $n"; fail=1; }; done < <(needles "$mf")
  done
  log "  all three runs' write bodies checked for plaintext"
  allputs="$(cat "$EV"/migration-b-run*.har | jq -s '[.[].log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/(categories|items|records)/")))] | length')"
  distinct="$(cat "$EV"/migration-b-run*.har | jq -s '[.[].log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/(categories|items|records)/"))) | .request.url] | unique | length')"
  log "[har] PUTs across the three runs: $allputs, distinct rows: $distinct, rows: $total, rows in flight at the reload: $((mid2 - mid1))"
  check "across the reload every row was written once, apart from at most one write in flight" '(( allputs - distinct <= 1 && distinct >= total - 1 && distinct <= total ))'
  reset_browser_user
}

scenario_lock() {
  local u=a U="$UA" mf="$EV/migration-lock-manifest.json" USERTAG=lock
  [[ "$(db "select count(*) from user_keys where clerk_user_id='$U'")$(db "select count(*) from categories where clerk_user_id='$U'")" == 00 ]] || die "A already has keys or categories; run down.sh and up.sh for a fresh database"
  local N; N="$(curl -s "$APP/src/configs/index.ts" | grep -o 'VITE_AUTO_LOCK_SECONDS": *"[0-9]*"' | grep -o '[0-9]*' | head -1)"
  [[ -n "$N" && "$N" -le 30 ]] || die "vite is not serving VITE_AUTO_LOCK_SECONDS <= 30 (got '${N:-unset}'); set it in .env.local and restart vite"
  log "== lock: A has version 1 data, finishes setup, then the idle lock (${N}s) fires mid-run with a slow decrypt"
  reset_browser_user
  "$S/signin.sh" a --no-setup | tee -a "$OUT" || die "sign-in as A"
  seed a "$mf" 2 3 3 0
  local total; total="$(jq '(.categories|length) + (.items|length) + ([.items[].records|length]|add)' "$mf")"
  check "the API counts $total version 1 rows for A before setup" '[[ "$(status_total a)" == "$total" ]]'
  local rows0; rows0="$(all_rows "$U")"
  ab network har start --content text >/dev/null
  wait_js 'location.pathname === "/setup"' 20 || die "A is not on /setup"
  hooks 300 "" anywhere | tee -a "$OUT"
  (while :; do ab press Shift >/dev/null 2>&1; sleep 1; done) & local presser=$!
  "$S/setup.sh" a --no-wait | tee -a "$OUT"
  wait_js 'location.pathname === "/migrate"' 30 || { kill $presser; die "A did not land on /migrate"; }
  k=0; until (( $(v2_count "$U") >= 8 )); do sleep 0.3; k=$((k + 1)); (( k < 100 )) || { kill $presser; die "the run never wrote a row"; }; done
  kill $presser; wait $presser 2>/dev/null || true
  log "[db] the run is writing ($(v2_count "$U") rows are version 2); no more input from here, so the idle lock counts down"
  wait_js 'location.pathname === "/unlock" && document.querySelector("h1")?.innerText === "Vault locked"' $((N + 30)) || die "the vault did not lock mid-run (at $(ab get url))"
  local at_lock k; at_lock="$(v2_count "$U")"
  shot lock-01-locked >/dev/null
  log "[db] version 2 rows when the screen read Vault locked: $at_lock of $total"
  check "the lock came mid-run: some rows version 2, some version 1" '(( at_lock > 0 && $(v1_count "$U") > 0 ))'
  local samples="$at_lock" lo="$at_lock" hi="$at_lock" v
  for k in $(seq 1 24); do
    sleep 1; v="$(v2_count "$U")"; samples="$samples $v"
    (( v < lo )) && lo=$v; (( v > hi )) && hi=$v
  done
  log "[samples] version 2 rows each second for 24 s after the lock: $samples"
  check "the version 2 count moved by at most one row after the lock (one write may already be in flight)" '(( hi - at_lock <= 1 ))'
  check "the screen still reads Vault locked after 24 s" '[[ "$(js "document.querySelector(\"h1\")?.innerText")" == "Vault locked" ]]'
  local left; left="$(status_total a)"
  check "/migration/status reports the remaining rows ($left of $total)" '(( left > 0 && left < total ))'
  check "outside check while locked: every row opens to its seeded values ($(v1_count "$U") still version 1)" 'check_rows a "$mf" "$(v1_count "$U")"'

  log "== lock: unlock again; the run resumes and finishes (keys are pressed so the idle lock does not fire again)"
  ab find label "Master password" fill "$VERIFY_THROWAWAY_MASTER_PASSWORD" --exact >/dev/null
  ab find role button click --name Unlock --exact >/dev/null
  local t=0
  until [[ "$(js "location.pathname")" == "/" ]] && wait_js "$JS_DASHBOARD_READY" 1; do
    ab press Shift >/dev/null; sleep 1.5; t=$((t + 1)); (( t < 120 )) || die "the run did not finish after unlocking (at $(ab get url), v1 left $(v1_count "$U"))"
  done
  ab network har stop "$EV/migration-lock.har" >/dev/null
  shot lock-02-dashboard-after >/dev/null
  check "DB: every one of A's rows is version 2" '[[ "$(v1_count "$U")" == 0 && "$(v2_count "$U")" == "$total" ]]'
  check "DB: no row was added or removed ($rows0 rows)" '[[ "$(all_rows "$U")" == "$rows0" ]]'
  check "/migration/status reads total 0" '[[ "$(status_total a)" == 0 ]]'
  check "outside check: every row opens to its seeded name and value, none is version 1" 'check_rows a "$mf" 0'
  local allputs distinct dupes
  allputs="$(jq '[.log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/(categories|items|records)/")))] | length' "$EV/migration-lock.har")"
  distinct="$(jq '[.log.entries[] | select(.request.method == "PUT" and (.request.url | test("/protected/(categories|items|records)/"))) | .request.url] | unique | length' "$EV/migration-lock.har")"
  log "[har] PUTs: $allputs, distinct rows: $distinct, rows: $total"
  check "no row was written twice, so no second run overlapped the first (at most one in-flight repeat)" '(( allputs - distinct <= 1 && distinct == total ))'
  check_wire_bodies "$EV/migration-lock.har" "$mf"
  hunt_leaks "$mf"
  reset_browser_user
}

check_wire_bodies() { # no write body holds a seeded plaintext
  local bodies n; bodies="$(jq -r '.log.entries[] | select(.request.method == "PUT" or .request.method == "POST") | .request.postData.text // empty' "$1")"
  while read -r n; do grep -qF -- "$n" <<<"$bodies" && { log "  FAIL: a write body holds $n"; fail=1; }; done < <(needles "$2")
  log "  every write body checked against $(needles "$2" | wc -l | tr -d ' ') needles"
}

[[ "$MODE" == clean || "$MODE" == all ]] && scenario_clean
[[ "$MODE" == resume || "$MODE" == all ]] && scenario_resume
[[ "$MODE" == lock ]] && scenario_lock

[[ $fail == 0 ]] && log "== result: PASS" || log "== result: FAIL"
exit $fail
