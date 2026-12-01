from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def test_ci_runs_python_vulnerability_audit_and_osv_before_apk_build():
    workflow = (ROOT / ".github/workflows/main.yml").read_text(encoding="utf-8")
    assert 'pip-audit==2.10.1' in workflow
    runtime = (ROOT / "sandbox_service/requirements.txt").read_text(encoding="utf-8")
    development = (ROOT / "sandbox_service/requirements-dev.txt").read_text(encoding="utf-8")
    assert "fastapi==0.165.0" in runtime
    assert "starlette==1.10.0" in runtime
    assert "pytest==9.0.3" in development
    for fixed_pin in ("anyio==4.14.2", "certifi==2026.10.18", "h11==0.16.0", "idna==3.15"):
        assert fixed_pin in runtime
    assert "Pygments==2.20.0" in development
    assert 'google/osv-scanner-action/.github/workflows/osv-scanner-reusable.yml@v2.7.1' in workflow
    assert 'download-artifact: pubspec-lock' in workflow
    assert 'needs: [verify, osv-scan]' in workflow

def test_ci_checkout_does_not_persist_github_credentials():
    workflow = (ROOT / ".github/workflows/main.yml").read_text(encoding="utf-8")
    assert workflow.count("persist-credentials: false") >= 2


def test_playwright_package_docker_image_and_seccomp_versions_match():
    requirements = (ROOT / "sandbox_service/requirements.txt").read_text(encoding="utf-8")
    dockerfile = (ROOT / "sandbox_service/Dockerfile").read_text(encoding="utf-8")
    seccomp_fetch = (ROOT / "sandbox_service/deploy/fetch-seccomp-profile.sh").read_text(encoding="utf-8")
    assert "playwright==1.65.2" in requirements
    assert "playwright/python:v1.65.2-noble" in dockerfile
    assert 'VERSION="1.65.2"' in seccomp_fetch


def test_dependabot_covers_workflows_python_docker_and_flutter():
    config = (ROOT / ".github/dependabot.yml").read_text(encoding="utf-8")
    for ecosystem in ("github-actions", "pip", "docker", "pub"):
        assert f"package-ecosystem: {ecosystem}" in config
    assert config.count("interval: weekly") == 4
