import json
from pathlib import Path

import pytest

import nexus

_ROOT = Path(__file__).resolve().parents[1]


def test_a_heading_becomes_a_nexus_heading() -> None:
    assert nexus.to_bbcode("## Requirements\n") == "[heading]Requirements[/heading]"


def test_a_wrapped_paragraph_becomes_one_line() -> None:
    assert nexus.to_bbcode("swap between\nthem in a click.\n") == "swap between them in a click."


def test_blocks_stay_a_blank_line_apart() -> None:
    assert nexus.to_bbcode("One.\n\nTwo.\n") == "One.\n\nTwo."


def test_a_list_with_a_wrapped_item_becomes_a_nexus_list() -> None:
    markdown = "- Load\n  or save.\n- Delete.\n"
    assert nexus.to_bbcode(markdown) == "[list]\n[*]Load or save.[/*]\n[*]Delete.[/*]\n[/list]"


def test_bold_text_becomes_nexus_bold() -> None:
    assert nexus.to_bbcode("A **Builds** button.") == "A [b]Builds[/b] button."


def test_a_bare_address_links_to_itself() -> None:
    expected = "[url=https://example.test/a]https://example.test/a[/url]"
    assert nexus.to_bbcode("<https://example.test/a>") == expected


def test_a_named_link_keeps_its_name() -> None:
    expected = "[url=https://example.test/a]here[/url]"
    assert nexus.to_bbcode("[here](https://example.test/a)") == expected


@pytest.mark.parametrize(
    "markdown",
    ["Use `this`.", "![shot](a.png)", "# Title", "### Small", "1. First", "| a |", "An *aside*."],
)
def test_markdown_that_nexus_would_show_raw_is_refused(markdown: str) -> None:
    with pytest.raises(ValueError, match="cannot be published"):
        nexus.to_bbcode(markdown)


def test_the_changes_for_a_version_are_only_its_own() -> None:
    newer = "## 1.1.0\n\n- Newer.\n\n"
    wanted = "## 1.0.0\n\n- Fixed a\n  thing.\n- Another.\n\n"
    changelog = newer + wanted + "## 0.9.0\n\nOld.\n"
    assert nexus.read_changes(changelog, "1.0.0") == "Fixed a thing.\nAnother."


def test_a_version_without_changes_is_refused() -> None:
    with pytest.raises(ValueError, match=r"1\.2\.0"):
        nexus.read_changes("## 1.0.0\n\nFirst.\n", "1.2.0")


def _project(tmp_path: Path, texts: dict[str, str] | None = None) -> Path:
    files = {
        "changelog.md": "## 1.0.0\n\nFirst release.\n",
        "file-name.txt": "Build Manager\n",
        "file-description.txt": "Unpacks.\n",
        "short-description.txt": "Save builds.\n",
        "description.md": "## Description\n",
    } | (texts or {})
    (tmp_path / "docs/nexus").mkdir(parents=True)
    for name, text in files.items():
        (tmp_path / "docs/nexus" / name).write_text(text)
    (tmp_path / "mod/BuildManager").mkdir(parents=True)
    (tmp_path / "mod/BuildManager/version.txt").write_text("1.0.0\n")
    return tmp_path


def test_the_upload_text_is_written_as_step_outputs(tmp_path: Path) -> None:
    nexus.write_texts(_project(tmp_path), tmp_path)
    assert (tmp_path / "upload.txt").read_text() == (
        "version=1.0.0\n"
        "display_name=Build Manager\n"
        "description=Unpacks.\n"
        "changelog<<END_OF_CHANGELOG\nFirst release.\nEND_OF_CHANGELOG\n"
    )


def test_the_page_text_is_written_as_the_request_nexus_takes(tmp_path: Path) -> None:
    nexus.write_texts(_project(tmp_path), tmp_path)
    assert json.loads((tmp_path / "page.json").read_text()) == {
        "summary": "Save builds.",
        "description": "[heading]Description[/heading]",
    }


@pytest.mark.parametrize(
    ("texts", "complaint"),
    [
        ({"file-description.txt": "x" * 256}, "file description"),
        ({"short-description.txt": "x" * 351}, "short description"),
    ],
)
def test_text_nexus_would_get_wrong_is_refused(
    tmp_path: Path, texts: dict[str, str], complaint: str
) -> None:
    with pytest.raises(ValueError, match=complaint):
        nexus.write_texts(_project(tmp_path, texts), tmp_path)


def test_the_script_writes_the_repository_text_into_dist(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    project = _project(tmp_path)
    monkeypatch.setattr(nexus, "_ROOT", project)
    nexus.main([])
    assert (project / "dist/nexus/page.json").is_file()


def test_the_repository_text_is_ready_to_publish(tmp_path: Path) -> None:
    nexus.write_texts(_ROOT, tmp_path)
    assert (tmp_path / "upload.txt").is_file()


def test_a_version_nothing_is_written_about_yet_has_no_changes() -> None:
    assert nexus.read_changes("## 1.0.1\n", "1.0.1") == ""


def test_a_release_without_changes_is_refused(tmp_path: Path) -> None:
    project = _project(tmp_path, {"changelog.md": "## 1.0.0\n"})
    with pytest.raises(ValueError, match="nothing about 1"):
        nexus.write_texts(project, tmp_path, releasing=True)


def test_the_script_holds_a_release_to_having_changes(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(nexus, "_ROOT", _project(tmp_path, {"changelog.md": "## 1.0.0\n"}))
    with pytest.raises(ValueError, match="nothing about 1"):
        nexus.main(["--releasing"])


def test_a_link_on_the_page_is_given_the_version_released(tmp_path: Path) -> None:
    project = _project(tmp_path, {"description.md": "<https://example.com/v{version}>\n"})
    nexus.write_texts(project, tmp_path)
    page = json.loads((tmp_path / "page.json").read_text())
    assert page["description"] == "[url=https://example.com/v1.0.0]https://example.com/v1.0.0[/url]"
