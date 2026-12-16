# Key recovery

A user who forgot the master password opens `/recover` from the unlock screen's "Forgot master password?", types the recovery key they saved at setup, and picks a new master password. The browser unwraps the vault key with the recovery key, wraps it again under the new password with a new random salt, and sends one `PUT /protected/keys/password`. No record is re-encrypted, the recovery copy and the recovery key don't change, and the user ends unlocked where the unlock screen would have taken them. The spec for every handle below is the hifis frames in `../../../Wiki/Personal/Projects/Vault/security-redesign-hifis.html` (from the repo root).

## Sub-features

- `keys-recover-key`: step 1 of 2. A malformed or wrong key shows the alert and sends nothing to the server. The right one opens step 2. Both steps are forms, so Enter submits them.
- `keys-recover-password`: step 2 of 2. The strength rule is setup's. Save and unlock needs a score of 3 or more and two matching fields.
- `keys-recover-save`: one `PUT /protected/keys/password` with `kdf_params`, `kdf_salt`, `wrapped_key_password` and `verifier`. The verifier is the same as at setup (same vault key), so the DB's `verifier_hash` is unchanged, and a bundle that had none gets one from this call.
- `keys-recover-load-failed`: when `GET /keys` fails (not 404), `/recover` shows the failed-load screen (hifi L-3): `h1` `Couldn't load your keys`, buttons `Retry` and `Sign out`, nothing else. Retry refetches. The full handle table is in `keys-unlock.md`.
- `keys-recover-unchanged`: the recovery copy, the recovery key and every row stay as they were. The old password stops working.

## How to get to it (user POV)

- Sign in as a user who has finished setup, and press `Forgot master password?` on `/unlock`. A `next` on the unlock URL carries over to `/recover` and back.
- `Back` (the round chevron at the top left) on step 1 returns to `/unlock`. `Back` on step 2 returns to step 1 and drops the typed key.

## Driving it with agent-browser

Proven by unit tests: `src/components/Keys/Recover/recoveryKey.test.ts` (the key is accepted however it is typed, a wrong one is refused, the rewrap changes the salt and leaves the recovery copy alone), `src/components/Keys/Setup/strength.test.ts` and `src/crypto/crypto.test.ts` (`resetPasswordWithRecoveryKey`, the verifier). Driven end to end by `journeys/auth.sh`: phase 6, and phase 4 for the failed load on `/recover`.

Preconditions:

- `up.sh` printed `up:` on a fresh API database (run `reset.sh` before the journey), `doctor.sh` exits 0, and A and B have no `user_keys` row (`auth.sh` refuses to start otherwise).

```bash
.claude/skills/verify/scripts/journeys/auth.sh
```

It exits 0 when every check passes, and writes `auth.txt`, `auth-recover.har`, `a-storage-recovered.json` and `auth-a-NN-*.png` to the evidence folder. Handles it drives:

| Handle                 | Value                                                                                                                                                                                                                                                                                                  |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Route                  | `/recover`, with `?next=<path>` when the unlock URL had one                                                                                                                                                                                                                                            |
| Heading (`h1`)         | `Use your recovery key`, `Set a new master password`                                                                                                                                                                                                                                                   |
| Step text              | `Step N of 2`                                                                                                                                                                                                                                                                                          |
| Inputs                 | `find label "Recovery key" fill`, `"New master password"`, `"Confirm new master password"`, all with `--exact`                                                                                                                                                                                         |
| Strength               | `[role=meter][aria-label="Password strength"]`, `aria-valuenow` 0 to 4, as at setup                                                                                                                                                                                                                    |
| Status (`role=status`) | `Strong password.` under the new password once it is accepted. Nothing on step 2 before that                                                                                                                                                                                                           |
| Buttons                | `Back` (the round chevron, named by its aria-label), `Continue`, `Save and unlock`, with `find role button click --name <n> --exact`                                                                                                                                                                   |
| Alerts (`role=alert`)  | `That recovery key doesn't open this vault.`, `Too weak. Add more words or characters.`, `Passwords don't match.`. Failures that aren't about a field are toasts in `#modal-toasts`: `Couldn't check your recovery key. Reload the page and try again.`, `Couldn't save your new password. Try again.` |
| Network                | exactly one `PUT /protected/keys/password` (plus its `OPTIONS` preflight), no `POST`                                                                                                                                                                                                                   |
| After                  | `next` (here `/profile`), unlocked                                                                                                                                                                                                                                                                     |

Steps `auth.sh` runs for recovery:

- **Setup and data.** A finished setup in phase 1, and the journey saves an item and a Username record, and `check-rows.ts` opens every row. The DB gives the hex of `kdf_salt`, `wrapped_key_password` and `wrapped_key_recovery`, and an md5 over every item and record row.
- **Entry.** `ab open /profile` lands on `/unlock?next=%2Fprofile`, and `Forgot master password?` opens `/recover` on step 1 with the warning "Lost this key too?".
- **Refusals.** `K7QF-2M9X` and `0000-0000-0000-0000-0000-00` each show the alert on step 1, and `ab network requests --filter /protected` lists nothing after both clicks.
- **Step 2.** The right key shows no status and no alert, and the line "Your recovery key stays the same. Your items aren't touched.". `password1` shows the weak alert, and a strong password with a typo in the confirmation shows the mismatch alert. Save and unlock stays disabled for both. `Back` returns to step 1 with an empty key field.
- **Save.** A strong matching password sends one `PUT` that answers 200, and the app lands on `/profile`.
- **Database.** `kdf_salt` is new (16 bytes), `wrapped_key_password` is new, `wrapped_key_recovery` is byte-identical, `verifier_hash` is unchanged, and the row digest is unchanged.
- **Decrypt.** `check-rows.ts` opens every row with the vault key from the new password (`UNWRAP_PASSWORD`) and again from the old recovery key.
- **Reload.** The old password shows `Wrong master password.` with no `/protected` request. The new one unlocks, and the record's value is on the item page.
- **Secrets.** The HAR (with bodies), console and a storage dump (which includes the URL) hold none of the recovery key (with dashes, without, lowercase, lowercase without dashes), the old password, the new password or the mistyped confirmation. The `PUT` body has exactly `kdf_params`, `kdf_salt`, `verifier` and `wrapped_key_password`.

## Gotchas

- `ab open <url>` is a full reload, so it locks the vault.
- `auth.sh` leaves A with the new password (its idle-lock phase unlocks with it), so run `reset.sh` before the next run. `run-all.sh` does.
- `PUT /keys/password` needs the verifier once the bundle has one (403 otherwise), so a stolen session can't replace the password copy. The screen sends it, derived from the vault key the recovery key unwrapped.
- A recovery that fails after the key is accepted (a network error on the `PUT`) shows `Couldn't save your new password. Try again.` as one toast (the `PUT`'s own toast is silenced), stays on step 2 and keeps the typed key in memory only. No journey drives it. By hand, run `ab network route '**/protected/keys/password' --abort` before Save and unlock, then `ab network unroute`.
