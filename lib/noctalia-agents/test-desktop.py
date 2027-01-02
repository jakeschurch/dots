"""Run with the built Noctalia agents plugin directory as the argument."""

import json
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path
from uuid import uuid4


def check(plugin, home):
    cache = home / "cache"
    cache.mkdir()
    sessions = home / "sessions" / "test"
    sessions.mkdir(parents=True)
    state = sqlite3.connect(home / "state_5.sqlite")
    state.execute("""CREATE TABLE threads(id, rollout_path, cwd, name, title, first_user_message,
        git_branch, model, reasoning_effort, updated_at_ms, updated_at, agent_path, source,
        archived, thread_source, attached_thread_parent_id)""")
    history = sqlite3.connect(home / "thread_history_1.sqlite")
    history.execute("CREATE TABLE thread_turns(thread_id, rollout_ordinal, status)")
    files = []
    for name in ("busy", "idle", "archived", "guardian", "duplicate"):
        thread = str(uuid4())
        path = sessions / f"rollout-test-{thread}.jsonl"
        files.append(path.open("w"))
        state.execute(
            "INSERT INTO threads(id, rollout_path, name, source, archived) VALUES (?,?,?,?,?)",
            (
                thread,
                str(path),
                name * 40000 if name == "idle" else name,
                "subagent" if name == "guardian" else "vscode",
                name == "archived",
            ),
        )
        history.execute("INSERT INTO thread_turns VALUES (?,1,'inProgress')", (thread,))
        if name == "idle":
            history.execute(
                "INSERT INTO thread_turns VALUES (?,2,'completed')", (thread,)
            )
    state.commit()
    history.commit()

    def poll():
        result = subprocess.check_output([plugin / "scripts/codex.sh", cache, home])
        return sorted(
            (s["title"], s.get("mode"), s["status"])
            for s in json.loads(result)["sessions"]
        )

    # Give one process multiple open rollouts and a CLI process the last thread.
    binary = home / "codex"
    binary.symlink_to(Path("/proc/self/exe").resolve())
    for name in ("app-server", "cli"):
        (home / name).write_text("import sys; sys.stdin.read()")
    with subprocess.Popen([binary, "cli"], cwd=home, stdin=subprocess.PIPE) as cli:
        start = Path(f"/proc/{cli.pid}/stat").read_text().split()[21]
        (cache / "codex-map.tsv").write_text(f"{cli.pid}\t{start}\t{thread}\t1\n")
        with subprocess.Popen(
            [binary, "-B", "-s", "app-server"],
            cwd=home,
            stdin=subprocess.PIPE,
            pass_fds=[f.fileno() for f in files],
        ):
            for f in files:
                f.close()
            assert poll() == [
                ("busy", "Desktop", "busy"),
                ("duplicate", None, "idle"),
                ("idle" * 30, "Desktop", "idle"),
            ]
        assert poll() == [("duplicate", None, "idle")]
    assert poll() == []


with tempfile.TemporaryDirectory() as tmp:
    check(Path(sys.argv[1]).resolve(), Path(tmp))
