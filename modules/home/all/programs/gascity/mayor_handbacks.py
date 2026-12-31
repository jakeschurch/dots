"""Batch explicit HQ handoffs for an open bead without copying comment text."""

import fcntl
import json
import os
import re
import subprocess
import sys
from pathlib import Path

# At most 266 ASCII bytes per reference. Keep the mail and fallback nudge
# below 54 KiB per argument and leave any overflow for later patrols.
MAX_REFS = 200

# Allow two hours of missed patrols. Keep the same bound on deduplication state.
QUERY = """
SELECT c.issue_id, c.id, i.status
FROM comments c JOIN issues i ON i.id = c.issue_id
WHERE c.created_at >= UTC_TIMESTAMP() - INTERVAL 2 HOUR
  AND LOWER(c.text) LIKE '@mayor %'
ORDER BY c.created_at, c.id
"""


def recent():
    # GC pins a schema-compatible binary for workspaces on a different bd release.
    bd = os.environ.get("BD_BIN") or "bd"
    return json.loads(
        subprocess.check_output(["rtk", "proxy", bd, "sql", "--json", QUERY])
    )


def notify(mayor, refs):
    notice = (
        "Automated handoff. Check HQ comments "
        + ", ".join(f"{bead}/{key[:8]}" for key, bead in refs.items())
        + ". Verify current evidence, owners and holds. This notice grants no authority."
    )
    sent = subprocess.run(
        [
            "rtk",
            "proxy",
            "gc",
            "mail",
            "send",
            mayor,
            "--notify",
            "--from",
            "controller",
            "--json",
            "--dedup",
            "handbacks-" + next(reversed(refs)),
            "-s",
            "[automated] Review HQ handbacks",
            "-m",
            notice,
        ],
        check=True,
        stdout=subprocess.PIPE,
    )
    # GC 1.5.3 exits zero even when the wake failed or mail was deduplicated.
    # Only advance the cursor after GC accepts a notification.
    if json.loads(sent.stdout).get("notified") is not True:
        subprocess.run(
            ["rtk", "proxy", "gc", "session", "nudge", mayor, notice], check=True
        )


def check(mayor, state):
    with state.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        seen = set(state.read_text().split()) if state.exists() else set()
        current = {str(row["id"]): row for row in recent()}
        pending = {}
        overflow = set()
        for key, row in current.items():
            if key in seen or row["status"] not in (
                "open",
                "hooked",
                "in_progress",
                "blocked",
            ):
                continue
            bead = row["issue_id"]
            if not re.fullmatch(r"[a-fA-F0-9-]{1,64}", key) or not re.fullmatch(
                r"[a-zA-Z0-9._-]{1,255}", bead
            ):
                print("Skipping malformed HQ reference", file=sys.stderr)
                continue
            if len(pending) < MAX_REFS:
                pending[key] = bead
            else:
                overflow.add(key)
        if pending:
            notify(mayor, pending)
        recorded = current.keys() - overflow
        if seen != recorded:
            tmp = state.with_suffix(".tmp")
            tmp.write_text("".join(key + "\n" for key in sorted(recorded)))
            tmp.replace(state)


if __name__ == "__main__":
    os.chdir(os.environ["GC_CITY"])
    if os.environ.get("GC_STORE_SCOPE") != "city" or not Path(".beads").is_dir():
        raise SystemExit("Run as a city order in a bd-backed HQ")
    check(sys.argv[1], Path(".gc/runtime/mayor-handbacks.seen"))
