# Vault frontend cleanup plan

## Status: phase 3 done 2026-12-14; release PR next

## What changes

The frontend gets easier for an agent to change, drive and prove. There are no new features and no new screens.

- CI runs the type check, build, lint, format check and unit tests on every PR. The pre-commit hook type-checks for real. `main` requires CI to pass.
- Dead code goes: the Camera screen and its route, two unused packages, the version 1 read path and stale verify scripts.
- Each API call reads a fresh Clerk token when it is sent, not when a component renders. Services lose their currying, and `useAxiosConfig` goes.
- Every API response is parsed with the zod schema that already describes it. Modal routes carry ids in `location.state`, never a decrypted row.
- The hand-written bugs the 2026-12-13 audit found are fixed. The TypeScript and ESLint settings then make the same mistakes fail the build.
- Every control has an accessible name and role. The verify scripts find elements by role and name, not by Tailwind class, and wait for state instead of sleeping.
- The verify journeys shrink to an auth journey, one smoke journey and the PWA update check.

Bundle size stays out of scope at the owner's request (2026-12-13).

## Branches and release

Every PR targets `release/fe-cleanup`, never `main`. The release branch starts from `main` at `a75b4d7`. This plan lands on it first, so its checkboxes are ticked on the release branch and reach `main` with R-FE. Nothing deploys until R-FE merges `release/fe-cleanup` into `main`, after every PR below is merged and verified. Sevalla deploys that merge, so it waits for the owner's go.

The backend needs no change. Every request and response keeps its shape.

## Landing order and dependencies

| PR   | Title                                                                | Waits for |
| ---- | -------------------------------------------------------------------- | --------- |
| 1    | `ci: types, build, lint, format and tests on every PR`               | nothing   |
| 2    | `chore: delete the Camera screen and unused packages`                | nothing   |
| 3    | `chore(rows): remove the version 1 read path`                        | 2         |
| S1   | `docs(verify): end-of-phase sync` (`/maintain-verification-skill`)   | 1 to 3    |
| 4    | `refactor(api): read the token per request, flatten the query hooks` | S1        |
| 5    | `fix(api): parse every response with its schema`                     | 4         |
| 6    | `fix(modals): pass ids, not decrypted rows, through location.state`  | 5         |
| 7    | `fix: hand-written bugs from the 2026-12-13 audit`                   | 6         |
| 8    | `chore(types): stricter tsconfig and type-checked lint`              | 7         |
| S2   | `docs(verify): end-of-phase sync`                                    | 4 to 8    |
| 9    | `feat(a11y): accessible names and roles in commons`                  | S2        |
| 10   | `perf(verify): role locators, real waits, reset between journeys`    | 9         |
| 11   | `test(verify): shrink the journeys to auth, smoke and pwa-update`    | 10        |
| S3   | `docs(verify): end-of-phase sync`                                    | 9 to 11   |
| R-FE | `release: frontend cleanup`                                          | S3        |

PRs 1 and 2 are independent and can open together. Each later PR waits for the one before it, because they share `src/services/index.ts`, `src/hooks/queries/`, the modal components or the verify scripts.

Phase 1 is PRs 1 to 3. Phase 2 is PRs 4 to 8. Phase 3 is PRs 9 to 11. Each phase ends with a sync PR, as `CLAUDE.md` asks. A sync with no findings lands no PR.

Review-gated: PR 9 changes how the app behaves from the keyboard. On 2026-12-13 the owner asked to review the whole cleanup once, at the R-FE PR, so PR 9's review happens there, before anything deploys.

## Owner tasks outside the PRs

- [ ] After PR 1 merges, turn on branch protection for `main` and `release/fe-cleanup` in `wickker/vaultfrontend`, with the CI job and `docs-check` as required checks. Claude can do this with `gh api` on your yes.
- [ ] Review PR 9's keyboard behaviour in the R-FE PR.
- [ ] Say go for R-FE, because it deploys.

## PR 1: CI on every PR

Merged as [wickker/vaultfrontend#40](https://github.com/wickker/vaultfrontend/pull/40) on 2026-12-13. Verifier: PASS+NOTES at cb62a6a; the note was that `CLAUDE.md` still named the old hook, fixed in S1.

- [x] Depends on: nothing.
- [x] Files: `.github/workflows/ci.yml` (new), `.husky/pre-commit`, `.claude/skills/verify/features/keys-unlock.md` (Prettier's one warning on `main`).
- [x] Change: one workflow on `pull_request` and on push to `main` runs `yarn install --frozen-lockfile`, `tsc -b`, `vite build`, `eslint .`, `prettier --check .` and `vitest run`. The hook becomes `yarn tsc -b && npx lint-staged`. Today it is `yarn tsc & npx lint-staged`, which ignores tsc's exit code, and plain `tsc` checks no files because `tsconfig.json` has `"files": []`.
- [x] Result: every PR shows a CI check next to `docs-check`. A commit with a type error is refused locally.
- [x] Unit: the workflow's commands pass locally on the branch.
- [x] Live: the PR's own CI run is green. Two throwaway commits, dropped before merge, prove it can fail: a type error fails the type check, and a flipped assertion in `src/utils/functions/items.test.ts` fails the tests. A local commit with a type error is refused by the hook.
- [x] Perf: none. Record the job's wall time in the PR body.

## PR 2: delete the Camera screen and unused packages

Merged as [wickker/vaultfrontend#41](https://github.com/wickker/vaultfrontend/pull/41) on 2026-12-13. Verifier: PASS+NOTES at f98b3d9. `records.sh` passed 50 of 50 checks, and the toast fade-in works.

- [x] Depends on: nothing.
- [x] Files: `src/components/Camera/` (delete), `src/App.tsx` and `src/utils/constants/enums.ts` (drop the `CAMERA` route), `src/components/Profile/index.tsx` (drop the commented-out entry), `package.json` and `yarn.lock`, `src/components/commons/Toast/Tile.tsx`, `src/components/Categories/CatgeoryModal/` (rename to `CategoryModal/`), `src/@types/items.ts`.
- [x] Change: remove `react-camera-pro` and `styled-components`, which has no imports. `Tile.tsx` imports `motion/react` instead of the unlisted `framer-motion`. `clsx`, `tailwind-merge` and `react-icons` move from `devDependencies` to `dependencies`, because the app bundles them. Delete the unused `GetItemsRequestSchema` and `GetItemsRequest`.
- [x] Result: `/camera` shows the unknown-route screen. Every other screen is unchanged.
- [x] Unit: CI passes.
- [x] Live: the verify skill signs in as A and unlocks. Pass: the dashboard, an item's records, the categories page and the profile page render as before, and `/camera` shows `Page not found`.
- [x] Perf: none, removal only.

## PR 3: remove the version 1 read path

Merged as [wickker/vaultfrontend#42](https://github.com/wickker/vaultfrontend/pull/42) on 2026-12-13. Verifier: PASS+NOTES at 98e27a3. The verifier seeded version 1 rows with `psql`, and every one showed "Couldn't decrypt" with no console error.

- [x] Depends on: PR 2.
- [x] Files: `src/utils/functions/rows.ts` and `rows.test.ts`, `.claude/skills/verify/scripts/journeys/records.sh` (drop the version 1 seeding and checks), `.claude/skills/verify/features/records.md`, `features/items.md`, `CLAUDE.md` if it names version 1 reads.
- [x] Change: `openField` drops its `enc_version === 1` branch, which returns the stored text as plaintext. A version 1 row then fails to unseal and shows the "Couldn't decrypt" tile, like any other row that fails to open. The backend's 409 for version 1 writes stays.
- [x] Result: no change for any account. A read-only count on Neon `main` on 2026-12-08 found 3 categories, 60 items and 80 records, all version 2.
- [x] Unit: `rows.test.ts` drops its version 1 cases and checks that a version 1 row opens as unreadable.
- [x] Live: `journeys/records.sh` passes on a fresh database without the version 1 steps.
- [x] Perf: none.

## PR S1: end-of-phase sync

Merged as [wickker/vaultfrontend#43](https://github.com/wickker/vaultfrontend/pull/43) on 2026-12-13. Verifier: PASS+NOTES at 014a52d.

- [x] Run `/maintain-verification-skill` and land its fixes as their own PR. Its known targets: rename `scripts/migration/` to match its one remaining user, `keys-recover.sh`. Delete `scripts/records/seed-v2.ts` and `scripts/perf/` if nothing uses them. Turn the "Known baseline" in `SKILL.md` from a changelog back into the current baseline, without the deleted `migration` and `keys-recover-v1` journeys.

## PR 4: token per request, flat query hooks

Merged as [wickker/vaultfrontend#44](https://github.com/wickker/vaultfrontend/pull/44) on 2026-12-13. Verifier: PASS+NOTES at f0050bb. The stale token reproduced on the base as a 401 after a 70 s wait and got 204 on the head, and every `/protected` request carries the right user's token.

- [x] Depends on: S1.
- [x] Files: `src/services/index.ts`, `src/hooks/useAxiosConfig.ts` (delete), `src/hooks/queries/*.ts`, every component that calls `useItem()`, `useRecord()`, `useCategory()` or `useKeys()`, `src/main.tsx` or `src/App.tsx` (install the interceptor), `CLAUDE.md` (the Layout and "Adding or changing an API call" sections describe the currying).
- [x] Change: one axios request interceptor calls Clerk's `getToken()` as each request is sent and sets `Authorization`. Each service becomes a plain `async (request) => data`. Today the three deletes and the three key mutations pass `initConfig()` to the service when the hook renders, so `mutate` sends whatever token was current at the last render. The query hooks become top-level hooks (`useItemsQuery()`, `useDeleteItem(onSuccess)`) instead of hooks that return hooks.
- [x] Result: no change a user can see. A delete confirmed more than 60 s after the tile last rendered still succeeds.
- [x] Unit: CI passes. `eslint-plugin-react-hooks` now checks the query hooks.
- [x] Live: every journey passes. Then, on the dashboard, swipe an item to open the delete confirm, wait 70 s, and confirm. Pass: the `DELETE` carries a token minted after the wait (its `iat` in the HAR is later than the confirm opened), and the response is 200. On the base branch the same steps send a token minted before the wait. Record both in the PR body.
- [x] Perf: none.

## PR 5: parse every response

Merged as [wickker/vaultfrontend#45](https://github.com/wickker/vaultfrontend/pull/45) on 2026-12-13. Verifier: PASS+NOTES at e4e0ef5. Git history shows no production record name or category color outside the enums, and a malformed response shows a readable toast. The `RecordType` enum went on the opened record, not the wire schema, because wire names are ciphertext.

- [x] Depends on: PR 4.
- [x] Files: `src/services/index.ts`, `src/@types/categories.ts`, `src/@types/records.ts`, `src/configs/index.ts`, the components that cast `record.name as RecordType`.
- [x] Change: each service parses `res.data` with its `Wire*Schema`, the way `getKeys` already parses with `KeyBundleSchema`. `records.ts` uses `z.nativeEnum(RecordType)` and `categories.ts` uses `z.nativeEnum(CategoryColor)`, which removes the casts. `src/configs/index.ts` parses `import.meta.env` with a zod object, so `Config.VITE_BE_BASE_URL` is a `string`, not `any`.
- [x] Result: no change a user can see. A response that doesn't match its schema fails the query with a toast instead of rendering broken data.
- [x] Unit: CI passes. A test feeds each service schema a real response captured from `smoke.sh` in the backend.
- [x] Live: every journey passes, with no new console errors.
- [x] Perf: none.

## PR 6: ids in location.state

Merged as [wickker/vaultfrontend#46](https://github.com/wickker/vaultfrontend/pull/46) on 2026-12-13. Verifier: PASS+NOTES at 155e2ed. The base leaked the record value and names into `history.state` after a lock, and the head leaks nothing. Bad modal state no longer white-screens. `previousLocation` is stored as a path, not a whole location.

- [x] Depends on: PR 5.
- [x] Files: `src/App.tsx`, `src/@types/commons.ts` (`AppLocation`), `src/components/Item/RecordModal/`, `src/components/Main/Dashboard/ItemModal/`, `src/components/Categories/CategoryModal/`, `src/components/Item/RecordTile/`, `src/components/Main/Dashboard/index.tsx`, `src/components/Categories/index.tsx`, `src/hooks/queries/*.ts`, `src/utils/constants/queryKeys.ts`.
- [x] Change: a modal route's state is a parsed `ModalState`: `{ kind: 'create', categoryId }` or `{ kind: 'edit', id }`, plus `previousLocation`. The modal reads the row from the query cache by id. State that fails to parse closes the modal. Today `RecordTile` puts the decrypted record, value included, into `history.state`, where the browser keeps it after the vault locks. The `dashboardCategoryId: 0` sentinel and the `item ?` branches go. Cache updates move from the components into the mutation hooks, with keys built by `queryOptions` so `setQueryData` is typed.
- [x] Result: the modals look and work as before. `history.state` never holds a decrypted name or value.
- [x] Unit: CI passes.
- [x] Live: open, edit and save each modal for a category, an item and a record. Then lock the vault and read `history.state` for every entry with `ab eval`. Pass: no needle from the journey appears in it. On the base branch the record value does.
- [x] Perf: none.

## PR 7: hand-written bugs from the audit

Merged as [wickker/vaultfrontend#47](https://github.com/wickker/vaultfrontend/pull/47) on 2026-12-13. Verifier: PASS+NOTES at 86e5bd3. Each bug reproduced on the base, and Setup, Unlock and Recover still submit.

- [x] Depends on: PR 6.
- [x] Files: `src/components/Item/index.tsx`, `src/components/Main/Dashboard/ItemTile/index.tsx`, `src/utils/functions/commons.ts`, `src/components/Main/Dashboard/ItemModal/index.tsx`, `src/components/commons/Toast/`, `src/contexts/useToastContext/index.tsx`, `src/components/Item/GeneratePassword/index.tsx`, `src/components/commons/Button/`, `src/components/commons/Chip/`, `src/components/commons/Select/`, `src/hooks/useScrollToBottom.ts`, `src/components/commons/Avatar/index.tsx`.
- [x] Change, one commit each:
  - The item route's id is parsed in one `parseItemId`, next to the `btoa` that builds it. A bad id shows `Fallback`. Today `atob` throws and the app goes blank.
  - `copyToClipboard` drops the `clipboard-write` permission query, which Firefox and Safari reject outside the `try`.
  - The Category field shows `errors.category_id`, not `errors.name`.
  - `Toast` gets `as const`, and one `Record<Toast, { icon, color }>` replaces the switch in `Tile.tsx`.
  - The toast context memoizes its methods, so a toast no longer re-renders every consumer. The ref workaround in `App.tsx` goes.
  - `GeneratePassword` initializes its password lazily, not on every render.
  - `Button` and `Chip` default to `type='button'`. The item and record forms use `onSubmit`. The two `preventDefault()` workarounds go.
  - The item page stores only the record ids the user toggled. Visibility is derived, which deletes the effect that reset the toggles on every refetch.
  - `useScrollToBottom` compares with a 1 px tolerance. `Avatar` picks its color once.
- [x] Result: `/items/%%` shows the fallback screen. Enter in a modal field saves instead of opening the Select. Copy works in Safari.
- [x] Unit: `parseItemId` has a test. CI passes.
- [x] Live: each bullet above with a visible effect is driven in the browser and recorded in the PR body.
- [x] Perf: none.

## PR 8: stricter tsconfig and lint

Merged as [wickker/vaultfrontend#48](https://github.com/wickker/vaultfrontend/pull/48) on 2026-12-13. Verifier: PASS+NOTES at 1d7b258. Each new rule fails on a scratch violation, and the crypto guards verify what they claim. There were two `exhaustive-deps` disables, not three.

- [x] Depends on: PR 7.
- [x] Files: `tsconfig.app.json`, `eslint.config.js`, `package.json`, every file the new checks flag.
- [x] Change: turn on `noUncheckedIndexedAccess` (12 errors on 2026-12-13, 6 in `Dashboard/index.tsx`). Switch ESLint to `tseslint.configs.recommendedTypeChecked`, which turns on `no-unsafe-return` and the other `no-unsafe-*` rules. Add `@typescript-eslint/consistent-type-assertions` with `assertionStyle: 'never'`, allowing `as const`. Replace the three `eslint-disable react-hooks/exhaustive-deps` comments with a latest-callback ref.
- [x] Result: no change a user can see. A new `as` cast or `any` return fails CI.
- [x] Unit: CI passes with the new settings.
- [x] Live: every journey passes.
- [x] Perf: none.

## PR S2: end-of-phase sync

Merged as [wickker/vaultfrontend#49](https://github.com/wickker/vaultfrontend/pull/49) on 2026-12-13. Verifier: PASS+NOTES at 69966fb; two baseline sentences corrected in 73f989c.

- [x] Run `/maintain-verification-skill` and land its fixes as their own PR.

## PR 9: accessible names and roles

Merged as [wickker/vaultfrontend#50](https://github.com/wickker/vaultfrontend/pull/50) on 2026-12-14 at d747bf7. The first verifier failed at ec5fafc, because `SwipeX` clipped the item tile's focus ring. After the fix the re-verifier gave PASS+NOTES: all 106 Tab stops show a ring, 51 of 51 screenshots match the base, and unnamed controls went from 265 to 0. The owner reviews the keyboard behaviour at the release PR.

- [x] Depends on: S2.
- [x] Files: `src/components/commons/` (new `IconButton`, plus `FormItem`, `Input`, `Modal`, `ModalConfirmDelete`, `Menu`, `Options`, `Select`, `FilterChip`, `Switch`, `Toast`, `SwipeX`, `Page`, `FooterNavigation`), the 23 icon-only buttons outside `commons/`, `src/main.tsx`, `eslint.config.js`, `package.json`.
- [x] Change:
  - `IconButton` takes a required `label`. A button in a repeated row names its row, such as `Edit ${item.name}`.
  - `FormItem` makes an id with `useId` and links its label, error, `aria-describedby` and `aria-invalid` to the input.
  - `Modal`, `ModalConfirmDelete` and `Menu` get `role="dialog"`, `aria-modal` and `aria-labelledby`, close on Escape, and move focus in and back out.
  - `Options` is a listbox. `Select` and `FilterChip` set `aria-haspopup` and `aria-expanded`. `Switch` is a real checkbox with a label.
  - The toast container has `role="status"` and `aria-live="polite"`. Each tile drops its `<h1>`.
  - `Page` renders `<main>` and `FooterNavigation` renders `<nav>`.
  - The "Delete" text behind each `SwipeX` row gets `aria-hidden`, so a text search for "Delete" finds one control.
  - `<MotionConfig reducedMotion="user">` wraps the app.
  - Add `eslint-plugin-jsx-a11y` at its recommended level.
- [x] Result: no pixel changes, so no new hifis frame. A screen reader names every control. Escape closes a modal.
- [x] Unit: CI passes, with `jsx-a11y` on.
- [x] Live: an `ab snapshot -i` of the dashboard, an item page, each modal and the categories page lists no unnamed button or input. Screenshots at 390x844 match the base branch.
- [ ] Review: the owner reviews it in the R-FE PR, before the release merge.
- [x] Perf: none.

## PR 10: role locators, real waits, reset between journeys

Merged as [wickker/vaultfrontend#51](https://github.com/wickker/vaultfrontend/pull/51) on 2026-12-14 at 401f861. The verifier failed at 62bfeb3: the keys-verifier PUT step sent no PUT, and the swipe-label check couldn't fail. It failed again at 7bf214f, where a failed snapshot passed an absence check. It passed at 401f861. The full run took 280.5 s against 592.8 s on the base, 47.3%. It aborts requests with a CDP interceptor (`cdp/fail-requests.mjs`), not `ab network route`, which misses GETs and requests while the service worker controls the page.

- [x] Depends on: PR 9.
- [x] Files: `.claude/skills/verify/scripts/lib.sh`, `journeys/*.sh`, `up.sh`, `reset.sh` (new), `SKILL.md`, `features/*.md`.
- [x] Change:
  - Every CSS locator based on a class or structure becomes `find role` with a name. That covers `lib.sh`'s `JS_DASHBOARD_READY`, `signout.sh`, and the `h-[52px]`, `h-[80px]`, `h-[92px]` and `div.absolute` selectors in `records.sh` and `default-category.sh`. Page-JS clicks and `setAttribute('data-vt')` tagging go.
  - The browser runs with reduced motion. About 40 fixed sleeps become `wait --fn`, `wait --text` or a wait for `role=dialog`.
  - `reset.sh` deletes both test users' rows with `psql`, replacing `down.sh` and `up.sh` between journeys.
  - `up.sh` passes `VITE_AUTO_LOCK_SECONDS` to Vite as process env, so `keys-autolock.sh` no longer edits the tracked `.env.local`.
  - `keys-verifier.sh` fails `**/protected/keys` without killing the API on port 9000, which other sessions share. The plan named `ab network route`; the work used a CDP interceptor (see above).
- [x] Result: the journeys give the same results in less time, and no journey reads a Tailwind class.
- [x] Unit: none, shell only.
- [x] Live: every journey in the documented order, on the release branch head and then on the PR branch. Pass: every journey exits 0 on both.
- [x] Perf: metric is the wall time of the full journey run. Measure the release branch head first, 3 runs, and take the median. Fails if the branch's median is not at most half the baseline. The audit estimated about 12 minutes from evidence-folder times, which is unmeasured.

## PR 11: shrink the journeys

Merged as [wickker/vaultfrontend#52](https://github.com/wickker/vaultfrontend/pull/52) on 2026-12-14 at e984e10. Verifier: PASS+NOTES. All 228 old checks are mapped in `coverage.md`, 4 dropped with reasons, and the run took 222.5 s against 283.5 s. It also dropped `pwa-update.sh` part (c), and deleted `crypto.sh`, whose wire check moved into `auth.sh`.

- [x] Depends on: PR 10.
- [x] Files: `.claude/skills/verify/scripts/journeys/` (add `auth.sh` and `smoke.sh`, keep `pwa-update.sh`, delete the rest), `SKILL.md`, `features/*.md`, new `src/**/*.test.ts` for any rule only a deleted journey proves.
- [x] Change:
  - `auth.sh` covers sign-in, setup, unlock, autolock, recover, the key-load failure screen and sign-out, plus the storage and HAR secret checks.
  - `smoke.sh` creates, edits and deletes a category, an item and a record as A, reloads and unlocks, then signs in as B and sees none of it.
  - `pwa-update.sh` keeps part (b) and drops part (a), the one-time rollout from `c0eff9f`.
  - Each feature file points to the unit test that proves its rules, and to the journey that drives it end to end.
- [x] Result: the verify skill runs three journeys.
- [x] Unit: CI passes, including any moved rule.
- [x] Live: `up.sh`, then `auth.sh`, `smoke.sh` and `pwa-update.sh`. Pass: all three exit 0, and the HAR, console and storage hold none of the needles.
- [x] Perf: metric is the wall time from `up.sh` to the end of `pwa-update.sh`. Fails if it is slower than PR 10's median.

## PR S3: end-of-phase sync

Opened as [wickker/vaultfrontend#53](https://github.com/wickker/vaultfrontend/pull/53) on 2026-12-14.

- [x] Run `/maintain-verification-skill` and land its fixes as their own PR.

## Decisions

- **Accessible names, not `data-testid`.** `ab snapshot -i`, `find role` and Playwright's `getByRole` read accessible names, and the same names help screen readers. `data-testid` stays only for reading a value out, as `recovery-key` does. The owner agreed on 2026-12-13.
- **Remove the version 1 read path.** The owner decided on 2026-12-13, on the 2026-12-08 count that found no version 1 rows.
- **Shrink the journeys in this cleanup.** The owner put it in phase 3 on 2026-12-13.
- **No lazy loading or bundle work.** The owner decided on 2026-12-13.
- **Keep `luxon` and `nanoid`.** Each has one use, and replacing them changes no behaviour.
- **No `exactOptionalPropertyTypes`.** It gave 10 errors across the modals on 2026-12-13, and PR 6's union removes most of the optional props it would catch.
- **No component tests with jsdom.** `smoke.sh` drives the real components in a real browser. Vitest stays in the `node` environment for pure logic.

## What stays unproven

- PR 4's stale-token failure is inferred from the code and Clerk's 60 s token life. PR 4's live check is the first time anyone reproduces it. Proven by PR 4: a 401 on the base after a 70 s wait.
- The Enter-key bug in PR 7 is inferred from HTML's implicit-submission rule, not observed. Proven by PR 7: its verifier reproduced it on the base.
- The journey timings in PR 10 come from evidence-folder times, not from `time`. Proven by PR 10: timed full runs gave 592.8 s on the base and 280.5 s on the branch.
- Still unproven: a swipe on a real touch device. The verifiers used mouse drags and touch-type pointer events, because touch events hang in headless Chrome.
- Still unproven: that no production record name or category colour falls outside the enums. PR 5's verifier inferred it from the app code and git history, and nobody queried the production database. An off-palette colour would show as yellow.
- Known and left alone: grey text fails colour contrast, and the focus ring (`slate-300`) is 1.49:1 on white tiles against WCAG's 3:1. Both are on main already, and fixing them changes pixels, so they need a hifis decision.
