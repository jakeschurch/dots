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
        return subprocess.check_output(
            ["gc", *args], cwd=home, env=env, text=True, stderr=subprocess.PIPE
        )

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
        assert "rtk gc formula list --rig <rig>" in prompt
        assert "rtk gc sling <target> <bead-id> --on <formula>" in prompt
        assert "Use a compatible formula whenever one is available." in prompt
        assert "including `--no-formula`, comment on the bead" in prompt
        assert "session wait mayor" in prompt and "mail send mayor --notify" in prompt
        assert not (home / city / "orders/mayor-handbacks.toml").exists()
        formulas = json.loads(gc("--city", city, "formula", "list", "--json"))
        names = {f["name"] for f in formulas["formulas"]}
        assert "review" in names and "mol-forgejo" not in names

    assert "You coordinate only." not in init("minimal", "--template", "minimal")
    custom = home / "custom/agents/mayor/prompt.template.md"
    custom.parent.mkdir(parents=True)
    custom.write_text("Keep my Mayor")
    assert "Keep my Mayor" in init("custom", "--preserve-existing")

    # Only the stock Gas City template with a Dolt-backed HQ gets the order.
    # Stop after scaffolding, before GC would initialize a database. The
    # temporary HOME intentionally has no Dolt author configured.
    def scaffold(city, *args):
        try:
            init(city, *args)
        except subprocess.CalledProcessError as error:
            if (
                "city created, but startup is blocked by Dolt author identity"
                not in error.stderr
            ):
                raise

    env["GC_BEADS"] = "bd"
    scaffold("dolt")
    order = Path("orders/mayor-handbacks.toml")
    assert (home / "dolt" / order).read_bytes() == Path(__file__).with_name(
        order.name
    ).read_bytes()
    scaffold("bare", "--template", "minimal")
    assert not (home / "bare" / order).exists()
    existing = home / "preserved" / order
    existing.parent.mkdir(parents=True)
    existing.write_text('[order]\ntrigger = "manual"\nexec = "true"\n')
    scaffold("preserved", "--preserve-existing")
    assert 'exec = "true"' in existing.read_text()
