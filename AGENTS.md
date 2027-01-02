# Agent rules

## Quality of service

Before you show service quality (line, vehicle or segment colours; headways, OTP, frequency), read
`docs/QUALITY.md` in the backend repo (https://github.com/angelospk/staseis-rt/blob/main/docs/QUALITY.md,
locally `~/athens-transit-rt/docs/QUALITY.md`). It holds the agreed design and the status per city.
Update it when the display changes.

## Web ↔ app parity

The app (`angelospk/athens-transit-app`) and the web (`angelospk/staseis-map`, local
`~/athens-transit-map`) are two clients of the same backend and must stay in parity.
When a change affects what users see or do (UI flow, copy, shared data tables such as
`assets/accents.json`, search, routing, alerts, favourites, city support) or fixes a
bug in one client, check the other client in the same task and port the change there
too. Do not call the work done until both clients are checked. If the port cannot be
done in the same task, open an issue in the other repo labeled `web-parity` (app
missing a web change) or `app-parity` (web missing an app change) and add it to the
board with `track add`.

## Task board

All work on Athens Transit (backend `athens-transit-rt`, app `athens-transit-app`, web
`athens-transit-map`) is tracked on one GitHub board:
https://github.com/users/angelospk/projects/3. Issues live in the repo they change. Use
`track` (`~/.local/bin/track` on the mini PC) or `gh` directly. Repo keys: `rt`, `app`, `web`.

### When work needs an issue or a PR

Backend (`athens-transit-rt`): every change goes through an issue and a PR; issue fixes join
the repo's batch PR below, never one PR per issue. It is the data source for the app and the
web. A merge to `main` runs CI; `promote.yml` publishes the current `main` image around 03:00
Athens time. Ask Harold before a merge. Raise the load on OASA in small steps only.

App and web (`athens-transit-app`, `athens-transit-map`): move fast. Small fixes, UI tweaks and
iterations go straight to `main` once `flutter analyze` / typecheck, unit & widget tests, and
relevant E2E scenarios pass — no issue, no PR and no board item; the commit message says what
changed and why. In the web, a push to `main` deploys `staseis.gr`. Issue-driven work and
changes that need review use the repo's batch PR below, never one PR per issue. Open an issue
only when:

- the work will not be finished in this session (a bug or an idea to keep);
- a person must act (a deploy, a test on a phone, a decision);
- it depends on, or blocks, work in another repo;
- it is large enough that two agents could collide on it (several sessions).

Open a PR for issue fixes, when someone else must review it before it goes live, or for a risky
change (data migration, auth, push notifications, a release build); batch the repo's finished
issue fixes for the work block into that PR, never one PR per issue.

### Batch PRs and the Greptile budget

Use one batch PR per repo and work block. Never open one PR per issue. Tiny, unissue'd app and
web tweaks may go straight to `main`; issue-driven work uses the batch, even when the first
batch has one issue.

1. Work each issue on its own branch from fresh `origin/main`. Run its targeted checks,
   relevant E2E tests and local review, then commit with `Refs #N` or `Fixes #N`.
2. Before assembling, fetch `origin` and check open PRs and remote `batch/<YYYY-MM-DD>` branches.
   Reuse an open batch branch/PR; never create a second batch PR for the same repo and work
   block. The first push claims the batch branch. Never force-push, rebase or squash a shared
   batch branch; if a push is rejected, merge the remote branch and push again. Merge finished
   issue branches with `git merge --no-ff <issue-branch>` and resolve conflicts on the batch.
3. The batch is ready when every included issue passed its targeted checks and local review,
   conflicts are resolved, parity work is checked or linked, and the repo's full checks pass on
   the final batch tree. Do not wait for a second issue to open a ready one-issue batch.
4. Open ONE PR for the batch: the title summarizes it; the body has one line per issue
   `Fixes #N — short summary`, plus verification, review status and final batch SHA. Move
   included issues to `Review` with `track move` only when the PR is ready and checks pass.
   Run `track done` for each issue after merge and any required deployment evidence. Delete
   merged issue and batch branches.
5. Greptile runs only by reservation. Check the source branch has the manual-only
   Base configuration before opening. Check for automatic reviews first.
   For a ready, substantive batch with green checks and no review, run
   `~/.local/bin/greptile-budget reserve app <PR-number> <full-head-SHA>`.
   Only exit 0 with a fresh `RESERVED` allows one immediate request on the same
   head. For a single retry after fixes and green checks on a new head, append
   `--retry-score <0|1|2>` using the verified initial score. Never reuse a grant.
   If denied or unavailable, use Astra and Gemini Helium instead.
   Report the SHA actually reviewed and address all findings.
6. If an issue fails before merge, fix it on the batch branch or drop its changes with a revert
   commit there and leave the issue `In progress` or `Blocked`; if it fails after merge, open a
   follow-up issue and revert only that issue in a new batch PR.
7. Outage or security hotfixes skip batching and land immediately.

### Tracked work

1. Before you start, look for existing work: `track list`, `gh issue list` AND `gh pr list`
   in the repo (a PR is a task too; people often open a PR without an issue). Read the latest
   comments of the parent issue. Open a new issue only when neither exists, then `track add`.
   If this item is `In progress` or is already in a PR (including a batch PR), someone else has
   it: stop and say so. A different issue may join an open batch PR.
2. Claim it: `track claim <repo> <num> "<agent> in <thread link>"`. This sets `In progress`,
   assigns it and comments.
3. A new problem found during the work gets its own issue (`gh issue create` + `track add`),
   not a fix folded into the current task.
4. Commits say `Refs #N` or `Fixes #N`; the batch PR body lists one `Fixes #N` line per issue.
5. When a ready batch PR opens: `track move <repo> <num> Review` for each issue in it. After
   merge and required deployment evidence: `track done <repo> <num> "<PR, tests, review>"` for
   each issue. Blocked: `track block <repo> <num> <by-repo> <by-num>`, or `track move ...
   Blocked` plus a comment that names the person.
6. Work for a person (deploy, test on a phone, a decision) gets the `human` label and an
   assignee: `angelospk` (Harold — app, web, backend and hosting),
   `imertz` (Yiannis, contributor).
7. Scheduled jobs and new threads put the issue number in their brief.
8. Classify every new issue on the board: `track add <repo> <num> [status] [priority]
   [estimate_h]` sets Status, Priority and Estimate (Area comes from the repo). Do not leave
   open items without Priority and Estimate; mark work ready to pick as `Ready`.
9. Keep Status honest: `In progress` when claimed, `Blocked` with the dependency
   (`track block`), `Review` when a batch PR waits, `Done` with evidence (`track done`).
   Comment on the issue for scope changes, blockers, or decisions needed from a person.
10. Groom the backlog: before claiming a parity issue, verify its premise still holds on
    `origin/main`; close obsolete issues with one-line evidence instead of leaving them in
    `Backlog`. Do not create duplicate issues or PRs. Pick unowned `Ready`/`Backlog` work in
    Priority order.
11. A parity-check-only scheduled thread updates the board and issues only; it does not edit
    code.

## End-to-end tests (`tool/e2e.sh`)

The agent tests what a user does, not Harold. `integration_test/*_test.dart` run the whole app on an
Android emulator (`tool/e2e.sh` boots AVD `qa36` without a window when none is up, and shuts it down
after). A fake backend in Dart answers every HTTP request (`integration_test/harness.dart`,
`backends.dart`); it builds each answer around the current time, from `test/fixtures`, so a scenario
does not go stale.

- A change to the UI or to what the app does adds or extends a scenario, then `tool/e2e.sh` passes
  before the work is done. Check that the new test fails without the change.
- One scenario per file: each file is its own launch of the app; tests in one file share its globals.
- Stage a case on the fake backend: `net.on(pattern, answer)` (a later rule wins), `net.offline`
  (requests fail as with no network). `net.missing` lists what nothing answered.
- To see what the app asks for a new screen, run `tool/e2e.sh integration_test/discover.dart` (real
  network; it fails on purpose with the list of URLs).
- Ask Harold for a phone test only for what the emulator cannot show: push and alarms in the
  background, the home widget, the watch, real GPS on the move, iOS.

### UI craft & anti-slop

Before making any UI change, apply the `impeccable` skill (`~/.claude/skills/impeccable/reference/craft-floor.md`,
`distill` / `polish`). Stick strictly to the app's existing native design system (`theme.dart`,
`Ds.*`, `BoardPlate`, `EtaText`, `EtaChip`, `LineBadge`). Never add AI-slop ornamentation: no
decorative colored dots inside pills (e.g. `● 3′`), no dashed or glowing capsules, no nested cards,
no eyebrow kickers, and no emoji standing in for icons.

### Films (when requested)

When Harold asks to see a visual preview or film of a flow, run `E2E_VIDEO=1 tool/e2e.sh integration_test/<scenario>_test.dart`
(→ `build/e2e-video/<scenario>_test.mp4`), inspect frames with `ffmpeg -ss <s> -i <mp4> -frames:v 1 <png>`,
and embed the absolute `.mp4` path as a Markdown image. Otherwise follow the issue/PR rule
above: small tweaks go straight to `main`, issue work joins the repo's batch PR.

## Stitch loop feedback

Google Stitch Loop reads this file and PR feedback. Treat reviewer comments on Stitch PRs as durable rules for this repo (Stitch's own cross-loop memory is periodic and not guaranteed; this file is the reliable record).

- **Quality meter (`QualityPill`)**: keep unlit meter bars faint (`t.muted.withValues(alpha: .3)`). Never use opaque `t.outline` or another strong fill for unlit bars: lit/unlit contrast drops to ~1.1–1.4:1 and unlit bars read as lit. Rejected on #157 and re-proposed on #187; do not propose it again.
- **No global live-update pause control** without an explicit product decision and a visible paused state (rejected on #161).
- **Feed line badge text colour**: keep a feed's `text_color` when its contrast against the line colour is at least 4.5:1; fall back to pure black or white only when it fails (see #167 and web parity).
- Do not re-propose a change that a PR comment already rejected. Do not add refactors or ornaments that do not help riders or fit the app's existing native design system.


- **Cached next-bus estimates**: go-home/next-bus estimates must record their reference time and expire when the bus passes or the walking window to its stop closes. Offline polls must let the countdown recompute; cached estimates must never keep looking live after their time.
- **Colored badge/bar/chip text**: every colored line badge, planner bar, and ride chip must use the shared `badgeTextColor(bg, preferred)` helper (keep feed `text_color` only when contrast is at least 4.5:1, otherwise pure black or white). Never trust feed `text_color` raw or fall back to `#16181B`.
- **Concurrent static loads**: dedupe in-flight `LiveHub.loadStatics` per line so the same timetables are not fetched twice in parallel.
- **Broad LiveHub notification rewrites without measured jank (rejected on #199)**: do not re-propose per-line `Listenable` channels or batched `loadQuality` notification rewrites across `live.dart`, `favs_screen.dart` and several screens without profiling that shows the rebuild cost and a minimal fix. `_ScopedLinesListenable` is allocated on every `listenableForLines` call, `markOk` remains global-only, and the 9-file change overlaps other work; keep notification changes small and measured.
- **Overlapping PRs against the same files**: do not open two large PRs editing the same screens concurrently (#194 and #196 both edited `add_stop_screen.dart`, `alert_sheet.dart`, `follow.dart`, `planner_screen.dart`, `ride.dart`, forcing manual conflict resolution). Rebase on merged main first, reuse one PR, or keep shared-file changes in a single PR.
