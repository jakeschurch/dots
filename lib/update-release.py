"""Refresh every platform hash before changing a shared GitHub release version."""

import base64
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.request import urlopen

package, repo, prefix, assets = sys.argv[1:]
path = Path("packages") / f"{package}.nix"
source = path.read_text()
with urlopen(
    f"https://api.github.com/repos/{repo}/releases/latest", timeout=30
) as response:
    release = json.load(response)

tag = release["tag_name"]
if not re.fullmatch(re.escape(prefix) + r"\d+\.\d+\.\d+", tag):
    sys.exit(f"Unexpected release tag: {tag}")
version = tag.removeprefix(prefix)
digests = {a["name"]: a["digest"] for a in release["assets"]}
for old, name in json.loads(assets):
    digest = digests[name]
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest or "") or source.count(old) != 1:
        sys.exit(f"Invalid digest or stale pin for {name}")
    sri = base64.b64encode(bytes.fromhex(digest[7:])).decode()
    source = source.replace(old, "sha256-" + sri)

source, count = re.subn(
    r'version = "\d+\.\d+\.\d+";', f'version = "{version}";', source
)
if count != 1:
    sys.exit(f"Expected one version in {path}")
path.write_text(source)
subprocess.run(["nix", "build", "--no-link", f".#{package}"], check=True)
