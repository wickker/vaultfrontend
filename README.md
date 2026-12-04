# Vault Frontend

The React PWA for Vault, a password and secrets manager. Users sign in with Clerk, keep items on a dashboard, store records (passwords, PINs and other secrets) under each item, and group items into colored categories. It installs as an app on phones and desktops.

This README covers setup and the everyday commands. The facts themselves live in the code, so this file points there instead of copying them:

| For                               | Read                                             |
| --------------------------------- | ------------------------------------------------ |
| Routes                            | `src/utils/constants/enums.ts` and `src/App.tsx` |
| Every API call and its shapes     | `src/services/index.ts` and `src/@types/`        |
| Environment variables             | `.env.local` (dev) and `.env.production`         |
| Scripts and dependencies          | `package.json`                                   |
| PWA manifest and caching          | `vite.config.ts`                                 |
| How the PWA updates itself        | `src/utils/functions/pwaUpdate.ts`               |
| Code layout and coding rules      | `CLAUDE.md`                                      |
| How to verify a change end to end | `.claude/skills/verify/SKILL.md`                 |

## Prerequisites

- Node, at the version in `package.json` `engines`, and yarn
- The Vault API (`wickker/vault`) running locally on `:9000`
- Docker and `agent-browser`, for verification only

## Setup

```bash
yarn install
```

`.env.local` is tracked and already points at `http://localhost:9000` with the Clerk dev instance's publishable key. Both env files hold only public values.

## Run

```bash
yarn dev
```

The app runs on `http://localhost:5173`. Keep that port: the API only accepts Clerk tokens issued for that origin.

## Change the code

- `yarn lint` fixes lint and formatting.
- `yarn vitest run` runs the unit tests (config in `vitest.config.ts`).
- `yarn build` type-checks and builds. Run it before you call a change done.

## Verify a change

```bash
.claude/skills/verify/scripts/up.sh cross-user
.claude/skills/verify/scripts/journeys/cross-user.sh
.claude/skills/verify/scripts/down.sh
```

These scripts start the API through `../vault`'s verify skill, against a Postgres container that it creates and deletes, then run this app and drive it in a browser as two Clerk test users. They never touch the production API. `SKILL.md` covers the rest, and evidence goes to `.verify/evidence/`.

## Keep the docs current

Pull requests run `.github/scripts/check-docs.sh`. The check fails when a PR changes code that a doc describes and leaves that doc unchanged. The failure message names the doc to update. When no doc change is needed, add a line `Docs: none, <reason>` to the PR description.
