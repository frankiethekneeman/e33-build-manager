"""Zip the mod as it is published: its code, the builds it ships with, and its papers."""

import re
import zipfile
from pathlib import Path

_ROOT = Path(__file__).resolve().parents[1]
_VERSION = re.compile(r'^local VERSION = "(\d+\.\d+\.\d+)"$', re.MULTILINE)
# Only these builds ship; a working copy of the mod may hold others.
_BUILDS = ("Builds/Everyone/empty.json", "Builds/Party/empty.json")
_PAPERS = ("README.md", "LICENSE")


def read_version(mod: Path) -> str:
    """Take the version from the line the mod logs when it loads."""
    found = _VERSION.search((mod / "Scripts/main.lua").read_text(encoding="utf-8"))
    if not found:
        message = "main.lua does not give a version"
        raise ValueError(message)
    return found[1]


def build_release(root: Path, destination: Path) -> Path:
    """Write the zip that Vortex installs, or that unpacks into UE4SS's Mods folder."""
    mod = root / "mod/BuildManager"
    files = ["enabled.txt", *_BUILDS]
    files += sorted(f"Scripts/{script.name}" for script in mod.glob("Scripts/*.lua"))
    # Refuses a mod that does not say its version, though the zip's name leaves it out.
    read_version(mod)
    destination.mkdir(parents=True, exist_ok=True)
    archive = destination / f"{mod.name}.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as zipped:
        for file in files:
            zipped.write(mod / file, f"{mod.name}/{file}")
        for paper in _PAPERS:
            zipped.write(root / paper, f"{mod.name}/{paper}")
    return archive


def main() -> None:
    """Build the zip into dist/ and say where it is."""
    print(build_release(_ROOT, _ROOT / "dist"))


if __name__ == "__main__":
    main()
