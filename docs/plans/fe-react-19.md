# React 19 and React Compiler plan

## Status: PR 1 merged into the release branch, PRs 2 to 4 and S1 in review, 2027-01-01

## What changes

The frontend moves to React 19.3 with React Compiler, so there is less hand-written code to maintain. No screen changes and there are no new features.

- Vite 8 replaces Vite 6, and `@vitejs/plugin-react` replaces `@vitejs/plugin-react-swc`. The released swc plugin (4.3.3) can't run the compiler.
- React and its types move to 19.3.
- React Compiler memoizes components, and its lint rules fail the build when code breaks the rules it relies on.
- `forwardRef`, `useLatest`, almost all manual memoization and six of the 13 `useEffect` calls go.

The bundle grows. The entry script goes from 232.7 to 256.6 KiB gzipped, which is 10% more. With the Clerk move on the same branch it is 268.4, which is 16% more than the 231.7 that `main` builds today. The reason to do this is maintenance, not speed.

## What the trial measured

On 2026-12-23 a scratch copy of `3fe9465` took each step in turn. Sizes are the entry script from one production build each, gzipped at level 9.

| Row | Build                                                 | Entry, KiB gzipped | Change from today |
| --- | ----------------------------------------------------- | ------------------ | ----------------- |
| A   | Today: React 18.3, Vite 6                             | 232.7              |                   |
| B   | React 19.3, Vite 6                                    | 255.6              | +22.9             |
| C   | React 19.3 and the compiler, Vite 6                   | 266.5              | +33.8             |
| D   | React 19.3 and the cleanup, no compiler, Vite 8       | 243.6              | +10.9             |
| E   | End state: React 19.3, compiler and cleanup on Vite 8 | 256.6              | +23.9             |

- React causes the growth in row B. `react` and `react-dom` bundled alone go from 45.8 to 69.0 KiB gzipped.
- The compiler adds 11 to 13 KiB, because it writes cache code into each component.
- Vite 8 takes back about 12 KiB with a different bundler and minifier.
- The CSS falls from 9.6 to 5.4 KiB gzipped, because Vite 8 needs a newer Tailwind that stops shipping unused classes. No class used in `src/` was lost.
- The end state passes the type check, lint and all 85 unit tests.
- The end state passes the three verify journeys: `smoke` (122 checks), `auth` (133) and `pwa-update` (9). `pwa-update` needed the one-line script fix in PR 1.
- The trial ran the journeys on the dev server only, so it missed a bug that shows only in a production build. See "Forms" in PR 3.
- The trial did not run the screenshot diff (`screens/capture.sh`), the focus-ring check (`screens/focus.sh`), a real phone, or PRs 1 to 3 on their own.

## Landing order and dependencies

| PR  | Title                                                              | Waits for |
| --- | ------------------------------------------------------------------ | --------- |
| 1   | `build: Vite 8 and plugin-react`                                   | nothing   |
| 2   | `feat(deps): React 19.3`                                           | 1         |
| 3   | `build: React Compiler and its lint rules`                         | 2         |
| 4   | `refactor: drop forwardRef, useLatest and manual memo`             | 3         |
| S1  | `docs(verify): end-of-phase sync` (`/maintain-verification-skill`) | 4         |
| R   | `release: React 19`                                                | S1        |

Each PR waits for the one before it, because all of them change `package.json` or the same components. They target `release/react-19`. Only R merges to `main`, because that merge deploys, and each deploy reloads open tabs and locks the vault.

Vite goes first so that the compiler is configured once. On Vite 6 it needs an inline Babel option that `@vitejs/plugin-react` 6 removed.

Before R, an app installed from the live version must update to this one. On 2027-01-01 a build of `main` (Vite 6, React 18.3) updated to a build of PR 4 in a real browser: the 9 `pwa-update` checks pass with `main` as v1.

Review-gated: R, because it deploys. PR 4 changes how modals take focus, so review that there.

## Dependencies

### Must move

| Row | Package                                 | From | To        | PR  | Why                                                  |
| --- | --------------------------------------- | ---- | --------- | --- | ---------------------------------------------------- |
| A   | `vite`                                  | 6.0  | 8         | 1   | `@vitejs/plugin-react` 6 needs it                    |
| B   | `@vitejs/plugin-react-swc`              | 3.7  | removed   | 1   | No released version runs the compiler                |
| C   | `@vitejs/plugin-react`                  | none | 6         | 1   | Has the compiler preset                              |
| D   | `tailwindcss`, `@tailwindcss/vite`      | 4.0  | 4.3       | 1   | The installed plugin accepts Vite 5 and 6 only       |
| E   | `vite-plugin-pwa`                       | 0.21 | 1.3       | 1   | The installed version accepts Vite 6 at most         |
| F   | `react`, `react-dom`                    | 18.3 | 19.3      | 2   | They must match exactly                              |
| G   | `@types/react`, `@types/react-dom`      | 18.3 | 19.3      | 2   | Causes the eight type errors below                   |
| H   | `babel-plugin-react-compiler`           | none | 1.0       | 3   | The compiler                                         |
| I   | `@rolldown/plugin-babel`, `@babel/core` | none | 0.3, 7.29 | 3   | Run the compiler under Vite 8                        |
| J   | `eslint-plugin-react-hooks`             | 5.1  | 7.1       | 3   | Has the compiler's rules, and knows `useEffectEvent` |

### Already work with React 19

The installed versions of `@tanstack/react-query`, `react-hook-form`, `motion`, `react-router`, `react-icons` and `vitest` need no change.

### Leave for later

| Row | Package               | Why not now                                                                                                 |
| --- | --------------------- | ----------------------------------------------------------------------------------------------------------- |
| A   | `@clerk/react` 6      | It has its own plan, [fe-clerk-react-6](./fe-clerk-react-6.md), and lands on the same release branch        |
| B   | `react-router` 8      | It needs React 19.2.7, so this plan makes it possible. Nothing here needs it                                |
| C   | `eslint` 10           | `eslint-plugin-jsx-a11y` and `eslint-plugin-import` stop at 9                                               |
| D   | `typescript` 7        | `typescript-eslint` stops below 6.1                                                                         |
| E   | `motion` 15, `zod` 4  | Major versions that React 19 doesn't need                                                                   |
| F   | `oxc-transform-react` | The faster Rust compiler. `@vitejs/plugin-react` marks it experimental. It would replace rows H and I above |

## PR 1: Vite 8 and plugin-react

- [x] Depends on: nothing.
- [x] Files: `package.json`, `yarn.lock`, `vite.config.ts`, `CLAUDE.md` (Stack), `.claude/skills/verify/scripts/journeys/pwa-update.sh`, `.claude/skills/verify/SKILL.md`.
- [x] Change: rows A to E. React stays at 18.3. `engines` in `package.json` moves to Node 20.19, or 22.12 and later, which Vite 8 needs. In `pwa-update.sh`, `marker()` looks for `VITE_BUILD_MARKER:"v1"`, but Vite 8's minifier writes that string in backticks. Accept both. Its two builds run at once, which Vite 8's build lock can refuse, so they pass `--bypass-lock`.
- [x] Result: no change that a user can see. Vite 8's default targets are Chrome 111, Safari 16.4 and Firefox 114, so older browsers stop working.
- [x] Unit: CI passes.
- [x] Live: `run-all.sh` passes. Pay attention to `pwa-update`, because the service worker plugin crosses a major version. `screens/capture.sh` on the base and the branch, then `pngdiff.mjs`, reports every screenshot as `same`, because Tailwind moves too.
- [x] Perf: measure the entry script on the base first. Fail if it is larger.

## PR 2: React 19.3

- [x] Depends on: PR 1.
- [x] Files: `package.json`, `yarn.lock`, `src/@types/commons.ts`, `src/components/commons/{Button,Menu,Modal,Page}/index.tsx`, `src/hooks/useClickOutside.ts`, `src/hooks/useDialog.ts`.
- [x] Change: rows F and G, and the eight type errors they cause. Six are the global `JSX` namespace, which is now imported from `react`. Two are `RefObject<T>`, which becomes `RefObject<T | null>`.
- [x] Result: no change that a user can see. The app uses none of the APIs that React 19 removed.
- [x] Unit: CI passes.
- [x] Live: `run-all.sh` passes with no new console errors.
- [x] Perf: the entry script grows by about 23 KiB gzipped. Fail above 26.

## PR 3: React Compiler and its lint rules

- [x] Depends on: PR 2.
- [x] Files: `package.json`, `yarn.lock`, `vite.config.ts`, `eslint.config.js`, `src/contexts/useVaultKeyContext/index.tsx`, `src/components/Item/RecordModal/index.tsx`, `CLAUDE.md` (Stack, Conventions and Verify), and `lib.sh`, `run-all.sh`, `doctor.sh`, `journeys/auth.sh` and `SKILL.md` in the verify skill.
- [x] Change: rows H to J, with `babel({ presets: [reactCompilerPreset()] })` and the `recommended-latest` rules. Then fix the only two findings:
  - `VaultKeyProvider` clears another user's key in an effect. Clear it during render instead, which React supports. The key then leaves state before anything renders for the new user.
  - `RecordModal` calls `watch('name')`, which the compiler can't memoize. Use `useWatch`.
- [x] Forms: the three components that call `useForm` stay out of the compiler with `'use no memo'`, and an ESLint rule requires it. `useForm({ values })` resets itself just after mount, which empties its list of fields, and the next render's `register()` call fills it again. Compiled code caches that call, so Save sends the old value and a field with an error doesn't take focus. `StrictMode` hides this on the dev server. A newer `react-hook-form` isn't the fix: 7.60 keeps the typed text but not the focus. 7.92 is the first whose code keeps both, and 7.95, the newest, adds about 10 KiB gzipped.
- [x] `run-all.sh` tests a production build, because the dev server can't show a bug like that one.
- [x] Result: no change that a user can see. React DevTools marks compiled components with "Memo ✨".
- [x] Unit: CI passes.
- [x] Live: `run-all.sh` passes. `smoke` covers user B signing in after user A in one tab, which is the path that the `VaultKeyProvider` fix touches.
- [x] Perf: the entry script grows by about 11 KiB gzipped. Fail above 15.

If a component misbehaves, put `'use no memo'` at the top of it. To turn the compiler off everywhere, remove one line from `vite.config.ts`. After PR 4 the app still works without it, but it renders more often.

## PR 4: drop forwardRef, useLatest and manual memo

- [x] Depends on: PR 3.
- [x] Files: `src/hooks/{useLatest,useClickOutside,useDebounce,useDialog}.ts`, `src/components/commons/{Button,Chip,FormItem,IconButton,Input,Modal,Page,SearchHeader,SwipeX}/index.tsx`, `src/contexts/`, `src/components/Main/Dashboard/index.tsx`, the three modals, `src/components/Keys/Setup/useScore.ts`, `CLAUDE.md` (its `useLatest` rule), and the feature files that `check-docs.sh` names.
- [x] Change, one commit each:
  - `useEffectEvent` replaces `useLatest` in the three hooks. Delete `useLatest.ts`.
  - `ref` becomes a normal prop in the five `forwardRef` components.
  - `<Context value>` replaces `<Context.Provider value>` in four places.
  - Six of the seven `useMemo` calls and the only `useCallback` go. The toast context keeps its `useMemo`, because its stable identity stops every toast from rendering every consumer.
  - The search box takes focus from a ref callback instead of an effect.
  - The three modals mark their first field with `data-autofocus`, and `useDialog` focuses it. This removes three effects, three refs and three merged ref callbacks.
  - `Page` and `Modal` stop using JSX as a default parameter. The compiler skips both until then.
- [x] Result: no change that a user can see.
- [x] Unit: CI passes.
- [x] Live: `run-all.sh` passes. `screens/focus.sh` exits 0. Close each modal with Escape: focus returns to the button that opened it.
- [x] Perf: the entry script stays within 3 KiB gzipped of PR 3.

Don't use `autoFocus` or a ref callback for the modals. Both move focus before `useDialog` records which button opened the dialog, so closing it would no longer return focus there.

## Effects that stay

| Row | Effect                                            | Why it stays                                                                                    |
| --- | ------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| A   | Clear the query cache on lock, and the idle timer | They control things outside React. The lock depends on them                                     |
| B   | `useTokenInterceptor`                             | It must install before the first request                                                        |
| C   | `EnsureDefaultCategory`                           | It sends a request once, on mount                                                               |
| D   | `useScore`                                        | `use()` would hide the password step behind a fallback while 820 KiB of gzipped word lists load |
| E   | `useDialog`, `useClickOutside`, `useDebounce`     | They subscribe to the document or a timer. Only `useLatest` goes                                |

## React 19 features to skip

- `<Activity>` keeps hidden screens mounted. Here that would keep decrypted rows on hidden screens.
- `<ViewTransition>` can't replace `motion`, because `SwipeX` needs its drag. The app would ship both.
- `useActionState`, `useOptimistic` and form actions repeat what `react-hook-form` and TanStack Query already do.

## What the compiler still skips

The three form components opt out (see PR 3). Four more keep a `try` with `finally`, or a `throw` inside `try`, which compiler 1.0 can't compile: `PasswordStep`, `KeyStep`, `NewPasswordStep` and `GeneratePassword`. They run as they do today. Leave them, because rewriting working key-handling code for this isn't worth the risk.

## Owner tasks

- [x] Accept a 10% larger entry script.
- [ ] Accept 16% with Clerk instead of 10%.
- [ ] Sign in once with Google on a build of the release branch. The test users sign in by email only.
- [ ] Say go for R, because it deploys.
