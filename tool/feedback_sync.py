#!/usr/bin/env python3
"""Read private feedback, group it for human review and optionally update #74."""

import argparse
import csv
import hashlib
import json
import os
import re
import subprocess
import urllib.request
from datetime import datetime, timezone
from typing import Dict, Optional

SHEET = "1t0OIZ7bz-C6XjuJHWlGcQD86PrAkIVLf-gdoBkJ5hw8"
COLUMNS = ["Ώρα", "Κείμενο", "Έκδοση", "Σελίδα"]
PIN = re.compile(r"#stopfix\s+stop=(\S+)\s+lat=(-?[\d.]+)\s+lon=(-?[\d.]+)")
TEST = re.compile(r"σβήσ|Δοκιμή|test row", re.IGNORECASE)
TOPICS = {
    "Location": r"\bgps\b|τοποθεσ|εντοπισ|location",
    "Arrivals": r"αφίξ|άφιξ|αφιξ|arrival|\beta\b",
    "Route planning": r"διαδρομ|δρομολ|route|planner",
    "App stability": r"crash|κρασάρ|κολλά|παγών",
}


def parse_rows(values):
    if not values or values[0][:4] != COLUMNS:
        raise ValueError("Expected Feedback columns A:D")
    rows = []
    for cells in values[1:]:
        if not any(cells):
            continue
        if len(cells) < 2 or not cells[0] or not cells[1]:
            raise ValueError("Incomplete feedback row, check the tab")
        rows.append(dict(zip(COLUMNS, cells)))
    return rows


def read_sheet(token):
    url = f"https://sheets.googleapis.com/v4/spreadsheets/{SHEET}/values/Feedback!A:D"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(req, timeout=60) as response:
        return parse_rows(json.loads(response.read()).get("values", []))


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


def triage(rows, seen):
    pending = {}
    for row in rows:
        key = row_key(row)
        category = kind(row)
        if key in seen or category == "test":
            continue
        topic = "Stop pin" if category == "pin" else next(
            (name for name, pattern in TOPICS.items() if re.search(pattern, row["Κείμενο"], re.I)),
            "Other")
        pending[key] = {"kind": category, "topic": topic}
    return pending


def summary(pending):
    lines = ["**Feedback for human review**", "",
             "Check the private Feedback tab before assigning priority or opening a child issue.", ""]
    for topic in sorted({item["topic"] for item in pending.values()}):
        keys = sorted(key for key, item in pending.items() if item["topic"] == topic)
        lines.append(f"- {topic} · {len(keys)} · " + ", ".join(f"`{key}`" for key in keys))
    return "\n".join(lines)


def posted_keys(comments):
    return {key for comment in comments
            if comment["user"]["login"] == "github-actions[bot]"
            and comment["body"].startswith("**Feedback for human review**")
            for key in re.findall(r"`([0-9a-f]{16})`", comment["body"])}


def sync(rows, state, status, repo, issue, check):
    pending = triage(rows, state["seen"])
    rendered = status_block(status, repo, {}, check=check)
    digest = hashlib.sha1(rendered.encode()).hexdigest()[:16]
    changed = digest != state.get("status_hash")

    stamp = datetime.now(timezone.utc).isoformat(timespec="seconds")
    recovered = set()
    marker = f"<!-- feedback-status:{digest} -->"
    if issue:
        result = subprocess.run(
            ["gh", "api", "--paginate", "--slurp", f"repos/{repo}/issues/{issue}/comments?per_page=100"],
            capture_output=True, text=True, check=True, timeout=60)
        comments = [c for page in json.loads(result.stdout) for c in page]
        recovered = posted_keys(comments)
        # A comment can succeed while the state push fails. Only the latest
        # published table is authoritative, even if a status later reverts.
        for comment in reversed(comments):
            if comment["user"]["login"] == "github-actions[bot]":
                match = re.search(r"<!-- feedback-status:([0-9a-f]{16}) -->", comment["body"])
                if match:
                    changed = match[1] != digest
                    break
    if not pending and not changed and digest == state.get("status_hash"):
        return False

    unseen = {key: item for key, item in pending.items() if key not in recovered}
    unseen = dict(list(unseen.items())[:100])
    if unseen or changed:
        body = summary(unseen) if unseen else "**Feedback status update**"
        if changed:
            body += f"\n\n{rendered}\n\n{marker}"
        if issue:
            subprocess.run(["gh", "issue", "comment", str(issue), "--repo", repo, "--body-file", "-"],
                           input=body, text=True, check=True, timeout=60)
        else:
            print(body)
    if not issue:
        return False
    for key, item in pending.items():
        if key not in unseen and key not in recovered:
            continue
        state["seen"][key] = dict(item, status="triaged", last_checked=stamp,
                                  issue_url=f"https://github.com/{repo}/issues/{issue}")
    state.update(status_hash=digest, last_post=stamp)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", help="local export for offline testing")
    parser.add_argument("--state", default="docs/feedback/seen.json")
    parser.add_argument("--status", default="docs/feedback/status.json")
    parser.add_argument("--repo", default="angelospk/athens-transit-app")
    parser.add_argument("--post", type=int, metavar="ISSUE")
    parser.add_argument("--no-github", action="store_true")
    args = parser.parse_args()
    if args.csv:
        with open(args.csv, encoding="utf-8-sig", newline="") as source:
            rows = parse_rows(list(csv.reader(source)))
    else:
        rows = read_sheet(os.environ.pop("SHEETS_TOKEN"))
    state = load_json(args.state, None)
    if not state or not state.get("seen"):
        parser.error("Missing feedback baseline")
    status = load_json(args.status, {})
    if sync(rows, state, status, args.repo, args.post, not args.no_github):
        save_json(args.state, state)


if __name__ == "__main__":
    main()
