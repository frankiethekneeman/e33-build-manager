from pathlib import Path

import pytest

import bump
from release import read_version

_CHANGELOG = "## 1.0.9\n\nFirst.\n"


@pytest.fixture
def project(tmp_path: Path) -> Path:
    (tmp_path / "docs/nexus").mkdir(parents=True)
    (tmp_path / "docs/nexus/changelog.md").write_text(_CHANGELOG)
    (tmp_path / "docs/builds.md").write_text("a/v1.0.9/schema/b c/v1.0.9/schema/d")
    (tmp_path / "mod/BuildManager").mkdir(parents=True)
    (tmp_path / "mod/BuildManager/version.txt").write_text("1.0.9\n")
    return tmp_path


def test_releasing_the_current_version_moves_the_mod_to_the_next_patch(project: Path) -> None:
    bump.start_next(project, "1.0.9")
    assert read_version(project / "mod/BuildManager") == "1.0.10"


def test_releasing_the_current_version_opens_an_empty_changelog_section(project: Path) -> None:
    bump.start_next(project, "1.0.9")
    changelog = (project / "docs/nexus/changelog.md").read_text()
    assert changelog == "## 1.0.10\n\n## 1.0.9\n\nFirst.\n"


def test_releasing_a_version_the_mod_has_moved_past_changes_nothing(project: Path) -> None:
    assert bump.start_next(project, "1.0.8") is None
    assert (project / "docs/nexus/changelog.md").read_text() == _CHANGELOG


@pytest.mark.parametrize(("tag", "output"), [("v1.0.9", "version=1.0.10\n"), ("v1.0.8", "")])
def test_the_script_takes_a_tag_and_says_what_it_started(
    project: Path,
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    tag: str,
    output: str,
) -> None:
    monkeypatch.setattr(bump, "_ROOT", project)
    bump.main([tag])
    assert capsys.readouterr().out == output


def test_releasing_the_current_version_moves_the_guides_schemas_along(project: Path) -> None:
    bump.start_next(project, "1.0.9")
    guide = (project / "docs/builds.md").read_text()
    assert guide == "a/v1.0.10/schema/b c/v1.0.10/schema/d"
