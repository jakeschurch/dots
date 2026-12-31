"""Offline test of the order with simulated BD rows and mail delivery."""

import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import mayor_handbacks as order

rows = [
    {"id": "feed0001-abcd", "issue_id": "demo-23", "status": "open"},
    {"id": 42, "issue_id": "demo-1.5", "status": "blocked"},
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
    order.check("mayor", state)
    rows[-1]["status"] = "open"
    order.check("mayor", state)
    send.assert_called_once()
    args = send.call_args.args[0]
    assert "mayor" in args and "--notify" in args and "--dedup" in args
    assert "demo-23/feed0001, demo-1.5/42" in args[-1] and "demo-closed" not in args[-1]
    order.check("gastown.mayor", Path(tmp) / "another-city.seen")
    assert "gastown.mayor" in send.call_args.args[0]
