# Handover: screenshot review and layout checks

Written 2026-12-04 after the security-redesign release.

## Goal

Stop layout bugs from reaching production. After the release on 2026-12-04, the owner found six on the key screens: buttons in the wrong place, links off-center, and a button pinned to the bottom of the screen. [wickker/vaultfrontend#30](https://github.com/wickker/vaultfrontend/pull/30) fixed them and is merged (`main` at 7eb5935).

They got through because the verify journeys check only behavior: labels, roles, network calls, and database rows. Nothing compared a screen with a to-scale design, and nobody looked at the screenshots.

**Standing request from the owner:** every UI change saves screenshots to a gitignored folder so the owner can check the work. Open them in the side pane for the owner.

## Done

- **The to-scale screens file.** `security-redesign-hifis.html` lives in Brain at `Wiki/Personal/Projects/Vault/`. The "Plans and design files" section of `CLAUDE.md` in both repos says where plans and design files go. The hifis have 40 frames at 390x844, drawn with the app's own Tailwind tokens from `src/index.css`. They were redrawn to the FormItem input standard. The owner is reviewing them now. No screen code changes until the owner approves the frames.

## Left to do

1. **A screenshot script in the frontend verify skill.** It walks every screen at 390x844 and saves PNGs into a dated folder under `.verify/evidence/`, which is gitignored. It also writes a `review.html` there with each hifi frame next to its screenshot. The agent compares every pair and lists differences before it calls a PR done. The owner opens the same page to check the work.
2. **Move the feature-file references.** The frontend verify feature files that cite the vault repo's `docs/plans/security-redesign.html` change to cite `security-redesign-hifis.html`, in the screenshot-script PR. They are `keys-setup.md`, `keys-unlock.md`, `keys-recover.md`, and `migration.md` in `.claude/skills/verify/features/`.
3. **Layout checks in the journeys.** Add a few position checks that fail the run when a known layout bug comes back. For example, link buttons under centered content are centered, Copy is at the left edge and Download .txt at the right, and the main button sits right under the content, not at the bottom of the screen.

Still open with the owner: whether the first screenshot script covers only the key screens or every screen.

## Done when

- The owner has approved the hifis.
- One command runs the screenshot script, and it writes the PNGs and `review.html` to a dated evidence folder.
- The agent has compared every pair, and any differences are fixed or recorded.
- The layout checks run in the journeys and fail on a known-bad layout. Prove each one: revert one of the [wickker/vaultfrontend#30](https://github.com/wickker/vaultfrontend/pull/30) fixes and watch the check fail.
- The verify skill's `SKILL.md` and `features/README.md` describe the new script, and `.github/scripts/check-docs.sh` passes.
- The work ships as a PR to `main`. Keep it separate from the folder restructure PR unless the owner says otherwise.

## Screens the script walks

Routes are in `src/App.tsx`, and their paths are in `src/utils/constants/enums.ts`.

- Key screens, first:
  - Setup steps 1, 2 and 3: `src/components/Keys/Setup/`
  - Unlock: `Keys/Unlock/index.tsx`
  - Recover steps 1 and 2: `Keys/Recover/`
  - Migrate, running and finished: `Keys/Migration/index.tsx`
- The rest: Dashboard, Item page, Categories, Profile, Camera, the three modal routes, Fallback, and Clerk sign-in.

States worth a screenshot each:

- Setup step 1 empty and filled. The strength meter shows when filled.
- The unlock error (`role=alert`).
- The idle-lock and "keys exist" notices on unlock.
- The migrate finished screen with skipped rows.

## Tools that exist

- **Verify skill:** `.claude/skills/verify/`. It drives the app with `agent-browser`, so Playwright isn't needed.
  - **Start and stop:** `scripts/up.sh` and `scripts/down.sh`. `up.sh` starts vite on 5173, the vault API on 9000 with a throwaway Postgres, and a browser session named `vaultfe-verify`.
  - **Sign in:** `scripts/signin.sh a --no-setup` stops on `/setup`.
  - **Handles per screen:** `features/*.md`.
- **Confirmed commands:**
  - `agent-browser --session vaultfe-verify set viewport 390 844`. `viewport` alone is not a command.
  - `agent-browser --session vaultfe-verify screenshot <path>`
  - `agent-browser diff screenshot --baseline <png>` diffs pixels against a baseline.
  - `find label "<label>" fill "<text>" --exact`
  - `find role button click --name "<name>" --exact`
- **Seed rows so `/migrate` shows:** before setup, run `../vault/.claude/skills/verify/scripts/api.sh a good POST /categories|/items|/records ...`. 79 rows took over a minute to upgrade locally, which leaves time to screenshot the running state.
- **Example screenshots:** `.verify/evidence/2026-12-04 Key screens UI/`.

## Gotchas

- **Reaching the finished migrate screen:** a clean run skips it and goes straight to the dashboard. Use the `resume` or `lock` modes of `scripts/journeys/migration.sh`, or a forced skip, to reach it.
- **Journeys need a fresh database:** `keys-setup.sh` and `keys-unlock.sh` fail if user A already has a key bundle. Run `down.sh` then `up.sh` between a hand-driven session and a journey.
- **Calling a journey:** pass `migration.sh` its mode as a separate argument (`"$S/journeys/migration.sh" clean`).
- **One stack at a time:** ports 5173 and 9000 are shared with any other session. Check for other sessions first.
- **Terminal panel:** a new tab can hang on the oh-my-zsh "Would you like to update?" prompt. Use Bash for scripted steps.
- **No PIL:** the system Python has no PIL. Build side-by-side views in HTML, not with image tools.
- **Production access:** the Neon, Clerk, and Railway MCP servers are installed at user scope and were signed in on 2026-12-04. Clerk can look up production users directly. Neon can run SQL on production, so approve each call with care.
