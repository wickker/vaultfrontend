# Handover: to-scale screens file and screenshot review

Written 2026-12-04 at the end of the security-redesign release session. Committed in `docs/plans/` since the 2026-12-04 folder restructure.

## Goal

Stop layout bugs from reaching production. On 2026-12-04 the owner found six on the key screens after release: buttons in the wrong place, links off-center, a button pinned to the bottom of the screen. [wickker/vaultfrontend#30](https://github.com/wickker/vaultfrontend/pull/30) fixed them and is merged (`main` at 7eb5935).

They got through because the verify journeys only check behavior: labels, roles, network calls and database rows. Nothing compared how a screen looks with a design, and nobody looked at the screenshots. The design mockups in `../vault/docs/plans/security-redesign.html` ("New screens") are not drawn to scale.

## What the owner agreed to

1. **A screens file drawn to scale.** One HTML file, one frame per screen at 390×844 (phone), drawn with the app's own Tailwind tokens (colors, spacing, font, radius) from `src/index.css`. A mockup and a real screenshot should line up when placed side by side. The owner approves the frames before any screen code is written or changed.
2. **A screenshot script in the frontend verify skill.** It walks every screen at 390×844, saves PNGs into a dated folder under `.verify/evidence/` (gitignored), and writes a `review.html` there with each mockup next to its screenshot. The agent compares every pair and lists differences before calling a PR done. The owner opens the same page to check the work.
3. **Layout checks in the journeys.** A few position checks that fail the run when a known layout bug comes back. For example: link buttons under centered content are centered, Copy is at the left edge and Download .txt at the right, and the main button sits right under the content instead of at the bottom of the screen.

**Standing request from the owner:** every UI change saves screenshots to a gitignored folder so the owner can check the work. Open them in the side pane for the owner.

Open questions to settle with the owner at the start:
- Settled 2026-12-04: the screens file is `security-redesign-hifis.html` in Brain at `Wiki/Personal/Projects/Vault/` (see "Plans and design files" in `CLAUDE.md`). The verify feature files that cite `docs/plans/security-redesign.html` in the vault repo move to it in the screenshot-script PR.
- Whether the first version covers only the key screens or every screen.
- Settled 2026-12-04: the folder restructure is the "Plans and design files" section of `CLAUDE.md` in both repos.

## Screens to cover

Routes are in `src/App.tsx`, and their paths are in `src/utils/constants/enums.ts`.

- **Key screens (start here):**
  - Setup steps 1, 2 and 3: `src/components/Keys/Setup/`
  - Unlock: `Keys/Unlock/index.tsx`
  - Recover steps 1 and 2: `Keys/Recover/`
  - Migrate, running and finished: `Keys/Migration/index.tsx`
- **The rest:**
  - Dashboard
  - Item page
  - Categories
  - Profile
  - Camera
  - The three modal routes
  - Fallback
  - Clerk sign-in

States worth a frame each:
- Setup step 1 empty and filled (the strength meter shows when filled)
- The unlock error (`role=alert`)
- The idle-lock and "keys exist" notices on unlock
- The migrate finished screen with skipped rows

## What already exists

- **Verify skill:** `.claude/skills/verify/`. It drives the app with `agent-browser`, so Playwright isn't needed.
  - **Start and stop:** `scripts/up.sh` and `scripts/down.sh`. Up starts vite on 5173, the vault API on 9000 with a throwaway Postgres, and a browser session named `vaultfe-verify`.
  - **Sign in:** `scripts/signin.sh a --no-setup` stops on `/setup`.
  - **Handles per screen:** `features/*.md`.
- **Commands confirmed today:**
  - `agent-browser --session vaultfe-verify set viewport 390 844`. Note that `viewport` alone is not a command.
  - `agent-browser --session vaultfe-verify screenshot <path>`
  - `agent-browser diff screenshot --baseline <png>`, which diffs pixels against a baseline.
  - `find label "<label>" fill "<text>" --exact`
  - `find role button click --name "<name>" --exact`
- **Seed rows so `/migrate` shows:** before setup, as `../vault/.claude/skills/verify/scripts/api.sh a good POST /categories|/items|/records ...`. 79 rows took over a minute to upgrade locally, which leaves plenty of time to screenshot the running state.
- **Example screenshots:** today's are in `.verify/evidence/2026-12-04 Key screens UI/`.

## Gotchas found today

- **Reaching the finished migrate screen:** a clean run skips it and goes straight to the dashboard. Use the `resume` or `lock` modes of `scripts/journeys/migration.sh`, or a forced skip, to reach it.
- **Journeys need a fresh database:** `keys-setup.sh` and `keys-unlock.sh` fail if user A already has a key bundle. Run `down.sh` then `up.sh` between a hand-driven session and a journey.
- **Calling a journey:** call `migration.sh` with its mode as a separate argument (`"$S/journeys/migration.sh" clean`).
- **One stack at a time:** ports 5173 and 9000 are shared with any other session. Check for other sessions first.
- **Terminal panel:** a new tab can hang on the oh-my-zsh "Would you like to update?" prompt. Use Bash for scripted steps.
- **No PIL:** the system Python has no PIL. Build side-by-side views in HTML, not with image tools.

## Done when

- The owner has approved the screens file.
- One command runs the screenshot script, and it writes the PNGs and `review.html` to a dated evidence folder.
- The agent has compared every pair, and any differences are fixed or recorded.
- The layout checks run in the journeys and fail on a known-bad layout. Prove each one by reverting one of the #30 fixes and watching it fail.
- The verify skill's `SKILL.md` and `features/README.md` describe the new script, and `.github/scripts/check-docs.sh` passes.
- The work ships as a PR to `main`, kept separate from the folder restructure PR unless the owner says otherwise.

## Also available now

The Neon, Clerk and Railway MCP servers are installed at user scope and signed in as of 2026-12-04, so they load in any new session. Clerk can look up production users directly. Neon can run SQL on production, so approve each call with care.
