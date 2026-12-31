"""Manage only shell inheritance in Apollo's writable primary Codex config."""

from pathlib import Path
from tempfile import NamedTemporaryFile

import tomlkit

# Codex applies include_only after inheritance. Core drops GC identity and SSH.
allowed = [
    "PATH",
    "HOME",
    "USER",
    "LOGNAME",
    "SHELL",
    "LANG",
    "LC_ALL",
    "LC_CTYPE",
    "TMPDIR",
    "TEMP",
    "TMP",
    "SSH_AUTH_SOCK",
    "TMUX_TMPDIR",
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS",
    "CLAUDE_CODE_EXPERIMENTAL_CODE_MODE",
    "GC_AGENT",
    "GC_SESSION_ID",
    "GC_SESSION_NAME",
    "GC_ALIAS",
    "GC_TEMPLATE",
    "GC_SESSION_ORIGIN",
    "GC_RUNTIME_EPOCH",
]

path = Path.home() / ".codex" / "config.toml"
if path.parent.is_symlink() or path.is_symlink():
    raise SystemExit(f"Refusing to manage {path} through a symlink")
path.parent.mkdir(mode=0o700, exist_ok=True)
original = path.read_bytes() if path.exists() else None
doc = tomlkit.parse((original or b"").decode("utf-8"))
policy = doc.setdefault("shell_environment_policy", tomlkit.table())
if policy.get("inherit") == "all" and policy.get("include_only") == allowed:
    raise SystemExit(0)

policy["inherit"] = "all"
policy["include_only"] = tomlkit.item(allowed).multiline(True)
with NamedTemporaryFile(dir=path.parent, delete_on_close=False) as tmp:
    tmp.write(tomlkit.dumps(doc).encode())
    tmp.close()
    # Detect intervening saves. Other writers can still race the final rename.
    if (
        path.parent.is_symlink()
        or path.is_symlink()
        or (path.read_bytes() if path.exists() else None) != original
    ):
        raise SystemExit(f"{path} changed during activation, please retry")
    Path(tmp.name).replace(path)
