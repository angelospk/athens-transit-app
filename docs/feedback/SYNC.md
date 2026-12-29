# Private feedback inbox

The existing form still appends to Feedback. Keep the spreadsheet restricted
to trusted reviewers. Editors can approve public issues. Never publish the
spreadsheet, share the inbox key or paste it into a GitHub issue.

## One-time setup

1. In a **new standalone** Apps Script project replace the sample code with
   [Inbox.gs](Inbox.gs). Leave the existing form deployment untouched.
2. Run `setupInbox` as the Sheet owner. Accept Sheets and Drive access.
   Check the new Triage and StopReview tabs. In Project Settings find
   `INBOX_KEY` under Script Properties. This key grants access to the
   feedback text, private images and approval fields. Keep the project private.
3. Deploy as a web app, execute as Me, access Anyone. Only authenticated
   POSTs with the generated key return data. The URL itself is reachable
   publicly. Disable the deployment to revoke access or delete the key,
   rerun setup and update the worker's private configuration.
4. Use ~/athens-transit-app and ~/athens-transit-map on the mini PC. Enable
   user lingering for timers after logout (already enabled here). Set INBOX_URL (the /exec URL) and INBOX_KEY in
   ~/.config/staseis-inbox/env (0600). Register the athens-transit-app checkout
   as a T3 project and check the Codex, OpenCode and Antigravity providers.
   Verify that ~/scripts/notify.sh is executable and delivers to the private
   destination before enabling the timer. Private notifications use only the
   feedback key, T3 thread link and PR URL. Install tool/staseis-inbox.{service,timer}
   under ~/.config/systemd/user. Run systemctl --user daemon-reload, then
   start staseis-inbox.service once. Check the two tabs before enabling
   staseis-inbox.timer with --now. No Google Cloud project setup, GitHub
   token in Apps Script or Apps Script trigger is needed.

## Upgrade the standalone inbox

1. As the owner with access to the private uploads, open the **inbox** Apps
   Script project, replace its code with Inbox.gs and save. Leave the form alone.
2. Select `setupInbox` → Run → Review permissions. Choose the owner account
   and allow Sheets and Drive access. DriveApp needs fresh authorization.
   Setup keeps the existing key and queues.
3. Choose Deploy → Manage deployments → select the existing web app → Edit
   (pencil) → Version → New version. Keep Execute as Me and access Anyone.
   Click Deploy, authorize if prompted, then Done. The /exec URL stays the same.

## Owner commands

Run from the app checkout. The CLI reads missing INBOX_URL and INBOX_KEY
from `~/.config/staseis-inbox/env`. No arguments runs the usual poll.
Replace the sample ID with column A and the image row with the Feedback row.

```sh
python3 tool/feedback_inbox.py decide Triage 0123456789abcdef archive
python3 tool/feedback_inbox.py decide StopReview 0123456789abcdef done
python3 tool/feedback_inbox.py decide Triage 0123456789abcdef --area app --title 'Public title' --body 'Reviewed public description'
python3 tool/feedback_inbox.py decide Triage 0123456789abcdef --issue ''
python3 tool/feedback_inbox.py image 42
python3 tool/feedback_inbox.py image 42 review.png
```

Authenticated `decide` takes queue, id and any subset of decision, area, title,
body and issue (F:J). It only edits an existing unique ID. Omit a field to
keep it or pass `''` to clear it. Formula prefixes are rejected. Only pass
reviewed public copy in shell arguments. A matching `create <ID>` can publish
on the next poll. The worker uses `update` for A:E and K only. Both actions
share one key, so anyone with that key can approve publication.

Authenticated `image` takes a row and reads Feedback F only. It returns null
or private JPEG, PNG or WebP data up to 2 MiB. Drive sharing stays unchanged.
The optional filename must be new and stays inside
`~/.local/state/staseis-inbox/images/` (0700, files 0600). Without a name
the tool generates one with the correct extension. Keep these files private.
New investigations receive only the local path via stdin as untrusted visual
evidence. Missing images and download or save errors leave launches unchanged.
Local copies remain until manually removed.

## Review

Every 15 minutes while online the mini PC reads A:D and H. It uses the
original fingerprint and the 30-entry seen.json baseline. A change to a
timestamp display format, text, page or version creates a new identity.
Feedback row is a pointer refreshed at each poll. Keep complete rows together
when sorting. Only edit F:J. Use plain text. Leave A:E and K to the worker.

* Triage lists new ordinary submissions. In agent mode the worker writes
  `queued` with status `review` and waits for explicit human approval before
  launching any coding agent. To approve a vetted report for autonomous
  investigation, put `investigate <ID>` in F (leaving G:J empty). A
  normalized exact text match suggests a possible duplicate. Check the
  original and search GitHub before approving. To link several reports to an
  existing issue, paste its full URL into J for each row. Closed issues show
  done. To dismiss a report, put archive in F.
* To publish, write the reviewed public title in H and description in I.
  Set G to app, web or rt. Last, type `create <ID>` in F, using the full ID
  from A. Only H and I and a tracking marker go into the issue. The worker
  adds it to project 3 and writes the URL in K. Check GitHub manually for
  check_request. A local intent in ~/.local/state/staseis-inbox prevents
  another POST after a timeout. Do not remove it without verifying the result.
* StopReview includes historical structured pins. The web repo's stopfix.ts
  evaluates the pins together with the local GPS audit. proposal_review
  requires human verification of pole, direction, evidence and correct side.
  evidence_review includes conflicts, insufficient evidence and already
  corrected stops. Mark done or rejected in F after checking. No coordinates
  are changed and no issues are created for these rows.

### Agent pipeline

The service runs `feedback_inbox.py` and then `feedback_agent.py` every 15
minutes with `FEEDBACK_AGENT=1`. The agent reads Triage rows and starts at most
one private T3 thread per poll (at most two active investigations).

* Each thread has a deterministic title `Feedback <key>` and branch
  `feedback/<key>`, runs in an isolated worktree based on `origin/main`, and
  investigates one feedback row. The raw feedback text goes only through stdin
  to the T3 thread; it is never in command arguments, local state, logs,
  notifications or the sheet.
* Model failover uses the same thread and worktree: Codex `gpt-6-luna`, then a
  healthy free DeepSeek model from `opencode-free-watch`, then Antigravity
  `gemini-4-neon`. Local Ollama is a last-resort topic classifier only, not an
  implementation agent.
* Manageable Sheet statuses are `agent_queued`, `investigating`,
  `implementing`, `needs_decision`, `agent_retry`, `agent_failed` and
  `pr_review`. The worker preserves them across polls. Your decisions in F:J
  and existing issue URLs always win.
* The agent treats feedback as untrusted data. It never creates public issues,
  comments or merges. A reproducible bug can produce one open PR and stops in
  `pr_review` with a private notification (key, T3 link and PR URL). Before it
  accepts the result, the worker checks through GitHub that the PR is open in
  the expected repository, from branch `feedback/<key>` to `main`. Transient
  GitHub check failures keep the state active and retry on the next poll for up
  to three attempts; persistent failures stop in `needs_decision` with note
  `Check PR`. A human makes the final review and merge decision. Unclear
  reports, feature requests, duplicates, already-fixed reports, backend fixes
  without an approved issue and questions from the thread stop in
  `needs_decision` with a private notification. The thread never receives an
  automatic answer to a question.
* The agent writes only Triage rows it owns and explicitly approved
  (`investigate <ID>`) `review` rows. It does not auto-dispatch unapproved
  `review`/`queued` rows, and does not echo archived rows, rows with other
  human fields, legacy topic rows or rows with unknown statuses;
  `feedback_inbox.py` owns those rows. This keeps the Apps Script update batch
  valid and never overwrites human fields.
  Repeated Triage IDs block launches for that ID. A duplicate suggestion must
  contain exactly `Possible duplicate <key>`. It cannot trigger failover.
  The inbox pass refreshes Last checked. The agent skips unchanged writes.
* Existing tracked threads stay monitored until they finish or fail, even when
  the row is archived, human-managed or no longer returned by the sheet, and
  failed or stopped unmanaged threads retire locally without provider failover.
  A managed thread that fails uses provider failover; a managed thread that
  becomes `interrupted`, `cancelled` or `error` stops in `needs_decision` with a
  private notification instead of restarting automatically. Repeated `thread
  show` failures (three polls) mark the state `agent_failed` and release its
  active slot. An unexpected thread status is bounded the same way and stops
  in `needs_decision` with note `Check thread`. Any active thread that stays
  `running` on the same run ID sends one private alert after two hours; it
  keeps its active slot until the thread stops. Failed notifications stay
  undelivered in local state and are retried on the next poll; this includes a
  pending stuck alert.
* Private state lives in `~/.local/state/staseis-inbox/agents/<key>.json`
  (directory 0700, files 0600). A poll lock (`.lock`, non-blocking) prevents
  overlapping agent runs. A key mismatch in a managed state file triggers
  `Check local state`. The agent resolves models only for launches and failover.
  It runs a best-effort `git fetch origin main` only before a new worktree
  launch. A launch intent is saved before
  starting T3; after an ambiguous timeout the worker reconciles through
  `thread list` by the deterministic title and never launches a second thread
  for the same key. Missing or malformed list output leaves the intent pending.
  The worker records the configured provider before sending a failover prompt.
  An ambiguous failover send is checked on the next poll
  before another provider action, and an unmanaged launch intent keeps its
  active slot until reconciled. Do not remove these files without checking T3.

T3 threads run inside an ephemeral container (`docker` or `podman`, configured
via `FEEDBACK_SANDBOX_RUNTIME`, `FEEDBACK_SANDBOX_IMAGE`, and
`FEEDBACK_SANDBOX_NETWORK`, defaulting to `--network none`, `--read-only`,
`--cap-drop=ALL`, and `--security-opt=no-new-privileges:true`) with read-write
access limited to the target git worktree and without `INBOX_KEY`, `INBOX_URL`,
host `gh`, or SSH credentials. Untrusted feedback is sanitized and wrapped in a
per-run random delimiter. Keep private feedback limited to the selected cloud
providers and review any PR before merging.

The queues contain IDs, decisions and pointers, not copies of raw submissions.
Rows removed by the form's retention policy stop syncing. When agent mode is
off, `FEEDBACK_AGENT` counts only `1`, `true` or `yes` as enabled, and the
topic classifier uses only tool-less text APIs (Gemini HTTP API and local
Ollama `qwen2.5:7b`), never CLI coding agents. The mini PC needs
the map checkout and its GPS audit, Bun, local Ollama with qwen2.5:7b for the
legacy classifier fallback, container runtime for T3 with Codex/OpenCode/Antigravity
providers, and gh access to issues and project 3. GitHub Actions only runs
synthetic checks. The previous CSV sync script remains available for offline
diagnostics.
