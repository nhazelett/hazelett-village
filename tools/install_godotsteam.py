"""Install the official GodotSteam 4.24 Godot 4.4+ Asset Library revision."""
from pathlib import Path, PurePosixPath
from tempfile import TemporaryDirectory
from urllib.request import Request, urlopen
from zipfile import ZipFile
import shutil

REVISION = "363010b702c34a454178c80ead87f45127608460"
ARCHIVE = f"https://codeberg.org/godotsteam/godotsteam/archive/{REVISION}.zip"
PROJECT = Path(__file__).resolve().parents[1] / "game"


def main():
    with TemporaryDirectory() as temp:
        archive = Path(temp) / "godotsteam.zip"
        with urlopen(Request(ARCHIVE, headers={"User-Agent": "Hazelett-Village-build"}), timeout=120) as src:
            with archive.open("wb") as dst:
                shutil.copyfileobj(src, dst)
        with ZipFile(archive) as package:
            manifests = [PurePosixPath(name) for name in package.namelist()
                         if name.endswith("/godotsteam.gdextension") and "/addons/" in name]
            if len(manifests) != 1:
                raise ValueError(f"Expected one GodotSteam extension manifest, found {manifests}")
            prefix = str(manifests[0].parent) + "/"
            destination = PROJECT / "addons" / "godotsteam"
            for item in package.infolist():
                if item.is_dir() or not item.filename.startswith(prefix):
                    continue
                rel = PurePosixPath(item.filename[len(prefix):])
                if rel.is_absolute() or ".." in rel.parts:
                    raise ValueError(f"Unexpected archive path: {rel}")
                target = destination / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                with package.open(item) as src, target.open("wb") as dst:
                    shutil.copyfileobj(src, dst)
            notices = [PurePosixPath(name) for name in package.namelist()
                       if PurePosixPath(name).name.lower() in {"license", "license.txt", "license.md"}]
            if not notices:
                raise ValueError("Missing upstream license in the official GodotSteam archive")
            notice = min(notices, key=lambda path: len(path.parts))
            (destination / "GodotSteam-LICENSE.txt").write_bytes(package.read(str(notice)))
            print(f"Installed GodotSteam 4.24 ({REVISION}) into {destination}")


if __name__ == "__main__":
    main()
