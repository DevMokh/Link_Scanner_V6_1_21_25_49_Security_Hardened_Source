from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def test_release_version_and_build_are_synchronized_across_app_metadata():
    pubspec = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    app_info = (ROOT / "lib/core/app_info.dart").read_text(encoding="utf-8")
    readme = (ROOT / "README.md").read_text(encoding="utf-8")

    match = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", pubspec, re.M)
    assert match, "pubspec.yaml must contain a semantic version and build number"
    version, build = match.groups()
    assert f"const String kAppVersion = '{version}';" in app_info
    assert f"const int kAppBuild = {build};" in app_info
    assert (
        f"## Latest CI-verified source candidate — {version}+{build}" in readme
        or f"## Latest source candidate — {version}+{build}" in readme
    ), "README release candidate heading must match the app version and build"
