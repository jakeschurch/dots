"""Exercise the installed Gas City controller offline. Only worker results are simulated."""

import json
import os
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


def test_delivery(city, outcomes, expected):
    def gc(*args):
        return subprocess.check_output(
            ["gc", *args],
            cwd=city,
            env={
                "PATH": os.environ["PATH"],
                "HOME": str(city.parent),
                "GC_BEADS": "file",
            },
            text=True,
            stderr=subprocess.PIPE,
        )

    (city / ".gc").mkdir(parents=True)
    (city / "formulas").mkdir()
    formula = Path(__file__).with_name("mol-forgejo.toml").resolve()
    (city / "formulas" / formula.name).symlink_to(formula)
    (city / "city.toml").write_text(
        """
[workspace]
provider = "codex"
[providers.codex]
base = "builtin:codex"
[beads]
provider = "file"
[session]
provider = "fake"
[[agent]]
name = "control-dispatcher"
"""
    )
    root = json.loads(gc("sling", "codex", "Fixture", "--on", "mol-forgejo", "--json"))[
        "workflow_id"
    ]
    store = city / ".gc/beads.json"

    def steps(data):
        return {
            b["metadata"]["gc.step_ref"].removeprefix("mol-forgejo."): b
            for b in data["beads"]
            if b.get("metadata", {}).get("gc.root_bead_id") == root
        }

    for name, outcome, ready in outcomes:
        data = json.loads(store.read_text())
        graph = steps(data)
        ids = {b["id"] for b in json.loads(gc("ready", "--json"))}
        workers = {
            key
            for key, bead in graph.items()
            if bead["id"] in ids and bead["metadata"].get("gc.routed_to") == "codex"
        }
        assert workers == ready, (name, workers)
        bead = graph[name]
        brief = bead["description"]
        assert brief.startswith("Before any Git command in a shared checkout")
        assert "GIT_OPTIONAL_LOCKS=0" in brief.split("Before Git fetch", 1)[0]
        assert "Before Git fetch" in brief
        assert "gc convoy status " in brief and "{{convoy_id}}" not in brief
        assert "gc bd show <delivery-id>" in brief
        assert "wait for it before writing" in brief and "GC_RUNTIME_EPOCH" in brief
        if name == "publish":
            assert "rtk proxy tea pulls create" in brief
            assert "--description-file <file>" in brief
            assert "rtk proxy tea pulls edit" in brief
            assert "rtk proxy tea pulls <number> --output json" in brief
            assert "Compare the decoded body to the full intended text" in brief
        bead["status"] = "closed"
        bead["closed_at"] = bead["updated_at"]
        if outcome:
            bead["metadata"]["gc.outcome"] = outcome
        store.write_text(json.dumps(data))
        gc("workflow", "control", graph[name + "-scope-check"]["id"])

    gc("workflow", "control", graph["workflow-finalize"]["id"])
    data = json.loads(store.read_text())
    workflow = next(b for b in data["beads"] if b["id"] == root)
    assert workflow["status"] == "closed"
    assert workflow["metadata"]["gc.outcome"] == expected
    if name != "land":
        assert steps(data)["land"]["metadata"]["gc.outcome"] == "skipped"


if __name__ == "__main__":
    publish = ("publish", "pass", {"publish"})
    first = ("correctness", "pass", {"correctness", "quality"})
    both = [publish, first, ("quality", "pass", {"quality"})]
    with TemporaryDirectory() as tmp:
        base = Path(tmp)
        test_delivery(base / "merged", [*both, ("land", "pass", {"land"})], "pass")
        test_delivery(base / "stale", [*both, ("land", "fail", {"land"})], "fail")
        test_delivery(base / "missing", [("publish", None, {"publish"})], "fail")
        test_delivery(
            base / "incomplete",
            [
                publish,
                ("quality", "pass", {"correctness", "quality"}),
                ("correctness", None, {"correctness"}),
            ],
            "fail",
        )
        test_delivery(
            base / "rejected",
            [publish, first, ("quality", "fail", {"quality"})],
            "fail",
        )
