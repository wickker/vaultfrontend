# Sign in and sign out

Driven by `journeys/auth.sh` (sign-in, setup, unlock, recover, sign-out) and `journeys/smoke.sh` (A signs in and out, then B signs in, in one tab). No unit test covers Clerk sign-in: `vitest.config.ts` runs only `src/**/*.test.ts` in node, with no component tests, so the journeys are its only proof. A signed-out visitor to `/` sees Clerk's "Sign in to Vault" form. After signing in they see the dashboard. Logout on the Profile page returns them to the sign-in form, and auth-only routes send signed-out visitors back to `/`.

## Sub-features

- `auth-signin-email-code` signs in with email plus a verification code.
- `auth-signout` signs out from Profile → Logout.
- `auth-guard` redirects `/profile`, `/categories`, `/items/:id` to `/` when signed out. No journey opens these signed out, so it is a hand drive (SKILL.md's Known baseline, "Auth.").
- `auth-keys-gate` sends a signed-in user with no key bundle to `/setup` (see `keys-setup.md`), and one whose vault is locked to `/unlock` (see `keys-unlock.md`, and `keys-recover.md` for `/recover`, which is reachable signed in and locked, and sends a signed-out visitor to `/`, as `/setup` and `/unlock` do). If `GET /keys` fails, the user sees `Couldn't load your keys` with Retry and Sign out instead (see `keys-unlock.md`).
- `auth-google` signs in with Google (not drivable: needs a real Google account).

## How to get to it (user POV)

- Open `/` while signed out, type an email, press Continue, and type the code from the email.
- Footer `Profile` button → Profile page → `Logout`.
- Open `/profile` directly while signed out.

## Driving it with agent-browser

Preconditions:

- `doctor.sh` exits 0, and the browser is on `/` and signed out.

- **Sign in.** Run `scripts/signin.sh a`. It prints `signed in as vault-verify-a+clerk_test@example.com`, then finishes key setup if A has no bundle (`keys-setup.md`; pass `--no-setup` to stop at `/setup`) or unlocks if A has one (`keys-unlock.md`), and `ab eval 'window.Clerk.user.primaryEmailAddress.emailAddress'` returns that email. The dashboard header `Vault` shows.
- **Sign out.** Run `scripts/signout.sh` (on `/setup` and `/unlock` it clicks that screen's Sign out, and on `/items/<id>` and `/categories`, which have no footer, it presses Back first). From the dashboard the path passes through `/profile` (the page shows A's email and `Logout`) and ends on `/` with `input[name=identifier]` present and `window.Clerk.user` null.
- **Guard.** While signed out, run `ab open http://localhost:5173/profile` (or `/categories`, or `/items/1`). The URL ends at `/` with the sign-in form.
- **Proof.** Screenshot after each step (`ab screenshot <evidence>/auth-<step>.png`).

## Gotchas

- `find role button --name Continue` without `--exact` clicks "Continue with Google", which leaves for accounts.google.com.
- The code field is split into boxes. Click its label, then use `keyboard type 424242`. `fill` does not work on it.
- Clerk rate-limits sign-in attempts on dev instances. Signing in dozens of times in a minute can start failing with a Clerk error on the form.
- The app keeps one `QueryClient` for its whole life (it used to build a new one on every render). Locking the vault or signing out removes every cached query except the key-bundle one and clears the mutation cache, so decrypted names, values and record types are not kept in memory after a lock. A query or mutation with `meta.silent` raises no global toast, because its screen shows the failure itself. A reload drops the whole page, so it can't prove this. `journeys/smoke.sh`'s switch from A to B in one tab, with no reload, is the proof: none of A's names render while B's dashboard loads (`cross-user-isolation.md`).
- `history.state` outlives a lock and a reload, so modal routes put only ids in it: `history.state.usr` is `{ previousLocation: { pathname, search, hash }, modal }`, where `modal` is `{ kind: 'edit', id }`, `{ kind: 'create' }`, or `{ kind: 'create', categoryId }` for Add Item (`src/hooks/useModal.ts`). After a lock, no history entry holds a decrypted name or value. A reload with a modal open unlocks onto the page under it, not the modal.
- `App` no longer registers the service worker. `src/main.tsx` does, once at module level, so a render never registers it again. See `pwa-update.md`.
- `signout.sh` can't sign out from the failed-load screen (on `/`, `/profile`, `/categories` or `/items/:id`) or from `/recover` (no footer, and its Sign out shortcut is only for `/setup` and `/unlock`). Click `Sign out` with `find role button click --name 'Sign out' --exact`. `/recover` has no Sign out button, so press Back to `/unlock` first.
- The `Authorization` header is set by one axios request interceptor that calls Clerk's `getToken()` as each request is sent, installed in a layout effect in `AppRoutes` so it is in place before any query's first request. Nothing captures a token at render. If `getToken()` throws `ClerkOfflineError`, the request is not sent (`src/services/tokenInterceptor.test.ts`). `journeys/smoke.sh` checks every request's token from its HAR (`cross-user-isolation.md`).
- `auth-google` is not covered. Don't report it as verified.
