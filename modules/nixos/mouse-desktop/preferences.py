"""Export reviewed desktop settings or explicitly restore into a fresh profile."""

import configparser
import json
import os
import sys
import tempfile
import tomllib
from pathlib import Path

schemes = {"BreezeLight", "BreezeDark", "BreezeClassic"}
actions = {"None", "ShowDesktop", "ApplicationLauncher", "KRunner"}
with Path(__file__).with_name("noctalia.toml").open("rb") as defaults:
    noctalia = tomllib.load(defaults)
plugins = set(noctalia["plugins"]["enabled"])
bar_end = set(noctalia["bar"]["default"]["end"]) | {"caffeine", "widget"}
apps = {
    "dev.noctalia.luciole",
    "google-chrome",
    "com.google.Chrome",
    "steam",
    "firefox",
    "thunderbird",
    "org.kde.dolphin",
    "org.kde.gwenview",
    "org.kde.okular",
    "vlc",
    "spotify",
    "bitwarden",
    "Zoom",
}
allowed = {
    "noctalia": {
        "theme": {"mode": {"light", "dark", "auto"}},
        "bar.default": {"position": {"top", "bottom", "left", "right"}, "end": list},
        "widget.widget": {"type": {"vn1k/cursor:widget"}},
        "widget.brightness": {"peek": bool, "show_when_unavailable": bool},
        "widget.nightlight": {"type": {"nightlight"}},
        "widget.nightlight.actions": {
            "left": {"settings-open location", "nightlight-toggle"},
            "middle": {"nightlight-toggle"},
        },
        "nightlight": {
            "enabled": bool,
            "force": bool,
            "temperature_day": range(1000, 25001),
            "temperature_night": range(1000, 25001),
        },
        "brightness": {
            "enable_scheduled_brightness": bool,
            "scheduled_day_brightness": float,
            "scheduled_night_brightness": float,
            "minimum_brightness": float,
        },
        "hot_corners": {"enabled": bool, "delay_ms": range(2001)},
        "plugins": {"enabled": list},
        "dock": {"pinned": list},
        "widget.taskbar": {"pinned": list},
        **{
            f"hot_corners.{corner}": {
                "action": {"none", "launcher", "window-switcher", "control-center"}
            }
            for corner in ("top_left", "top_right", "bottom_right", "bottom_left")
        },
    },
    "luciole": {"browser": {"view_mode": {"list", "grid", "miller"}}},
    "kdeglobals": {"General": {"ColorScheme": schemes}},
    "kwinrc": {
        "ElectricBorders": dict.fromkeys(
            ("TopLeft", "TopRight", "BottomLeft", "BottomRight"), actions
        ),
        "Effect-overview": {"BorderActivate": set("01234567") | {"9", ""}},
        "Windows": {"ElectricBorderDelay": {str(i) for i in range(2001)}},
    },
}
directory = Path.home() / ".config"
toml_paths = {
    "noctalia": Path.home() / ".local/state/noctalia/settings.toml",
    "luciole": directory / "luciole/settings.toml",
}
snapshot = Path("desktop.json")


def read(path):
    parser = configparser.RawConfigParser(delimiters=("=",), strict=True)
    parser.optionxform = str
    with path.open() as source:
        parser.read_file(source)
    return parser


def select(data):
    result = {}
    for name, sections in allowed.items():
        for section, keys in sections.items():
            for key, choices in keys.items():
                value = data.get(name, {}).get(section, {}).get(key)
                if value is not None:
                    if choices is list:
                        if not isinstance(value, list) or not all(
                            isinstance(v, str) for v in value
                        ):
                            raise ValueError("Invalid preference list")
                        if section == "plugins":
                            value = [v for v in value if v in plugins]
                        elif section == "bar.default":
                            value = [v for v in value if v in bar_end]
                        else:
                            value = [
                                v for v in value if v.removesuffix(".desktop") in apps
                            ]
                    elif choices is float:
                        if type(value) not in (int, float) or not 0 <= value <= 1:
                            raise ValueError("Invalid brightness")
                    elif choices is bool:
                        if not isinstance(value, bool):
                            raise ValueError("Invalid switch")
                    elif isinstance(choices, range):
                        if type(value) is not int or value not in choices:
                            raise ValueError("Invalid integer preference")
                    elif value not in choices:
                        raise ValueError(
                            f"Unreviewed setting in {name}/{section}/{key}"
                        )
                    result.setdefault(name, {}).setdefault(section, {})[key] = value
    return result


def restore():
    data = json.loads(snapshot.read_text())
    if select(data) != data:
        raise ValueError("Unexpected settings")
    directory.mkdir(exist_ok=True)
    for name in data:
        if os.path.lexists(toml_paths.get(name, directory / name)):
            raise FileExistsError(name)
    for name, sections in data.items():
        if name in toml_paths:
            path = toml_paths[name]
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("x") as dest:
                if name == "luciole":
                    print("schema_version = 1", file=dest)
                for section, values in sections.items():
                    print(f"[{section}]", file=dest)
                    for key, value in values.items():
                        print(f"{key} = {json.dumps(value)}", file=dest)
            continue
        parser = configparser.RawConfigParser()
        parser.optionxform = str
        parser.read_dict(sections)
        with (directory / name).open("x") as dest:
            parser.write(dest, space_around_delimiters=False)


def export():
    data = {}
    for name, sections in allowed.items():
        path = toml_paths.get(name, directory / name)
        if path.is_file() and not path.is_symlink():
            if name in toml_paths:
                source = tomllib.loads(path.read_text())
                data[name] = {}
                for section in sections:
                    table = source
                    for part in section.split("."):
                        table = table.get(part, {})
                    if (
                        section.startswith("hot_corners.")
                        and table.get("action") == "command"
                    ):
                        continue
                    data[name][section] = table
                continue
            parser = read(path)
            data[name] = {
                section: dict(parser[section]) for section in parser.sections()
            }
    values = select(data)
    if not values:
        raise ValueError("No reviewed settings found")
    content = json.dumps(values, sort_keys=True, indent=2) + "\n"
    if (
        snapshot.is_file()
        and not snapshot.is_symlink()
        and snapshot.read_text() == content
    ):
        return
    with tempfile.NamedTemporaryFile(mode="w", dir=".", delete=False) as dest:
        dest.write(content)
    os.replace(dest.name, snapshot)


if __name__ == "__main__":
    try:
        {"export": export, "restore": restore}[sys.argv[1]]()
    except (configparser.Error, ValueError, TypeError, AttributeError):
        sys.exit("Invalid or unsupported desktop preference. Check the local settings.")
