"""Offline distribution, corpus/license and meaningful test-inventory checks."""
from pathlib import Path
import hashlib
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    manifest = json.loads((ROOT / "benchmarks/final-manifest.json").read_text())
    assert len(manifest["instances"]) >= 10
    assert sum(item["kind"] == "real" for item in manifest["instances"]) >= 3
    assert len(manifest["seeds"]) >= 2
    for item in manifest["instances"] + manifest["scaling"]:
        assert hashlib.sha256((ROOT / item["path"]).read_bytes()).hexdigest() == item["sha256"], item["path"]
        assert item["license"] in ("Apache-2.0", "CC-BY-4.0")
    notice = (ROOT / "testdata/real/NOTICE.md").read_text(encoding="utf-8")
    assert "CC-BY 4.0" in notice and "10.1145/2049662.2049663" in notice
    assert "Apache License" in (ROOT / "LICENSE").read_text(encoding="utf-8")
    ignored = {"_build", "target", ".agent-workplace", ".mooncakes", "node_modules", ".git"}
    tests = []
    for path in ROOT.rglob("*.mbt"):
        if not (set(path.relative_to(ROOT).parts) & ignored):
            tests.extend(re.findall(r'\btest\s+"([^"]+)"', path.read_text(encoding="utf-8")))
    boundary = sum(name.startswith(("invalid/", "edge/")) for name in tests)
    assert len(tests) >= 160 and boundary >= 40, (len(tests), boundary)
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
    private = {"goal.md", "AGENTS.md", "README.mbt.md", "项目申报书.md"}
    for name in tracked:
        path = Path(name)
        assert path.name not in private, name
        if path.suffix.lower() == ".md":
            assert not any(word in name.lower() for word in ("acceptance", "验收", "初验", "终验")), name
    assert (ROOT / "README.md").read_bytes() == (ROOT / "README.mbt.md").read_bytes()
    for path in ("docs/API.md", "docs/BENCHMARKS.md", "docs/FORMAT.md", "docs/PROVENANCE.md", "AI_USAGE.md"):
        assert (ROOT / path).exists(), path
    print(f"Audit passed: {len(tests)} source tests, {boundary} invalid/boundary tests; hashes, licenses and private-file rules verified")


if __name__ == "__main__":
    main()
