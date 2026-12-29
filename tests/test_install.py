import shutil
import subprocess
from pathlib import Path

import pytest

import install

_ROOT = Path(__file__).resolve().parents[1]


def _read(mods: Path, name: str) -> str:
    return (mods / "BuildManager" / name).read_text(encoding="utf-8")


def test_an_install_is_named_as_it_is_told(tmp_path: Path) -> None:
    install.install(_ROOT, tmp_path, "some-branch")
    assert _read(tmp_path, "version.txt") == "some-branch\n"


def test_an_installs_shipped_builds_point_at_its_branch(tmp_path: Path) -> None:
    install.install(_ROOT, tmp_path, "some-branch")
    assert "/some-branch/schema/build.schema.json" in _read(tmp_path, "Builds/Everyone/empty.json")


def test_an_install_leaves_the_players_files(tmp_path: Path) -> None:
    kept = tmp_path / "BuildManager/settings.json"
    kept.parent.mkdir()
    kept.write_text("mine")
    install.install(_ROOT, tmp_path, "some-branch")
    assert kept.read_text() == "mine"


def test_an_install_replaces_a_hard_linked_file_without_writing_into_it(tmp_path: Path) -> None:
    staged = tmp_path / "staged.txt"
    staged.write_text("1.0.1\n")
    installed = tmp_path / "BuildManager/version.txt"
    installed.parent.mkdir()
    installed.hardlink_to(staged)
    install.install(_ROOT, tmp_path, "some-branch")
    assert staged.read_text() == "1.0.1\n"


def _repository(path: Path) -> Path:
    git = shutil.which("git")
    assert git
    # Every part of the command is the test's own.
    subprocess.run([git, "init", "--quiet", "--initial-branch=topic", str(path)], check=True)  # noqa: S603
    return path


def test_the_branch_checked_out_is_found(tmp_path: Path) -> None:
    assert install.find_branch(_repository(tmp_path)) == "topic"


def test_a_checkout_on_no_branch_is_refused(tmp_path: Path) -> None:
    root = _repository(tmp_path)
    (root / ".git/HEAD").write_text("0" * 40 + "\n")
    with pytest.raises((ValueError, subprocess.CalledProcessError)):
        install.find_branch(root)


def test_without_git_no_branch_is_found(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(shutil, "which", lambda _: None)
    with pytest.raises(ValueError, match="git"):
        install.find_branch(tmp_path)


def test_the_script_says_what_it_installed_where(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.setattr(install, "find_branch", lambda _: "topic")
    install.main([str(tmp_path)])
    assert capsys.readouterr().out == f"installed topic in {tmp_path / 'BuildManager'}\n"


def test_the_script_takes_the_folder_from_the_environment(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(install, "find_branch", lambda _: "topic")
    monkeypatch.setenv("E33_MODS", str(tmp_path))
    install.main([])
    assert (tmp_path / "BuildManager/version.txt").is_file()


def test_the_script_asks_for_a_folder_when_it_has_none(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("E33_MODS", raising=False)
    with pytest.raises(SystemExit):
        install.main([])
