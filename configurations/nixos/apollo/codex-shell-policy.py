"""Manage shell inheritance and Foundry's supervised Codex directories."""

import hashlib
import tomllib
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
    "XDG_RUNTIME_DIR",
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
if policy.get("inherit") != "all" or policy.get("include_only") != allowed:
    policy["inherit"] = "all"
    policy["include_only"] = tomlkit.item(allowed).multiline(True)

# Reuse Boot's approvals only for the identical reviewed GC 1.5.3 file.
GC_HOOKS = "0a3c23961e9c1c01b9c02208c2ac4d8cb8197c4b8b9359675f38f2db5cfa7474"


def reviewed_hooks(folder):
    hooks = folder / ".codex/hooks.json"
    return (
        hooks.is_file()
        and hooks.resolve() == hooks
        and hashlib.sha256(hooks.read_bytes()).hexdigest() == GC_HOOKS
    )


def copy_hook_approvals(state, boot, folder):
    if not reviewed_hooks(boot) or not reviewed_hooks(folder):
        return
    for hook in (
        "pre_compact:0:0",
        "session_start:0:0",
        "session_start:1:0",
        "user_prompt_submit:0:0",
        "user_prompt_submit:0:1",
    ):
        entry = state.get(f"{boot}/.codex/hooks.json:{hook}", {})
        if entry.get("trusted_hash") and entry.get("enabled", True):
            key = f"{folder}/.codex/hooks.json:{hook}"
            if key not in state:
                state[key] = {"trusted_hash": entry["trusted_hash"]}


# Trust exact controller directories only. Never inherit trust into checkouts.
city = Path.home() / "Projects/nix-foundry"
manifest = city / "city.toml"
if manifest.is_file() and manifest.resolve() == manifest:
    agents = city / ".gc/agents"
    folders = [agents / role for role in ("mayor", "deacon", "boot")]
    for rig in tomllib.loads(manifest.read_text()).get("rigs", []):
        name = rig["name"]
        if name and name not in (".", "..") and Path(name).name == name:
            folders.append(agents / name / "witness")
    for folder in folders:
        if folder.is_dir() and folder.resolve() == folder:
            projects = doc.setdefault("projects", tomlkit.table())
            project = projects.setdefault(str(folder), tomlkit.table())
            if project.setdefault("trust_level", "trusted") == "trusted":
                copy_hook_approvals(
                    doc.get("hooks", {}).get("state", {}), agents / "boot", folder
                )

updated = tomlkit.dumps(doc).encode()
if original == updated:
    raise SystemExit(0)
with NamedTemporaryFile(dir=path.parent, delete_on_close=False) as tmp:
    tmp.write(updated)
    tmp.close()
    # Detect intervening saves. Other writers can still race the final rename.
    if (
        path.parent.is_symlink()
        or path.is_symlink()
        or (path.read_bytes() if path.exists() else None) != original
    ):
        raise SystemExit(f"{path} changed during activation, please retry")
    Path(tmp.name).replace(path)
