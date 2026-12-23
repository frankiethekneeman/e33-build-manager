import shutil
import zipfile
from pathlib import Path

import pytest

import release

_ROOT = Path(__file__).resolve().parents[1]
_MOD = _ROOT / "mod/BuildManager"


def _names(archive: Path) -> set[str]:
    with zipfile.ZipFile(archive) as zipped:
        return set(zipped.namelist())


def test_the_release_holds_the_code_the_shipped_builds_and_the_papers(tmp_path: Path) -> None:
    scripts = {f"Scripts/{script.name}" for script in _MOD.glob("Scripts/*.lua")}
    others = {"enabled.txt", "README.md", "LICENSE"}
    builds = {"Builds/Everyone/empty.json", "Builds/Party/empty.json"}
    expected = {f"BuildManager/{name}" for name in scripts | others | builds}
    assert _names(release.build_release(_ROOT, tmp_path)) == expected


def test_the_release_is_named_for_its_version(tmp_path: Path) -> None:
    archive = release.build_release(_ROOT, tmp_path)
    assert archive.name == f"BuildManager-{release.read_version(_MOD)}.zip"


def test_a_mod_without_a_version_is_not_released(tmp_path: Path) -> None:
    mod = Path(shutil.copytree(_MOD, tmp_path / "mod/BuildManager"))
    (mod / "Scripts/main.lua").write_text("")
    with pytest.raises(ValueError, match="version"):
        release.build_release(tmp_path, tmp_path)


def test_the_script_says_where_the_zip_is(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    shutil.copytree(_MOD, tmp_path / "mod/BuildManager")
    for paper in ("README.md", "LICENSE"):
        shutil.copy(_ROOT / paper, tmp_path / paper)
    monkeypatch.setattr(release, "_ROOT", tmp_path)
    release.main()
    assert Path(capsys.readouterr().out.strip()).is_file()
