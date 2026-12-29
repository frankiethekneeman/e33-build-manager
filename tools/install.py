"""Install the working copy into the game, named for the branch it is on."""

import argparse
import os
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

from release import build_release

_ROOT = Path(__file__).resolve().parents[1]


def find_branch(root: Path) -> str:
    """Name the branch checked out, which is where this copy's schemas are once pushed."""
    git = shutil.which("git")
    if git is None:
        message = "git was not found"
        raise ValueError(message)
    command = [git, "-C", str(root), "branch", "--show-current"]
    # Every part of the command is ours: no input reaches it.
    found = subprocess.run(command, capture_output=True, text=True, check=True)  # noqa: S603
    branch = found.stdout.strip()
    if not branch:
        message = "not on a branch"
        raise ValueError(message)
    return branch


def install(root: Path, mods: Path, label: str) -> Path:
    """Put what a release holds into UE4SS's Mods folder, leaving other files alone."""
    with (
        tempfile.TemporaryDirectory() as built,
        zipfile.ZipFile(build_release(root, Path(built), label)) as zipped,
    ):
        for name in zipped.namelist():
            target = mods / name
            target.parent.mkdir(parents=True, exist_ok=True)
            # A mod manager hard-links what it installed to its own copy, which writing
            # in place would change too.
            target.unlink(missing_ok=True)
            target.write_bytes(zipped.read(name))
    return mods / "BuildManager"


def main(arguments: list[str] | None = None) -> None:
    """Install into the Mods folder given, or named by E33_MODS, and say where."""
    parser = argparse.ArgumentParser()
    parser.add_argument("mods", nargs="?", default=os.environ.get("E33_MODS"))
    mods = parser.parse_args(arguments).mods
    if mods is None:
        parser.error("name UE4SS's Mods folder, or set E33_MODS")
    label = find_branch(_ROOT)
    print(f"installed {label} in {install(_ROOT, Path(mods), label)}")


if __name__ == "__main__":
    main()
