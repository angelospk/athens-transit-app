# Feedback sync

The web and the app both write their feedback forms into one Google Sheet. [Issue #74](https://github.com/angelospk/athens-transit-app/issues/74)
is the index of that sheet. This is the pipeline that keeps it current without anyone remembering to look.

## What runs

`Feedback sync` (`.github/workflows/feedback.yml`) runs every day at 05:00 UTC — 07:00 or 08:00 in Athens — and:

1. fetches the feedback tab as CSV;
2. drops the rows it has already seen (`docs/feedback/seen.json`);
3. drops our own test rows (`Δοκιμή`, `σβήσ' το`);
4. comments on #74 with the new rows — reports in a table, pins collected by stop code — and the current
   status table (`docs/feedback/status.json`), reading each linked issue's open/closed word live from GitHub;
5. commits the remembered rows back to `main`.

It stays silent when nothing changed: no new rows and the same status. **Silence means no feedback, not a
broken job** — a red run means the sheet or the token is the problem, and the notice says which.

It never changes the app or the web, never judges importance, and never assigns the `ST-F0xx` IDs. New rows
are detected by structure (`#stopfix` → pin, `Δοκιμή` → test, otherwise report); triage stays human.

## The one setup step

The tab is private, so GitHub cannot read it yet. Pick one:

- **Share the tab** (fewer clicks, keeps the doc private otherwise): Share → *Anyone with the link* →
  **Viewer**. The workflow's default URL then works as it is.
- **Publish only this tab** (does not expose the other tabs): File → Share → *Publish to web* → the feedback
  tab → CSV. Google gives a `/pub?gid=…&single=true&output=csv` URL; put it in a repository variable
  `FEEDBACK_CSV_URL` (Settings → Secrets and variables → Actions → Variables) and it takes precedence.

Either way, check the URL in an incognito window first: it must download CSV, not a sign-in page. Then run
the workflow once by hand (Actions → Feedback sync → Run workflow) and watch the step summary.

The sheet ID and tab (`gid=1420436355`) are in the workflow's default URL. They are an address, not a
credential: the tab answers 401 until it is shared.

## Running it locally

```sh
python3 tool/feedback_sync.py --csv /path/to/export.csv            # what would be posted, posts nothing
python3 tool/feedback_sync.py --csv <csv-url> --post 74            # post it and remember the rows
python3 tool/feedback_sync.py --csv <csv-url> --seed               # mark everything as seen, post nothing
```

If the state commit ever fails (a protected branch, a conflict), the next run comments the same rows a
second time. That is visible on purpose: losing submissions silently would be worse.

`--seed` is for the first setup only: it makes the existing export part of the baseline instead of posting
every historical row at once. It is already seeded for the 15 December export.

## The two state files

- `docs/feedback/seen.json` — one hash per submission, keyed on time + text + page + build. Append-only, so a
  re-export that shifts row numbers or a re-run of the workflow changes nothing. Written by the job.
- `docs/feedback/status.json` — the curated status table: one entry per report in the current megathread, with
  `state` (the judgement) and an optional `issue` number. Edit it on triage; the next comment carries it.
  `pins` holds the ledger counts and is rendered as one line.

## Not built, on purpose

- **Gmail**: the form writes a sheet, so mail would recover as HTML what the sheet already has as columns.
- **Services account** for a fully private read: it needs a Google Cloud project, an RS256 key in a secret and
  a token exchange — more moving parts than publishing one anonymous tab, for the same data.
- **Auto-opening an issue per new report**: the comment is enough to triage from; child issues stay a human
  decision, as `AGENTS.md` asks for work that a person or a session must pick up.
