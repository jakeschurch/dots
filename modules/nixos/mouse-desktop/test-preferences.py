import os
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).resolve().with_name("preferences.py")
with tempfile.TemporaryDirectory() as tmp:
    os.environ["HOME"] = tmp
    os.chdir(tmp)
    config = Path(".config/kwinrc")
    config.parent.mkdir()
    config.write_text("[ElectricBorders]\nTopLeft=ApplicationLauncher\nOther=private\n")
    settings = Path(".local/state/noctalia/settings.toml")
    settings.parent.mkdir(parents=True)
    settings.write_text("""
[theme]
mode = "dark"
[dock]
pinned = ["bitwarden", "private", "steam"]
[widget.taskbar]
pinned = ["steam", "private", "firefox.desktop"]
[hot_corners]
enabled = false
delay_ms = 450
[hot_corners.bottom_left]
action = "command"
command = "private"
""")
    command = [sys.executable, script]
    subprocess.run(command + ["export"], check=True)
    snapshot = Path("desktop.json")
    original = snapshot.read_bytes()
    inode = snapshot.stat().st_ino
    assert b"private" not in original
    assert subprocess.call(command + ["restore"], stderr=subprocess.DEVNULL)
    config.unlink()
    settings.unlink()
    subprocess.run(command + ["restore"], check=True)
    assert 'mode = "dark"' in settings.read_text()
    assert 'pinned = ["steam", "firefox.desktop"]' in settings.read_text()
    assert '[dock]\npinned = ["bitwarden", "steam"]' in settings.read_text()
    assert "enabled = false" in settings.read_text()
    assert "delay_ms = 450" in settings.read_text()
    assert "TopLeft=ApplicationLauncher" in config.read_text()
    subprocess.run(command + ["export"], check=True)
    assert original == snapshot.read_bytes()
    assert snapshot.stat().st_ino == inode
    settings.write_text("[hot_corners]\ndelay_ms = 2001\n")
    assert subprocess.call(command + ["export"], stderr=subprocess.DEVNULL)
    assert original == snapshot.read_bytes()
    settings.unlink()
    config.write_text("[ElectricBorders]\nTopLeft=private\n")
    assert subprocess.call(command + ["export"], stderr=subprocess.DEVNULL)
    assert original == snapshot.read_bytes()
