# Clerk React 6 plan

## Status: in review, 2026-12-30

## What changes

`@clerk/react` 6 replaces `@clerk/clerk-react` 5, which Clerk has deprecated. No screen of the app's own changes and there are no new features. The source is Clerk's [Core 3 upgrade guide](https://clerk.com/docs/guides/development/upgrading/upgrade-guides/core-3).

The new package accepts React 18 and 19.3, so it doesn't wait for the React upgrade. It lands on `release/react-19` with it, because both change `package.json` and `yarn.lock`, and one deploy locks open vaults once.

## What applies to this app

| Row | Change in Clerk                                          | What the app does                                                                   |
| --- | -------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| A   | The package is renamed                                   | 14 files import from `@clerk/react`                                                 |
| B   | `SignedIn` and `SignedOut` are removed                   | `src/components/Main` uses `<Show when='signed-in'>` and `<Show when='signed-out'>` |
| C   | `getToken()` throws `ClerkOfflineError` when offline     | Nothing. The interceptor passes the error on, and a unit test holds that            |
| D   | `getToken()` refreshes a token in the background         | Nothing. `smoke` checks the token on every request                                  |
| E   | The browser loads version 6 of Clerk's script from Clerk | Nothing. The sign-in form is Clerk's, so check how it looks                         |

The app uses none of the other props, components or methods that the guide removes.

## The offline error

Version 5 returned `null` when the browser was offline and had no usable token, so the app sent the request with no token. Version 6 retries for several seconds, then throws, so the request is never sent. A token that is cached and still valid is returned as before.

A user rarely sees the error, because TanStack Query pauses queries and mutations while the browser is offline. It needs the connection to drop after a request starts and the token to have expired. The toast then shows Clerk's own message. If it happens between the two steps of a create, the app shows its "Not fully saved" toast, as it does for any failure there.

## PR: `build: move to @clerk/react 6`

- [x] Depends on: PR 1 of [fe-react-19](./fe-react-19.md).
- [x] Unit: CI passes. `src/services/tokenInterceptor.test.ts` checks that the token is read as the request goes out, and that an offline error sends nothing.
- [x] Live: `run-all.sh` passes. `screens/capture.sh` and `pngdiff.mjs` report every screenshot as `same`. `capture.sh` starts after the sign-in form, so compare the form by eye. Its layout and text are the same. Its spacing moves by a few pixels, and the "Development mode" footer looks different.
- [x] Perf: the entry script grows from 219.7 to 234.8 KiB gzipped, all of it Clerk's own code.

## Not covered

- Sign-in with Google. The verify skill can't drive it, so try it by hand before the release.
- The production Clerk instance. The journeys use the development one.
