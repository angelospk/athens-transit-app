# Private feedback sync

Both forms append to the Feedback tab. The workflow requests only A:D (time,
text, build, page) with a short-lived Sheets read-only token. Google grants
Viewer access to the whole spreadsheet. Share only this file with the dedicated
account. Keep general access restricted. Do not publish CSV or create a JSON key.

## Setup

1. Select the intended Google Cloud project in Cloud Shell. Run
   `bash tool/setup_feedback.sh` from this checkout once. It creates a new
   service account and a dedicated Workload Identity Federation pool. Keep
   this pool exclusive to this provider. Only the main branch feedback
   workflow can exchange its GitHub identity for a Google token.
2. Share the spreadsheet with the printed Viewer address. Set repository
   Actions variables `FEEDBACK_PROJECT_ID` and `FEEDBACK_PROJECT_NUMBER`
   to the printed values. Allow a few minutes for IAM propagation.
3. Run **Feedback sync** manually on main. This previews the public output
   without writing. Check the baseline against the December export (30 rows).
   If a date format changed, reconcile fingerprints before enabling posts.
4. Set `FEEDBACK_ENABLED=true` to allow scheduled comments on #74. Remove
   the variable to pause. GitHub schedules four runs per hour and may delay
   or drop a run. Each run reads the full tab. Failed reads fail the job.

## Review

Rules group new submissions by topic. The public comment contains only fixed
topic names, counts and fingerprints from the Sheet. The curated public
status table is included when it changes. Review the original in the private
tab before creating a child issue or assigning priority. No model receives
the text. No automatic PRs.

`docs/feedback/seen.json` stores the fingerprint as key, preserving the existing
time + text + page + build hash. Identical submissions collapse. Editing one
of those fields creates a new fingerprint. New records get `status=triaged`,
`issue_url` and `last_checked` at processing time. Further work stays in
`docs/feedback/status.json` and GitHub. Test rows are ignored. Each poll
posts up to 100 new records. If the state push fails, the next run checks
bot-authored comments before posting again.

For a local preview use a private export outside the repository.

```sh
python3 tool/feedback_sync.py --csv /path/to/export.csv --no-github
python3 -m unittest discover -s tool -p test_feedback_sync.py
```
