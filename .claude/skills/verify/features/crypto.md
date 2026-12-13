# Vault key module

`src/crypto` creates and unwraps the key bundle that `POST /keys` stores, and encrypts record fields. Setup (`keys-setup.md`), unlock (`keys-unlock.md`), recovery (`keys-recover.md`) and the row encryption in items, records and categories use it. This file's proof is a run against the API and a timing in the browser.

## Sub-features

- `crypto-bundle`: create a bundle, unwrap it with the master password or the recovery key, and reset the password copy with the recovery key. Each also returns the key verifier, base64 of HKDF-SHA256 over the raw vault key (empty salt, info `vault-key-v1:verifier`), derived before the raw bytes are zeroed. The vault key and recovery key give the same verifier, and `yarn vitest run` checks that.
- `crypto-field`: encrypt and decrypt a field, bound to the user, table, row, field and version (`serializeFieldContext` documents the bytes).

## How to get to it (user POV)

- Setup uses `createKeyBundle` (see `keys-setup.md`). Unlock uses `unwrapWithPassword`. Recovery uses `unwrapWithRecoveryKey` and `resetPasswordWithRecoveryKey`. Field encryption is `encryptField` and `decryptField`, which the app calls through `sealField` and `unsealField` in `src/utils/functions/rows.ts`.

## Driving it with agent-browser

Preconditions: `up.sh` printed `up:` with `vault-owned=yes`, `doctor.sh` exits 0, and A has no key bundle (a fresh `up.sh`, before any journey that signs in as A). With `vault-owned=no` the API kept its old database, and A may already have a bundle. The timing needs the `vaultfe-verify` browser session on a `localhost:5173` page, which `up.sh` opens.

```bash
.claude/skills/verify/scripts/journeys/crypto.sh [memory_kib]
```

- Generates a bundle with the module and POSTs it as A with a `verifier`. It logs the POST's status (expect 201) without asserting it. Passes when the GET reports `has_verifier: true` and, with that key dropped, returns the same JSON, and the GET result unwraps with the password and the recovery key into a key that decrypts a field encrypted before the POST.
- Times `unwrapWithPassword` (Argon2id plus AES-GCM) in the page with CDP `Emulation.setCPUThrottlingRate` at 1 and 4, seven runs each. The script asserts nothing about time: it prints both medians and ends `result: done`. Read the 4x median against the 3000 ms limit.
- `yarn vitest run` covers the rest: round trips, wrong password, swapped additional data, the RFC 9106 vector and the bundle shape rules.

## Gotchas

- The perf import loads `/src/crypto/index.ts` through vite. The first load can trigger a vite dependency reload of the page. Run the script again.
- A second run needs a fresh API database, because `POST /keys` gets 409 once A has a bundle.
- `hash-wasm` takes no associated data, so the RFC 9106 vector runs through `@noble/hashes` and `hash-wasm` is compared against it.
