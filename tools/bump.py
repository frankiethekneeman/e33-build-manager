"""Start the next patch version once one is released, for CI to propose as a pull request."""

import argparse
from pathlib import Path

from release import read_version

_ROOT = Path(__file__).resolve().parents[1]


def _rewrite(path: Path, old: str, new: str, count: int = 1) -> None:
    text = path.read_text(encoding="utf-8").replace(old, new, count)
    path.write_text(text, encoding="utf-8")


def start_next(root: Path, released: str) -> str | None:
    """Move past the released version, unless that has been done by hand already."""
    mod = root / "mod/BuildManager"
    if read_version(mod) != released:
        return None
    major, minor, patch = released.split(".")
    following = f"{major}.{minor}.{int(patch) + 1}"
    _rewrite(mod / "version.txt", released, following)
    # The guide's examples point at the schemas of the version being made.
    _rewrite(root / "docs/builds.md", f"/v{released}/schema/", f"/v{following}/schema/", -1)
    # Above the newest section, for the changes to be listed in as they are made.
    _rewrite(root / "docs/nexus/changelog.md", "## ", f"## {following}\n\n## ")
    return following


def main(arguments: list[str] | None = None) -> None:
    """Take the released tag and print the version started, as a step output."""
    parser = argparse.ArgumentParser()
    parser.add_argument("tag")
    following = start_next(_ROOT, parser.parse_args(arguments).tag.removeprefix("v"))
    if following:
        print(f"version={following}")


if __name__ == "__main__":
    main()
