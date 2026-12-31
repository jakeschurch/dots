"""Check the packaged gc without registering a city or starting agents."""

import json
import os
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

with TemporaryDirectory() as tmp:
    home = Path(tmp)
    env = {"PATH": os.environ["PATH"], "HOME": tmp, "GC_BEADS": "file"}

    def gc(*args):
        return subprocess.check_output(["gc", *args], cwd=home, env=env, text=True)

    def init(city, *args):
        gc(
            "init",
            "--no-start",
            "--skip-provider-readiness",
            "--default-provider",
            "codex",
            *args,
            city,
        )
        return gc("--city", city, "prime", "mayor", "--strict")

    for city, flags in [("default-city", []), ("explicit", ["--template", "gascity"])]:
        prompt = init(city, *flags)
        assert (
            "You coordinate only." in prompt and "rtk gc prime mayor --strict" in prompt
        )
        assert "{{" not in prompt and "mol-polecat-report" not in prompt
        formulas = json.loads(gc("--city", city, "formula", "list", "--json"))
        names = {f["name"] for f in formulas["formulas"]}
        assert "review" in names and "mol-forgejo" not in names

    assert "You coordinate only." not in init("minimal", "--template", "minimal")
    custom = home / "custom/agents/mayor/prompt.template.md"
    custom.parent.mkdir(parents=True)
    custom.write_text("Keep my Mayor")
    assert "Keep my Mayor" in init("custom", "--preserve-existing")
