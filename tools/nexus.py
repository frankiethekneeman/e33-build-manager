"""Turn the Nexus page's text in docs/nexus into what CI sends to Nexus."""

import argparse
import json
import re
from pathlib import Path

from release import read_version

_ROOT = Path(__file__).resolve().parents[1]
# Nexus has no equivalent for these, or none this converter writes.
_UNSUPPORTED = re.compile(r"`|!\[|^\||^\d+\. |^#(?!# )|(?<!\*)\*(?!\*)", re.MULTILINE)
_FILE_DESCRIPTION_LIMIT = 255
_SUMMARY_LIMIT = 350


def _join_items(block: str) -> list[str]:
    return [" ".join(item.split()) for item in re.split(r"^- ", block, flags=re.MULTILINE)[1:]]


def _convert_block(block: str) -> str:
    if block.startswith("## "):
        return f"[heading]{block.removeprefix('## ')}[/heading]"
    if block.startswith("- "):
        items = "\n".join(f"[*]{item}[/*]" for item in _join_items(block))
        return f"[list]\n{items}\n[/list]"
    return " ".join(block.split())


def to_bbcode(markdown: str) -> str:
    """Write the description's Markdown as Nexus stores it, refusing what it cannot."""
    found = _UNSUPPORTED.search(markdown)
    if found:
        message = f"{found[0]!r} cannot be published to Nexus"
        raise ValueError(message)
    text = "\n\n".join(map(_convert_block, markdown.strip().split("\n\n")))
    text = re.sub(r"\*\*(.+?)\*\*", r"[b]\1[/b]", text)
    text = re.sub(r"<(https?://[^>]+)>", r"[url=\1]\1[/url]", text)
    return re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", r"[url=\2]\1[/url]", text)


def read_changes(changelog: str, version: str) -> str:
    """Take one version's section, as the plain lines Nexus lists."""
    sections = {
        title.strip(): body
        for title, _, body in (
            section.partition("\n")
            for section in re.split(r"^## ", changelog, flags=re.MULTILINE)[1:]
        )
    }
    if version not in sections:
        message = f"changelog.md says nothing about {version}"
        raise ValueError(message)
    body = sections[version].strip()
    return "\n".join(_join_items(body)) if body.startswith("- ") else " ".join(body.split())


def _require(holds: bool, complaint: str) -> None:  # noqa: FBT001 - reads as an assertion
    if not holds:
        raise ValueError(complaint)


def write_texts(root: Path, destination: Path, *, releasing: bool = False) -> None:
    """Write `upload.txt`, step outputs for the upload, and `page.json`, the page edit."""
    texts = root / "docs/nexus"

    def read(name: str) -> str:
        return (texts / name).read_text(encoding="utf-8").strip()

    version = read_version(root / "mod/BuildManager")
    description = " ".join(read("file-description.txt").split())
    _require(len(description) <= _FILE_DESCRIPTION_LIMIT, "file description is too long")
    summary = " ".join(read("short-description.txt").split())
    _require(len(summary) <= _SUMMARY_LIMIT, "short description is too long")
    changes = read_changes(read("changelog.md"), version)
    # A version just started has nothing to list yet, which is only wrong for a release.
    _require(bool(changes) or not releasing, f"changelog.md says nothing about {version}")
    destination.mkdir(parents=True, exist_ok=True)
    (destination / "upload.txt").write_text(
        f"version={version}\n"
        f"display_name={read('file-name.txt')}\n"
        f"description={description}\n"
        f"changelog<<END_OF_CHANGELOG\n{changes}\nEND_OF_CHANGELOG\n",
        encoding="utf-8",
    )
    # Links on the page lead to the files as they were at this release.
    page_text = read("description.md").replace("{version}", version)
    page = {"summary": summary, "description": to_bbcode(page_text)}
    (destination / "page.json").write_text(json.dumps(page), encoding="utf-8")


def main(arguments: list[str] | None = None) -> None:
    """Write the texts into dist/nexus/."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--releasing", action="store_true", help="require changes to be listed")
    options = parser.parse_args(arguments)
    write_texts(_ROOT, _ROOT / "dist/nexus", releasing=options.releasing)


if __name__ == "__main__":
    main()
