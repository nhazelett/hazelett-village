"""Stamp the game version (Claude runs this when merging; PRs never bump it).

python3 tools/set_version.py 0.6.2
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]


def main(version: str) -> None:
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        sys.exit(f"Not a version: {version}")
    project = ROOT / "game/project.godot"
    text = project.read_text()
    text, n = re.subn(r'config/version="[^"]*"', f'config/version="{version}"', text)
    if n != 1:
        sys.exit("config/version not found in game/project.godot")
    project.write_text(text)
    readme = ROOT / "README.md"
    text = readme.read_text()
    text, n = re.subn(r"(## Play online with Steam friends \(v)[^)]*\)", rf"\g<1>{version})", text)
    readme.write_text(text)
    print(f"Version {version} (README heading updated: {bool(n)})")


if __name__ == "__main__":
    main(sys.argv[1])
