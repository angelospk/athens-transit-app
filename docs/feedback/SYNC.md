# Private feedback inbox

The existing form still appends to Feedback. Keep the spreadsheet restricted
to trusted reviewers. Editors can approve public issues. Never publish the
spreadsheet, share the inbox key or paste it into a GitHub issue.

## One-time setup

1. In a **new standalone** Apps Script project replace the sample code with
   [Inbox.gs](Inbox.gs). Leave the existing form deployment untouched.
2. Run `setupInbox` as the Sheet owner. Accept the Sheets permission.
   Check the new Triage and StopReview tabs. In Project Settings find
   `INBOX_KEY` under Script Properties. This key grants access to the
   feedback text and queue updates. Keep the project private.
3. Deploy as a web app, execute as Me, access Anyone. Only authenticated
   POSTs with the generated key return data. The URL itself is reachable
   publicly. Disable the deployment to revoke access or delete the key,
   rerun setup and update the worker's private configuration.
4. Use ~/athens-transit-app and ~/athens-transit-map on the mini PC. Enable
   user lingering for timers after logout (already enabled here). Set INBOX_URL (the /exec URL) and INBOX_KEY in
   ~/.config/staseis-inbox/env (0600). Install tool/staseis-inbox.{service,timer}
   under ~/.config/systemd/user. Run systemctl --user daemon-reload, then
   start staseis-inbox.service once. Check the two tabs before enabling
   staseis-inbox.timer with --now. No Google Cloud project setup, GitHub
   token in Apps Script or Apps Script trigger is needed.

## Review

Every 15 minutes while online the mini PC reads A:D and H. It uses the
original fingerprint and the 30-entry seen.json baseline. A change to a
timestamp display format, text, page or version creates a new identity.
Feedback row is a pointer refreshed at each poll. Keep complete rows together
when sorting. Only edit F:J. Use plain text. Leave A:E and K to the worker.

* Triage lists new ordinary submissions. The local model only suggests a topic.
  A normalized exact text match suggests a possible duplicate. Check the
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

The queues contain IDs, decisions and pointers, not copies of raw submissions.
Rows removed by the form's retention policy stop syncing. The mini PC needs
the map checkout and its GPS audit, Bun, local Ollama with qwen2.5:7b, and
gh access to issues and project 3. GitHub Actions only runs synthetic checks.
The previous CSV sync script remains available for offline diagnostics.
