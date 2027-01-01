"""Exercise the on-demand config and fallback without contacting a city."""

import fcntl
import json
import os
import runpy
import subprocess
import sys
import tomllib
from datetime import UTC, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

here = Path(__file__).parent
script = here.parents[2] / "modules/home/all/programs/gascity/foundry-events.py"
with TemporaryDirectory() as tmp:
    city = Path(tmp) / "city.toml"
    dest = city.with_name("foundry-events.toml")
    city.write_text('rigs = [{name="a",imports={gastown={}}}, {name="b"}]')
    args = [sys.executable, "-I", script, city, "witness.template.md", dest]
    subprocess.run(args, check=True)
    config = tomllib.loads(dest.read_text())
    assert config["orders"]["max_dispatches_per_tick"] == 12
    patches = config["patches"]
    assert [
        (s["template"], s.get("dir"), s["mode"]) for s in patches["named_session"]
    ] == [
        ("gastown.boot", None, "on_demand"),
        ("gastown.deacon", None, "on_demand"),
        ("gastown.witness", "a", "on_demand"),
    ]
    inode = dest.stat().st_ino
    subprocess.run(args, check=True)
    assert dest.stat().st_ino == inode
    dest.write_text("# custom")
    assert subprocess.run(args, capture_output=True, check=False).returncode != 0
    assert dest.read_text() == "# custom"

watch = runpy.run_path(str(here / "stale-sessions.py"))
alerts = watch["alerts"]
now = datetime(2026, 12, 31, 1, tzinfo=UTC)
stamp = "2026-12-31T00:45:00Z"
worker = {
    "id": "test",
    "state": "active",
    "template": "a/gastown.polecat",
    "last_active": stamp,
}
assert alerts([worker], now) == {"a/gastown.witness": ["test"]}
assert alerts([dict(worker, template="gastown.deacon")], now) == {
    "gastown.boot": ["test"]
}
assert alerts([dict(worker, template="a/gastown.witness")], now) == {
    "gastown.deacon": ["test"]
}
for change in (
    {"state": "asleep"},
    {"last_active": None},
    {"last_active": now.isoformat()},
    {"template": "gastown.mayor"},
):
    assert not alerts([worker | change], now)

target = "a/gastown.witness"
key = watch["dedup"](target, ["msg"], now)
assert key != watch["dedup"](target, ["other"], now)
assert key != watch["dedup"](target, ["msg"], now.replace(hour=2))
msg = {"id": "msg", "assignee": target}
assert watch["unread"](
    [dict(worker, template=target, state="asleep")],
    [
        msg,
        dict(msg, labels=["read"]),
        dict(msg, metadata={"mail.read": "true"}),
        dict(msg, id="again", labels=["read"], metadata={"mail.read": "false"}),
        dict(msg, metadata={"mail.dedup_key": key}),
        dict(msg, assignee="human"),
    ],
) == {target: ["msg", "again"]}

# A simultaneous scan yields. The cooldown can pick up a missed mail event.
snapshot = {"ok": True, "sessions": [dict(worker, template=target, state="asleep")]}
with (
    TemporaryDirectory() as tmp,
    patch.dict(os.environ, GC_CITY=tmp),
    patch(
        "subprocess.check_output",
        side_effect=list(map(json.dumps, (snapshot, snapshot, [msg]))),
    ),
    patch("subprocess.run") as send,
):
    runtime = Path(tmp) / ".gc/runtime"
    runtime.mkdir(parents=True)
    with (runtime / "supervisor-mail.lock").open("a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        with patch.object(sys, "argv", ["stale-sessions.py", "--mail-only"]):
            runpy.run_path(str(here / "stale-sessions.py"), run_name="__main__")
        send.assert_not_called()
    with patch.object(sys, "argv", ["stale-sessions.py"]):
        runpy.run_path(str(here / "stale-sessions.py"), run_name="__main__")
    send.assert_called_once()
    assert send.call_args.args[0][4] == target
