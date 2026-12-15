#!/usr/bin/env python3
"""Daily feedback sync: find rows the sheet gained since the last run, and print (or post) a comment for
the megathread (#74).

The export is a Google Sheets tab (the web and the app's feedback forms both write it). This script reads it
from a local file or an http(s) CSV URL, so the same code serves a published tab, a link-shared tab or a
downloaded copy. Nothing is fetched from Google with credentials: the workflow passes a CSV URL.

What it decides, and what it refuses to decide: a row is new or seen, a pin or a report or our own test row.
Importance, the ST-F0xx ID and the fix are for the triage step, never for a machine guessing.

  tool/feedback_sync.py --csv <path|url>                 # what would be posted
  tool/feedback_sync.py --csv <path|url> --post 74       # post it, then remember the rows
  tool/feedback_sync.py --csv <path|url> --seed          # remember every row, post nothing
"""

import argparse
import csv
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import urllib.request
from datetime import datetime, timezone
from typing import Dict, List, Optional

# The form's columns. Anything else in the sheet (an email, a name) is never read, so it never reaches a
# public issue.
COLUMNS = ["Ώρα", "Κείμενο", "Έκδοση", "Σελίδα", "Συσκευή", "Εικόνα", "Logs", "Verified"]

PIN = re.compile(r"#stopfix\s+stop=(\S+)\s+lat=(-?[\d.]+)\s+lon=(-?[\d.]+)")
TEST = re.compile(r"σβήσ|Δοκιμή|test row", re.IGNORECASE)
MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


def read_csv(src: str) -> str:
    """The export as text. A URL may be a Sheets CSV export or a copy on disk."""
    if src.startswith(("http://", "https://")):
        req = urllib.request.Request(src, headers={"User-Agent": "staseis-feedback-sync"})
        with urllib.request.urlopen(req, timeout=60) as fh:
            return fh.read().decode("utf-8-sig")
    with open(src, "rb") as fh:
        return fh.read().decode("utf-8-sig")


def parse_time(raw: str) -> Optional[datetime]:
    """The form writes `31/10/2026 10:42:12 π.μ.` — a 12-hour clock, Greek meridiem."""
    if not raw:
        return None
    text = raw.strip()
    for greek, english in (("π.μ.", "AM"), ("μ.μ.", "PM")):
        if greek in text:
            try:
                return datetime.strptime(text.replace(greek, english).strip(), "%d/%m/%Y %I:%M:%S %p")
            except ValueError:
                return None
    for fmt in ("%d/%m/%Y %H:%M:%S", "%d/%m/%Y %H:%M"):
        try:
            return datetime.strptime(text, fmt)
        except ValueError:
            continue
    return None


def surface(page: str) -> str:
    if page.startswith("app/"):
        return "app"
    if "/stop/" in page:
        return "web · stop"
    return "web"


def kind(row: Dict[str, str]) -> str:
    text = row.get("Κείμενο", "")
    if TEST.search(text):
        return "test"
    if PIN.search(text):
        return "pin"
    return "report"


def row_key(row: Dict[str, str]) -> str:
    """A stable identity for one submission: re-running, or a re-export that shifts row numbers, changes nothing."""
    raw = "|".join(row.get(f, "") for f in ("Ώρα", "Κείμενο", "Σελίδα", "Έκδοση"))
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()[:16]


def one_line(text: str, n: int = 120) -> str:
    text = PIN.sub("", text).split("\n")[0].strip().strip("·-")
    text = re.sub(r"\s+", " ", text)
    return text[: n - 1] + "…" if len(text) > n else text


def load_json(path: str, default):
    if os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    return default


def save_json(path: str, data) -> None:
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1, sort_keys=True)
        fh.write("\n")


def issue_state(number: int, repo: str, cache: Dict[int, str]) -> Optional[str]:
    """`open` or `closed` as the repo has it now, so the status table cannot drift from the issues it names."""
    if number in cache:
        return cache[number]
    try:
        out = subprocess.run(
            ["gh", "api", f"repos/{repo}/issues/{number}", "--jq", ".state"],
            capture_output=True, text=True, timeout=30,
        )
        state = out.stdout.strip() if out.returncode == 0 else None
    except (OSError, subprocess.SubprocessError):
        state = None
    cache[number] = state
    return state


def pins_line(pins: Dict) -> str:
    parts = [
        f"{pins.get('in_export', 0)} in this export",
        f"{pins.get('settled', 0)} settled",
        f"{pins.get('candidates', 0)} candidates waiting on pole/side evidence",
        f"{pins.get('conflicts', 0)} conflicts",
        f"{pins.get('insufficient', 0)} with insufficient evidence",
        f"{pins.get('new', 0)} new",
    ]
    head = f"Pins ({pins['priority']}): " if pins.get("priority") else "Pins: "
    line = head + " · ".join(parts) + "."
    if pins.get("carried"):
        line += f" Carried from an earlier batch: {pins['carried']}."
    return line


def status_block(status: Dict, repo: str, cache: Dict[int, str], check: bool = True) -> str:
    items = status.get("items", [])
    if not items:
        return ""
    lines = [
        "## Current status",
        "",
        "| ID | Pri | Report | Owner | State | Issue |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for item in items:
        issue = ""
        if item.get("issue"):
            where = item.get("repo") or repo
            state = issue_state(int(item["issue"]), where, cache) if check else None
            mark = {"open": "open", "closed": "closed"}.get(state or "", "")
            issue = f"[#{item['issue']}](https://github.com/{where}/issues/{item['issue']})" + (f" · {mark}" if mark else "")
        lines.append(
            f"| {item.get('id', '')} | {item.get('priority', '')} | {item.get('title', '')} | "
            f"{item.get('owner', '')} | {item.get('state', '')} | {issue} |"
        )
    if status.get("pins"):
        lines += ["", pins_line(status["pins"])]
    return "\n".join(lines)


def build_comment(new: List[Dict], status: Dict, repo: str, cache: Dict[int, str], status_changed: bool,
                  check: bool = True) -> str:
    today = datetime.now(timezone.utc).strftime("%d %b %Y")
    reports = [r for r in new if r["kind"] == "report"]
    pins = [r for r in new if r["kind"] == "pin"]

    if not new:
        head = f"**Feedback sync · {today}** — no new feedback since the last check. The tracked state changed."
    else:
        head = (
            f"**Feedback sync · {today}** — {len(new)} new row(s): "
            f"{len(reports)} report(s), {len(pins)} pin(s)."
        )

    lines = [head, ""]
    if reports:
        lines += ["| When | Where | Build | Report |", "| --- | --- | --- | --- |"]
        for r in reports:
            lines.append(f"| {r['when']} | {surface(r['page'])} | `{r['version'][:26]}` | {one_line(r['text'])} |")
        lines.append("")
    if pins:
        listed = ", ".join(f"`{p['pin']['stop']}` ({p['pin']['lat']}, {p['pin']['lon']})" for p in pins[:12])
        more = "" if len(pins) <= 12 else f" and {len(pins) - 12} more"
        lines += [
            f"Pins, under the 5 m rule and the independent-evidence policy: {listed}{more}.",
            "",
        ]
    block = status_block(status, repo, cache, check=check)
    if block and (new or status_changed):
        lines += [block, ""]
    lines += [
        "_Detected by structure only (pin / report / test); importance and the `ST-F0xx` ID are assigned when "
        "the row is triaged. The status table is curated in `docs/feedback/status.json`, and an issue link is "
        "read live from GitHub. Nothing in the app or the web was changed._",
    ]
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--csv", required=True, help="local path or http(s) CSV URL of the feedback tab")
    ap.add_argument("--state", default="docs/feedback/seen.json", help="which rows are already known")
    ap.add_argument("--status", default="docs/feedback/status.json", help="the curated status table")
    ap.add_argument("--repo", default="angelospk/athens-transit-app")
    ap.add_argument("--post", type=int, metavar="ISSUE", help="comment on this issue")
    ap.add_argument("--seed", action="store_true", help="remember every row and post nothing")
    ap.add_argument("--no-github", action="store_true", help="do not ask GitHub for issue states")
    args = ap.parse_args()

    rows = [r for r in csv.DictReader(io.StringIO(read_csv(args.csv))) if r.get("Κείμενο")]
    state = load_json(args.state, {"version": 1, "seen": {}, "status_hash": ""})
    status = load_json(args.status, {})
    gh_cache: Dict[int, str] = {}

    rendered = status_block(status, args.repo, gh_cache, check=not args.no_github)
    status_hash = hashlib.sha1(rendered.encode("utf-8")).hexdigest()[:16]

    if args.seed:
        stamp = datetime.now(timezone.utc).isoformat(timespec="seconds")
        for row in rows:
            state["seen"][row_key(row)] = {"kind": kind(row), "seeded": stamp}
        state["status_hash"] = status_hash
        state["last_post"] = stamp
        save_json(args.state, state)
        print(f"Seeded {len(rows)} row(s) as already seen; nothing was posted.", file=sys.stderr)
        return 0

    new: List[Dict] = []
    for row in rows:
        k = row_key(row)
        if k in state["seen"]:
            continue
        stamp = parse_time(row.get("Ώρα", ""))
        pin = PIN.search(row["Κείμενο"])
        new.append(
            {
                "key": k,
                "kind": kind(row),
                "when": f"{stamp.day:02d} {MONTHS[stamp.month - 1]} {stamp:%H:%M}" if stamp else row.get("Ώρα", ""),
                "iso": stamp.isoformat() if stamp else "9999",
                "version": row.get("Έκδοση", ""),
                "page": row.get("Σελίδα", "/"),
                "text": row["Κείμενο"],
                "pin": {"stop": pin.group(1), "lat": pin.group(2), "lon": pin.group(3)} if pin else None,
            }
        )
    new.sort(key=lambda r: r["iso"])
    new = [r for r in new if r["kind"] != "test"]

    status_changed = bool(state.get("status_hash")) and state["status_hash"] != status_hash

    if not new and not status_changed:
        print(
            f"No new rows and no status change ({len(rows)} rows in the export, "
            f"{len(state['seen'])} seen). Nothing to post.",
            file=sys.stderr,
        )
        return 0

    body = build_comment(new, status, args.repo, gh_cache, status_changed, check=not args.no_github)
    print(body)

    if args.post:
        out = subprocess.run(
            ["gh", "issue", "comment", str(args.post), "--repo", args.repo, "--body-file", "-"],
            input=body, text=True, capture_output=True,
        )
        if out.returncode != 0:
            print(out.stderr.strip(), file=sys.stderr)
            return 1
        for r in new:
            state["seen"][r["key"]] = {
                "kind": r["kind"],
                "at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                "when": r["when"],
            }
        state["status_hash"] = status_hash
        state["last_post"] = datetime.now(timezone.utc).isoformat(timespec="seconds")
        save_json(args.state, state)
        print(f"Commented on #{args.post} and remembered {len(new)} row(s).", file=sys.stderr)
        print(out.stdout.strip(), file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
