"""Offline test of the order with simulated BD rows and mail delivery."""

import os
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import mayor_handbacks as order

for pin in ("", "/example/pinned bd"):
    with (
        patch.dict(os.environ, BD_BIN=pin),
        patch.object(subprocess, "check_output", return_value=b"[]") as query,
    ):
        assert order.recent() == []
        assert query.call_args.args[0][2:5] == [pin or "bd", "sql", "--json"]

rows = [
    {"id": "feed0001-abcd", "issue_id": "demo-23", "status": "open"},
    {"id": 42, "issue_id": "demo-1.5", "status": "blocked"},
    {"id": 44, "issue_id": "demo-hook", "status": "hooked"},
    {"id": 43, "issue_id": "demo-closed", "status": "closed"},
]
with (
    TemporaryDirectory() as tmp,
    patch.object(order, "recent", return_value=rows),
    patch.object(subprocess, "run") as send,
):
    state = Path(tmp) / "test.seen"
    send.side_effect = subprocess.CalledProcessError(1, "gc")
    try:
        order.check("mayor", state)
    except subprocess.CalledProcessError:
        pass
    else:
        raise AssertionError("failed send marked successful")
    assert not state.exists()
    send.reset_mock(side_effect=True)
    send.return_value.stdout = b'{"ok":true,"notified":true}'
    order.check("mayor", state)
    rows[-1]["status"] = "open"
    rows[-2]["status"] = "in_progress"
    order.check("mayor", state)
    send.assert_called_once()
    args = send.call_args.args[0]
    assert "mayor" in args and "--notify" in args and "--dedup" in args
    assert args[args.index("--from") + 1] == "controller" and "--json" in args
    assert "demo-23/feed0001, demo-1.5/42" in args[-1] and "demo-closed" not in args[-1]
    assert "demo-hook/44" in args[-1]

    # Mail creation can succeed without a wake. Retry the nudge even if
    # the next mail send is suppressed as a duplicate.
    other = Path(tmp) / "another-city.seen"
    send.side_effect = [
        subprocess.CompletedProcess([], 0, stdout=b'{"ok":true}'),
        subprocess.CalledProcessError(1, "gc"),
        subprocess.CompletedProcess([], 0, stdout=b'{"ok":true,"already_done":true}'),
        subprocess.CompletedProcess([], 0),
    ]
    try:
        order.check("gastown.mayor", other)
    except subprocess.CalledProcessError:
        pass
    assert not other.exists()
    order.check("gastown.mayor", other)
    assert other.exists()
    for call in send.call_args_list[2::2]:
        assert call.args[0][3:6] == ["session", "nudge", "gastown.mayor"]

    # A burst must drain in bounded batches without skipping the overflow.
    rows[:] = [
        {"id": i, "issue_id": "a" * 255, "status": "open"}
        for i in range(order.MAX_REFS + 1)
    ]
    send.reset_mock(side_effect=True)
    backlog = Path(tmp) / "burst.seen"
    order.check("mayor", backlog)
    assert len(backlog.read_text().splitlines()) == order.MAX_REFS
    order.check("mayor", backlog)
    order.check("mayor", backlog)
    assert len(backlog.read_text().splitlines()) == len(rows)
    assert send.call_count == 2
    assert all(len(call.args[0][-1]) < 54 * 1024 for call in send.call_args_list)
