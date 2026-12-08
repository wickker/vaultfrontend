# Migration

After a user unlocks, the browser re-encrypts every version 1 category, item and record (stored as plaintext now that the server no longer encrypts) as version 2 (the browser does), one row at a time. The user sees `/migrate` with a progress bar. Closing the tab loses nothing, and the next unlock picks up the rows that are still version 1. The spec for every handle below is the hifis frames in `../../../Wiki/Personal/Projects/Vault/security-redesign-hifis.html` (from the repo root), frame M-a.

## Sub-features

- `migration-gate`: after unlock, `GET /protected/migration/status` with a `total` above 0 sends every signed-in route to `/migrate?next=<path>`. A `total` of 0, or a failed status call, opens the route. `/migrate` with nothing to do goes to `next`.
- `migration-progress`: `/migrate` shows "Upgrading your encryption", a progress bar and "N of M records". It starts by itself.
- `migration-row`: for each row the browser re-reads it, skips it if it is already version 2, seals the version 2 fields for the real row id, opens the sealed result and compares it with the version 1 plaintext, and only then sends one `PUT` with `enc_version` 2. It then re-reads the row and compares again.
- `migration-skip`: a row that fails a check is skipped, never retried in the same run, and listed on the finished screen. A failed local compare or a failed `PUT` leaves the row version 1. A row that reads back wrong stops the run, so nothing after it is written.
- `migration-resume`: nothing is kept in the browser. Each run lists the rows the server still holds as version 1, so a reload, a closed tab or a lock resumes with the rest, and a skipped row is tried again at the next unlock.
- `migration-lock`: the run stops when the vault locks (idle lock, sign-out) or the screen unmounts, at the next row boundary and before any write. At most the one `PUT` already sent lands. The next unlock resumes with the rest, once.
- `migration-done`: with no skips the app shows the toast "Encryption upgraded." and opens the route. With skips it stops on "Upgrade finished" until the user clicks "Go to my vault".

## How to get to it (user POV)

- Have version 1 rows, then sign in and unlock. Version 1 rows exist only for data written before the redesign. The API now refuses every version 1 write, so the journey inserts them with `psql`.
- A user with no version 1 rows never sees `/migrate`.

## Driving it with agent-browser

Preconditions:

- `up.sh` printed `up:` on a fresh API database (`down.sh`, then `up.sh`), `doctor.sh` exits 0, and the test user has no `user_keys` row and no categories.
- The version 1 rows are seeded before setup, with `psql` (`insert into <table> (...) values (...) returning id`, `enc_version` 1), because `api.sh` POSTs get 409. `signin.sh <user> --no-setup` stops on `/setup`, the journey seeds, and `setup.sh <user> --no-wait` finishes setup without waiting for the dashboard, so the run can be watched.

```bash
.claude/skills/verify/scripts/journeys/migration.sh [clean|resume|lock]
```

With no argument it runs both, A then B. Each scenario needs users with no keys, so run one after `down.sh` and `up.sh` and the other after another pair, or run both in one go on one fresh database. It writes `migration.txt`, `migration-<user>-manifest.json`, `migration-*.har` and `a-NN-*.png` or `b-NN-*.png` to the evidence folder, and exits 0 when every step passes.

| Handle   | Value                                                                                                                                                                                                                                                                               |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Route    | `/migrate`, or `/migrate?next=<path>` when the user was heading elsewhere                                                                                                                                                                                                           |
| Headings | `h1` reads `Upgrading your encryption`, then `Upgrade finished`                                                                                                                                                                                                                     |
| Progress | `role=progressbar`, `aria-label="Records upgraded"`, `aria-valuenow`, `aria-valuemax`. The text under it reads `N of M records`                                                                                                                                                     |
| Banner   | `role=status`: `You can close this tab. It picks up where it stopped the next time you unlock.`                                                                                                                                                                                     |
| Skipped  | `data-testid=skipped-rows`, one `li` per row as `Item › Record` (a category or an item shows its name). Absent when nothing was skipped. A row that was saved but not confirmed on read back is in `data-testid=unconfirmed-rows` instead, and counts in `N of M records upgraded.` |
| Done     | `role=status` on the finished screen: `N of M records upgraded.`, the button `Go to my vault`, or the toast `Encryption upgraded.` when nothing was skipped                                                                                                                         |
| Working  | the disabled button `Working…` while it runs                                                                                                                                                                                                                                        |

Steps the journey runs:

- **Seed.** A or B signs in with `--no-setup`. The journey inserts categories, items and records with `psql` (names with quotes, `<b>`, an accent, an emoji, and a 300-character value). `GET /migration/status` equals the number of rows seeded.
- **Clean run (A).** Setup ends on `/migrate`. `aria-valuemax` equals the status total, `aria-valuenow` rises while `/migration/status` falls, and the dashboard opens with the toast and no stop. Every row is `enc_version` 2, the row count is unchanged, status reads total 0, the dashboard and each item page show the seeded names and values, and `scripts/migration/check-rows.ts` opens every row with the vault key (from A's saved recovery key) and compares it with the seed. The HAR holds one `PUT` per row, each with `enc_version` 2, no `POST`, and no seeded token in any write body. The console, storage and URL hold none either.
- **Resume (B).** The journey wraps `SubtleCrypto.decrypt` in the page so the run takes about half a minute and one record's value opens wrong while the path is `/migrate`. It reloads when 4 or more rows are version 2 and 6 or more are version 1. Status reports the rest. After unlock the second run ends on `Upgrade finished` with exactly one row in `skipped-rows`, that record as `Item › Secret`. In the database it is the only version 1 row, still unchanged, and the second run's HAR holds no `PUT` for it and no `POST`. `Go to my vault` opens a dashboard that stays on `/`.
- **Retry.** Another reload and unlock with nothing forced sends one `PUT`, for that record. Everything is version 2, status reads 0, and `check-rows.ts` finds no difference, no duplicate and no missing row. Across the three runs no row was written twice except at most one write that was in flight at the reload.

- **Lock (A, `lock` mode).** Needs `VITE_AUTO_LOCK_SECONDS=5` in `.env.local` and a vite restart (`git checkout .env.local` afterwards), a fresh database, and runs on A alone, so it is not part of the no-argument run. The decrypt wrapper delays every decrypt on any path. Keys are pressed until 3 rows are version 2, then input stops and the idle lock fires. The screen reads "Vault locked", and for 24 s the version 2 count moves by at most one row. After unlocking (with key presses so it does not lock again) the run ends at status 0, `check-rows.ts` finds every value byte-identical, and the HAR holds one `PUT` per row.

## Gotchas

- The journey's decrypt wrapper only exists in the journey. Forcing a compare failure by hand needs the same wrapper, installed on `/unlock` or `/setup` before the run starts, since a reload removes it.
- `setup.sh` and `unlock.sh` wait for the dashboard, which a user with version 1 rows only reaches after `/migrate`. Allow up to 60 seconds, or pass `--no-wait` to `setup.sh` to watch the run.
- The API never creates a version 1 row (it answers 409 to any write that isn't version 2, key bundle or not), so seed with SQL before `setup.sh`. `records.sh` seeds that way, and its version 1 rows are version 2 by the time it looks at them.
- The progress text counts every kind of row as a "record", as the spec does. After a reload it counts only the rows still version 1 at that moment, so the second run's text reads `N of M` with `M` the remainder.
- Version 1 values reach the browser in plaintext over TLS (the API returns them as stored), so a HAR of a migration holds them in GET responses. Only the writes are checked for plaintext.
- A row removed during a run counts as gone: it leaves `aria-valuemax`, and it is not listed.
