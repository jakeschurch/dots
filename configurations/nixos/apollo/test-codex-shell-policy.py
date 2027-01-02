"""Run with the same Python and tomlkit as the Apollo activation."""

import subprocess
import sys
import tomllib
from pathlib import Path
from tempfile import TemporaryDirectory

script = Path(__file__).with_name("codex-shell-policy.py")


def activate(home, *, reject=False):
    result = subprocess.run(
        [sys.executable, "-I", script],
        env={"HOME": str(home)},
        capture_output=True,
        check=False,
    )
    assert (result.returncode != 0) == reject, result.stderr


with TemporaryDirectory() as tmp:
    home = Path(tmp)
    path = home / ".codex/config.toml"
    alt = home / ".codex-alt/config.toml"
    alt.parent.mkdir()
    alt.write_bytes(b"private = true")
    path.parent.symlink_to(alt.parent)
    activate(home, reject=True)
    path.parent.unlink()
    path.parent.mkdir()
    path.symlink_to(alt)
    activate(home, reject=True)
    assert alt.read_bytes() == b"private = true"
    path.unlink()

    original = 'title = "café"\n[shell_environment_policy]\ninherit = "core"\n'.encode()
    malformed = original + b"# \xff"
    path.write_bytes(malformed)
    activate(home, reject=True)
    assert path.read_bytes() == malformed

    path.write_bytes(original + b'[shell_environment_policy.set]\nKEEP = "yes"')
    activate(home)
    config = tomllib.loads(path.read_text())
    assert config["title"] == "café"
    policy = config["shell_environment_policy"]
    assert policy["set"] == {"KEEP": "yes"}
    assert policy["inherit"] == "all"
    assert {"SSH_AUTH_SOCK", "GC_AGENT", "GC_SESSION_ID"} <= set(policy["include_only"])
    assert "TMUX_TMPDIR" in policy["include_only"]
    assert "XDG_RUNTIME_DIR" in policy["include_only"]
    assert "GC_RUNTIME_EPOCH" in policy["include_only"]
    assert "BEADS_HOLDER_TOKEN" not in policy["include_only"]
    assert "GC_INSTANCE_TOKEN" not in policy["include_only"]
    before = path.stat()
    assert before.st_mode & 0o777 == 0o600
    activate(home)
    assert path.stat().st_ino == before.st_ino

    city = home / "Projects/nix-foundry"
    agents = city / ".gc/agents"
    for name in ("boot", "deacon", "demo/witness", "other/witness", "unknown/witness"):
        (agents / name).mkdir(parents=True)
    (agents / "redirect").symlink_to(agents / "unknown")
    (city / "city.toml").write_text(
        'rigs = [{name="demo"}, {name="redirect"}, {name="other"}, {name="../unknown"}]\n'
    )
    with path.open("a") as stream:
        stream.write(
            f'\n[projects."{agents}/other/witness"]\ntrust_level = "untrusted"\n'
        )
    activate(home)
    projects = tomllib.loads(path.read_text())["projects"]
    assert projects == {
        str(agents / name): {"trust_level": level}
        for name, level in (
            ("boot", "trusted"),
            ("deacon", "trusted"),
            ("demo/witness", "trusted"),
            ("other/witness", "untrusted"),
        )
    }
    before = path.stat()
    activate(home)
    assert path.stat().st_ino == before.st_ino
