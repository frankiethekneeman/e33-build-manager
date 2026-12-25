"""Zip the mod as it is published: its code, the builds it ships with, its notes and licence."""

import re
import zipfile
from pathlib import Path

_ROOT = Path(__file__).resolve().parents[1]
_VERSION = re.compile(r"\d+\.\d+\.\d+")
# Only these builds ship; a working copy of the mod may hold others.
_BUILDS = ("Builds/Everyone/empty.json", "Builds/Party/empty.json")


def read_version(mod: Path) -> str:
    """Read version.txt, the one place the version is written. The mod ships it."""
    version = (mod / "version.txt").read_text(encoding="utf-8").strip()
    if not _VERSION.fullmatch(version):
        message = "version.txt does not give a version"
        raise ValueError(message)
    return version


def build_release(root: Path, destination: Path) -> Path:
    """Write the zip that Vortex installs, or that unpacks into UE4SS's Mods folder."""
    mod = root / "mod/BuildManager"
    files = ["enabled.txt", "version.txt", *_BUILDS]
    files += sorted(f"Scripts/{script.name}" for script in mod.glob("Scripts/*.lua"))
    files += sorted(f"schema/{schema.name}" for schema in mod.glob("schema/*.json"))
    # Refuses a version that is not one, though the zip's name leaves it out.
    version = read_version(mod)
    # The notes link to the guide as it was at this release.
    notes = (mod / "README.txt").read_text(encoding="utf-8").replace("{version}", version)
    destination.mkdir(parents=True, exist_ok=True)
    archive = destination / f"{mod.name}.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as zipped:
        for file in files:
            zipped.write(mod / file, f"{mod.name}/{file}")
        zipped.writestr(f"{mod.name}/README.txt", notes)
        zipped.write(root / "LICENSE", f"{mod.name}/LICENSE")
    return archive


def main() -> None:
    """Build the zip into dist/ and say where it is."""
    print(build_release(_ROOT, _ROOT / "dist"))


if __name__ == "__main__":
    main()
