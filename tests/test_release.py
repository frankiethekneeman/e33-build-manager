import json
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


def test_the_release_holds_the_code_builds_notes_and_licence(tmp_path: Path) -> None:
    scripts = {script.relative_to(_MOD).as_posix() for script in _MOD.rglob("*.lua")}
    assert "Scripts/vendor/json.lua" in scripts
    others = {"enabled.txt", "version.txt", "README.txt", "LICENSE"}
    builds = {"Builds/Everyone/empty.json", "Builds/Party/empty.json"}
    expected = {f"BuildManager/{name}" for name in scripts | others | builds}
    assert _names(release.build_release(_ROOT, tmp_path)) == expected


def test_the_release_says_who_owns_it_and_under_what_licence(tmp_path: Path) -> None:
    with zipfile.ZipFile(release.build_release(_ROOT, tmp_path)) as zipped:
        readme = zipped.read("BuildManager/README.txt").decode()
    assert "Copyright (C) 2026 frankiethekneeman. GPL-3.0-or-later" in readme


def test_the_release_links_to_the_guide_as_of_its_version(tmp_path: Path) -> None:
    with zipfile.ZipFile(release.build_release(_ROOT, tmp_path)) as zipped:
        readme = zipped.read("BuildManager/README.txt").decode()
    assert f"/blob/v{release.read_version(_MOD)}/docs/builds.md" in readme


def test_the_release_is_named_for_the_mod_alone(tmp_path: Path) -> None:
    archive = release.build_release(_ROOT, tmp_path)
    assert archive.name == "BuildManager.zip"


def test_a_mod_without_a_version_is_not_released(tmp_path: Path) -> None:
    mod = Path(shutil.copytree(_MOD, tmp_path / "mod/BuildManager"))
    (mod / "version.txt").write_text("soon\n")
    with pytest.raises(ValueError, match="version"):
        release.build_release(tmp_path, tmp_path)


def test_the_script_says_where_the_zip_is(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    shutil.copytree(_MOD, tmp_path / "mod/BuildManager")
    shutil.copy(_ROOT / "LICENSE", tmp_path / "LICENSE")
    monkeypatch.setattr(release, "_ROOT", tmp_path)
    release.main()
    assert Path(capsys.readouterr().out.strip()).is_file()


@pytest.mark.parametrize(
    ("kind", "file"), [("build", "Everyone/empty.json"), ("party", "Party/empty.json")]
)
def test_the_releases_builds_point_at_the_schemas_as_of_its_version(
    tmp_path: Path, kind: str, file: str
) -> None:
    with zipfile.ZipFile(release.build_release(_ROOT, tmp_path)) as zipped:
        build = json.loads(zipped.read(f"BuildManager/Builds/{file}"))
    assert build["$schema"].endswith(f"/v{release.read_version(_MOD)}/schema/{kind}.schema.json")
