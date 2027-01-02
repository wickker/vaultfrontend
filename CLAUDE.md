# Vault Frontend

The React PWA for Vault, a personal password and secrets manager. It calls the Vault API at `VITE_BE_BASE_URL`.

## Stack

- React 19 with React Compiler, TypeScript, Vite 8, yarn
- TanStack Query, axios, React Router 7
- Tailwind CSS v4, react-hook-form with zod, Clerk, vite-plugin-pwa

## Commands

- `yarn dev`: runs on `http://localhost:5173`, with the PWA on in dev
- `yarn build`: `tsc -b`, then `vite build`
- `yarn vitest run`: unit tests, configured in `vitest.config.ts`, not `vite.config.ts`
- `yarn lint`: `eslint --fix` and `prettier --write`
- The husky pre-commit hook runs `yarn tsc -b && npx lint-staged`, so a type error stops the commit.

Run `yarn build` before you call a change done.

## Layout

- `src/@types/`: zod schemas plus inferred types, one file per resource. These mirror the API's request and response shapes by hand.
- `src/services/index.ts`: every API call, each a plain `async (request) => data`, and `installTokenInterceptor`. Each call parses `res.data` with its schema from `src/@types/` through `parse` in `src/services/parse.ts`. A response of the wrong shape throws a `ResponseError`, and the global toast shows its plain message. `src/@types/fixtures/` holds one real response per call, captured from the local API by `.claude/skills/verify/scripts/capture-fixtures.sh` (rerun it when an API shape changes), and `src/services/responses.test.ts` feeds each to its schema. An axios request interceptor reads Clerk's token as each request is sent and sets `Authorization`, so a service never sees a token. When the browser is offline with no usable token, `getToken()` throws `ClerkOfflineError` and the request is not sent. `src/hooks/useTokenInterceptor.ts` installs it once, in `AppRoutes`, in a layout effect so it is in place before any query's first request.
- `src/hooks/queries/`: one file per resource (`useItem.ts`, `useRecord.ts`, `useRecordType.ts`, `useCategory.ts`, `useKeys.ts`) of top-level hooks that wrap the services in `useQuery` and `useMutation`: `useItemsQuery()`, `useDeleteItem(onSuccess)`. Components import the hooks they use by name.
- `src/utils/constants/queryKeys.ts`: every query key. Add new keys here.
- `src/crypto/`: vault key, key bundle and field encryption. Pure functions over WebCrypto and `hash-wasm`. No React. See `.claude/skills/verify/features/crypto.md`.
- `src/components/Keys/Setup/`: the `/setup` screens (master password, recovery key, confirm). `commons/KeysRequired` sends a signed-in user with no key bundle there. See `.claude/skills/verify/features/keys-setup.md`.
- `src/components/Keys/Unlock/`: the `/unlock` screen. `src/contexts/useVaultKeyContext/` holds the vault key in React state and locks it on idle and sign-out. `commons/KeysRequired` redirects a signed-in user with no key in memory there. See `.claude/skills/verify/features/keys-unlock.md`.
- `src/utils/functions/rows.ts`: seals names and values with the vault key on write and opens them on read, for categories, items, records and record types. Hooks in `src/hooks/queries/` call it, so components only see plaintext. Writes are `enc_version` 2. A create is a POST sealed for row `pending`, then a PUT sealed for the real id. See `.claude/skills/verify/features/records.md`.
- `src/components/Keys/Recover/`: the `/recover` screens, reached from the unlock screen's "Forgot master password?". The recovery key unwraps the vault key, and `PUT /keys/password` replaces the password copy with a new salt. The recovery copy and every record stay as they are. See `.claude/skills/verify/features/keys-recover.md`.
- `src/main.tsx` and `src/utils/functions/pwaUpdate.ts`: the service worker registers once at module level with `registerType: 'autoUpdate'`: a new worker takes over and the page reloads, which drops the vault key. The app only adds checks, hourly and on each resume, and skips a check while an input or textarea holds text. It does not stop another tab that loads a release from reloading this one. See `.claude/skills/verify/features/pwa-update.md`.
- `src/crypto/` also derives the key verifier (HKDF of the raw vault key) in `finish()`. Setup sends it in `POST /keys`, recovery in `PUT /keys/password`, and a password unlock sends it in `PUT /keys/verifier` when `GET /keys` says `has_verifier` is false. The verifier is never kept in storage or logs.
- `src/components/commons/KeysLoadFailed`: the failed `GET /keys` screen (Retry, Sign out). Setup, Unlock, Recover and `KeysRequired` render it when `keys.isError`. See `.claude/skills/verify/features/keys-unlock.md`.
- `src/components/commons/`: shared UI, exported from `index.ts`. Use these before writing a new button, modal or input.
- `src/utils/constants/enums.ts`: routes and other enums.

## Adding or changing an API call

1. Update the zod schema in `src/@types/`. JSON fields are snake_case to match the API.
2. Add or update the function in `src/services/index.ts`.
3. Expose it as a top-level hook in `src/hooks/queries/`. Pass query-string values as arguments to the service, which puts them in axios `params`. Don't read or pass a token: the interceptor does.

## Conventions

- Import with the `@/` alias, or `./` for a file in the same folder or below it. ESLint rejects `../`.
- Name a variable or type after what it represents, so it makes sense without reading the code around it: `vaultKeyState`, not `held`.
- ESLint runs type-checked (`recommendedTypeChecked`, through `parserOptions.projectService`), and `noUncheckedIndexedAccess` is on. Narrow types instead of casting: `consistent-type-assertions` bans `as` and `<T>x` except `as const`, and an unused `eslint-disable` fails lint. For an effect that calls the latest callback, use React's `useEffectEvent`. Mark a promise you do not await with `void`.
- React Compiler memoizes components and hooks when Vite builds them, and its lint rules (`recommended-latest` of `eslint-plugin-react-hooks`) fail on code it can't trust. To turn it off for one component, put `'use no memo'` at the top of it. A component that calls `useForm` must have it, and ESLint checks that: `register` has to run on every render, and when the compiler caches it the form loses typed text and no longer focuses a field with an error. Only a production build shows that, so prove a form change with `run-all.sh`, or `up.sh` with `VERIFY_BUILD=1`.
- Imports are ordered and alphabetized by ESLint `import/order`. Run `yarn lint` instead of sorting by hand.
- Prettier: no semicolons, single quotes, JSX single quotes.
- Style with Tailwind classes merged through `mc()` from `@/utils/functions/commons`. Theme colors are `app-*` tokens in `src/index.css` under `@theme`.
- Modals are routes. They render over `location.state.previousLocation` (see `App.tsx`). The state holds ids only, never a decrypted row, because the browser keeps it after the vault locks. Open a modal with `useOpenModal` and resolve its row with `useModalTarget` (`src/hooks/useModal.ts`), which parses the state with the schemas in `src/@types/commons.ts` and reads the row from the query cache. A state that doesn't parse, or a row that isn't cached, closes the modal to the page under it.
- Mutation hooks own their cache updates, with the typed keys in `src/utils/constants/queryKeys.ts`. Components pass only what happens next, such as closing the modal.
- Every control has an accessible name. A button with only an icon is an `IconButton` with a `label`, and a `Button` with no text takes an `aria-label` (its type requires one). In a repeated row the name includes the row, such as `Edit ${item.name}`, with "Couldn't decrypt" for an unreadable row. `FormItem` links its label, message and `aria-invalid` to the `Input` or `Select` inside it through context, so don't set `id` or `htmlFor` by hand.
- A modal, menu or delete confirm renders through `commons/Dialog`, which sets `role=dialog` and `aria-modal`, moves focus in and back to the opener, keeps Tab inside and closes on Escape. It focuses the element with `data-autofocus`, or the first control if there is none. Don't use `autoFocus` or a ref callback for this: both move focus before the dialog records its opener, so focus can't return to it. Only the newest open dialog answers Escape. A new overlay uses `Dialog` too.
- `eslint-plugin-jsx-a11y` runs at its recommended level. Fix its errors in the markup, not with a disable comment. A tile that opens something holds a real button with a stretched `after:` overlay, not a clickable `div`.
- Query and mutation errors are toasted globally in `App.tsx`, so don't add per-call error toasts. Two failures set `meta: { silent: true }` because the hifis give them their own copy. The create-keys and new-password mutations have their screen toast that copy, so only one toast shows. The record types query shows its copy with Retry in the Type list, with no toast.

## Env

`src/configs/index.ts` parses `import.meta.env` with zod when the app starts. A missing or invalid `VITE_BE_BASE_URL` (a URL) or `VITE_CLERK_PUBLISHABLE_KEY` stops the app with an error that names it. `.env.local` and `.env.production` hold those two and `VITE_BASE_URL`, which nothing reads. Both files are tracked in git. Only put public values in them. `VITE_AUTO_LOCK_SECONDS` (idle seconds before the vault locks, default 900) and `VITE_UPDATE_CHECK_SECONDS` (seconds between update checks, default 3600) are optional, read from the same env, and aren't in either file. The verify skill passes both as process env, never through `.env.local`: `journeys/auth.sh` starts vite with the first set to 5 for its idle-lock phase, and `journeys/pwa-update.sh` builds with the second set to 2.

## Verify

A change that should not move a pixel proves it with `.claude/skills/verify/scripts/screens/capture.sh` on the base branch and on the branch, then `screens/pngdiff.mjs` on the two folders.

Prove each change in the running app with the `verify` skill in `.claude/skills/verify/SKILL.md` before you call it done. It runs this app on `:5173` in a real browser against the local API from `../vault`'s verify skill, which uses a Postgres container it creates and deletes. `scripts/run-all.sh` runs the three journeys (`smoke`, `auth`, `pwa-update`) on a production build against one stack, with `scripts/reset.sh` clearing both test users' rows between journeys. It signs in as two Clerk test users through the real sign-in form. Never point verification at the production API. `.claude/skills/verify/coverage.md` says where each check of the earlier eleven journeys went. Evidence goes to `.verify/evidence/`, which is gitignored.

## Docs

- `README.md` is for people and points at the source files. Don't copy routes, env vars or the file tree into it. Link the file that owns them.
- `.github/scripts/check-docs.sh` runs on every PR. Run it locally before you push. When it names a doc, update that doc in the same PR. Add `Docs: none, <reason>` to the PR description only when the doc is still correct.
- When a change makes a verify journey pass or fail differently, replace the old result in the matching feature file and in the "Known baseline" in `SKILL.md`, in the same PR.
- At the end of each phase of a multi-PR plan, run `/maintain-verification-skill` and land its fixes as their own PR.

## Plans and design files

Vault is one system in two repos: this one and `../vault`. Each repo's `.claude/settings.json` adds the other repo and the design folder to the session, so they show in the file pane.

- Plans are Markdown in `docs/plans/`, committed. A plan that touches only the frontend goes in `vaultfrontend/docs/plans/`. A plan that touches the backend, alone or with the frontend, goes in `vault/docs/plans/`. `.gitignore` keeps every file but `.md` out of `docs/`.
- A plan's HTML lives in Brain, not in either repo: `../../../Wiki/Personal/Projects/Vault/` from the repo root. `<plan>` below is the plan's file name without `.md`.
  - `<plan>-explainer.html`: the architecture, a sequence diagram per flow, and a summary and diagram of the database changes. No UI screens.
  - `<plan>-hifis.html`: the screens, drawn by the `plan-hifis` skill. Always include 390x844. Field messages sit in fixed-height slots, so an error never shifts the layout.
- Frontend verification checks the running app against the hifis file. When code and the hifis file disagree, fix the code or get the owner to approve a new hifis frame first.
