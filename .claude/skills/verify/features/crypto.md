# Vault key module

`src/crypto` creates and unwraps the key bundle that `POST /keys` stores, and encrypts record fields. Setup (`keys-setup.md`), unlock (`keys-unlock.md`), recovery (`keys-recover.md`) and the row encryption in items, records, categories and record types use it. Its rules are proven by `src/crypto/crypto.test.ts`. `journeys/auth.sh` drives the module through the real setup, unlock and recovery screens against the API, and `scripts/crypto/perf.mjs` times the unwrap by hand.

## Sub-features

- `crypto-bundle`: create a bundle, unwrap it with the master password or the recovery key, and reset the password copy with the recovery key. Each also returns the key verifier, base64 of HKDF-SHA256 over the raw vault key (empty salt, info `vault-key-v1:verifier`), derived before the raw bytes are zeroed. The master password and the recovery key give the same verifier, also after a password reset, and `yarn vitest run` checks that.
- `crypto-field`: encrypt and decrypt a field, bound to the user, table, row, field and version (`serializeFieldContext` documents the bytes).

## How to get to it (user POV)

- Setup uses `createKeyBundle` (see `keys-setup.md`). Unlock uses `unwrapWithPassword`. Recovery uses `unwrapWithRecoveryKey` and `resetPasswordWithRecoveryKey`. Field encryption is `encryptField` and `decryptField`, which the app calls through `sealField` and `unsealField` in `src/utils/functions/rows.ts`.

## Driving it with agent-browser

Preconditions: `up.sh` printed `up:` and `doctor.sh` exits 0 (`up.sh crypto` starts or reuses the API too). The timing needs the `vaultfe-verify` browser session on a `localhost:5173` page, which `up.sh` opens. No sign-in is needed.

- **Wire.** `auth.sh` checks the real `POST /protected/keys` body (the bundle fields and a `verifier` of the API's pattern), that `GET /protected/keys` returns that bundle with `has_verifier: true`, and that `verifier_hash` is the SHA-256 of the verifier sent. Its recovery phase opens every row with the new password and with the old recovery key (`keys-recover/check-rows.ts`).
- **Timing, by hand.** `node .claude/skills/verify/scripts/crypto/perf.mjs "$(AGENT_BROWSER_DEFAULT_TIMEOUT=5000 agent-browser --session vaultfe-verify get cdp-url | sed 's#.*:\([0-9]*\)/devtools.*#\1#')" [memory_kib]` times `unwrapWithPassword` (Argon2id, AES-GCM, then the HKDF verifier) in the page with CDP `Emulation.setCPUThrottlingRate` at 1 and 4, seven runs each. It asserts nothing about time: it prints both medians as JSON (`median_unthrottled`, `median_4x`), and no limit is set for them. The script itself makes no API call. On 2026-12-14 it printed 19 ms unthrottled and 78 to 82 ms at 4x.
- `yarn vitest run` covers the rest: round trips, wrong password, swapped additional data, the RFC 9106 vector and the bundle shape rules.

## Gotchas

- Set `AGENT_BROWSER_DEFAULT_TIMEOUT=5000` on the `get cdp-url` call, as `lib.sh` does. Without it agent-browser starts a new browser on `about:blank`, `up.sh`'s page is gone, and `perf.mjs` dies reading `webSocketDebuggerUrl` of no page.
- The perf import loads `/src/crypto/index.ts` from the vite dev server, so start the stack without `VERIFY_BUILD=1`. The first load can trigger a vite dependency reload of the page. Run the script again.
- `hash-wasm` takes no associated data, so the RFC 9106 vector runs through `@noble/hashes` and `hash-wasm` is compared against it.
