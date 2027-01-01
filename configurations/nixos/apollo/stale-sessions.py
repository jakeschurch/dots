"""Periodic backstop for stale Gas City workers. Never restart or unhold a worker."""

import fcntl
import hashlib
import json
import os
import subprocess
import sys
from datetime import UTC, datetime, timedelta
from pathlib import Path


def alerts(sessions, now):
    # No activity timestamp means unknown, including most sleeping sessions.
    targets = {}
    for s in sessions:
        if s["state"] != "active":
            continue
        template = s["template"]
        if template == "gastown.deacon":
            target = "gastown.boot"
        elif template.endswith("/gastown.polecat"):
            target = template.rsplit("/", 1)[0] + "/gastown.witness"
        elif template.endswith(("/gastown.witness", "/gastown.refinery")) or (
            template == "codex" and s.get("agent_name", "").startswith("farm-")
        ):
            target = "gastown.deacon"
        else:
            continue
        stamp = s.get("last_active")
        if not stamp or stamp.startswith("0001-"):
            continue
        if now - datetime.fromisoformat(stamp) >= timedelta(minutes=15):
            targets.setdefault(target, []).append(s["id"])
    return targets


def unread(sessions, messages):
    # Stock polecats can send HELP without --notify. Never alert on our own mail.
    recipients = {}
    for s in sessions:
        target = s["template"]
        if target in ("gastown.boot", "gastown.deacon") or target.endswith(
            "/gastown.witness"
        ):
            recipients[s["id"]] = recipients[target] = target
    pending = {}
    for msg in messages:
        target = recipients.get(msg.get("assignee"))
        meta = msg.get("metadata") or {}
        read = meta.get("mail.read", "read" in (msg.get("labels") or []))
        if not target or read in (True, "true"):
            continue
        if meta.get("mail.dedup_key", "").startswith("foundry-alert-"):
            continue
        pending.setdefault(target, []).append(msg["id"])
    return pending


def census(*args):
    # The cached API session view omits agent_name.
    return json.loads(
        subprocess.check_output(
            ["rtk", "gc", *args, "--json"], env={**os.environ, "GC_NO_API": "1"}
        )
    )


def dedup(target, ids, now):
    # GC otherwise suppresses reminders until the first alert is archived.
    digest = hashlib.sha256(",".join(sorted(ids)).encode()).hexdigest()[:20]
    return f"foundry-alert-{target}-{now:%Y%m%d%H}-{digest}"


def notify(pending, now, *, stale=False):
    for target, ids in pending.items():
        message = "Triage and archive handled inbox alerts. Respect holds. $ponytail:ponytail full."
        if stale:
            message += (
                " Check for stalled assignments, ignoring idle workers and waits, on sessions "
                + ", ".join(ids)
            )
        subprocess.run(
            [
                "rtk",
                "gc",
                "mail",
                "send",
                target,
                "--notify",
                "--from",
                "controller",
                "--dedup",
                dedup(target, ids, now),
                "-s",
                "Check supervision requests",
                "-m",
                message,
            ],
            check=True,
        )


def check_mail(sessions, now):
    # GC advances the event cursor before exec, so the 15m order must retry.
    # GC mail dedup is a read followed by a write. Never race another scan.
    lock = Path(os.environ["GC_CITY"]) / ".gc/runtime/supervisor-mail.lock"
    with lock.open("a") as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        messages = census("bd", "list", "--type=message", "--status=open", "--limit=0")
        notify(unread(sessions, messages), now)


if __name__ == "__main__":
    result = census("session", "list")
    if not result["ok"]:
        raise SystemExit("Session census failed")
    sessions = result["sessions"]
    now = datetime.now(UTC)
    if "--mail-only" not in sys.argv:
        notify(alerts(sessions, now), now, stale=True)
    check_mail(sessions, now)
