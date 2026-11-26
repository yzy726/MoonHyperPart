"""Install the packaged source into a clean local workspace and consume its API."""
from pathlib import Path
import argparse
import json
import shutil
import subprocess
import tempfile
import zipfile
import re
from prepare_package import prepare_readme

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--exe", type=Path)
    parser.add_argument("--registry", action="store_true", help="resolve the module version from Mooncakes")
    parser.add_argument("--final", action="store_true", help="exercise the k-way public API")
    args = parser.parse_args()
    if not args.registry:
        prepare_readme()
        subprocess.run(["moon", "package"], cwd=ROOT, check=True, timeout=120)
    version = re.search(r'version\s*=\s*"([^"]+)"', (ROOT / "moon.mod").read_text()).group(1)
    archive = ROOT / f"_build/publish/Ag108-MoonHyperPart-{version}.zip"
    workspace_parent = ROOT / ".agent-workplace"
    workspace_parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="consumer-", dir=workspace_parent) as name:
        workspace = Path(name).resolve()
        assert workspace.is_relative_to(workspace_parent.resolve())
        if not args.registry:
            package = workspace / "package"
            package.mkdir()
            with zipfile.ZipFile(archive) as zipped:
                names = {member.filename.replace("\\", "/") for member in zipped.infolist()}
                assert "README.mbt.md" in names and "README.md" not in names
                assert "项目申报书.md" not in names
                for name in names:
                    path = Path(name)
                    assert path.name not in {"README.md", "AGENTS.md", "goal.md", "项目申报书.md"}, name
                    if path.suffix.lower() == ".md":
                        assert not any(word in name.lower() for word in ("acceptance", "验收", "初验", "终验")), name
                for member in zipped.infolist():
                    path = (package / member.filename.replace("\\", "/")).resolve()
                    assert path.is_relative_to(package.resolve()), member.filename
                zipped.extractall(package)
        consumer = workspace / "consumer"
        source = "final_consumer" if args.final else "cli_consumer"
        shutil.copytree(ROOT / "examples" / source, consumer,
                        ignore=shutil.ignore_patterns("_build", ".mooncakes"))
        manifest = consumer / "moon.mod"
        manifest.write_text(re.sub(r'Ag108/MoonHyperPart@[^"\s]+', f'Ag108/MoonHyperPart@{version}', manifest.read_text()), encoding="utf-8")
        if args.registry:
            subprocess.run(["moon", "update"], cwd=consumer, check=True, timeout=120)
        else:
            (workspace / "moon.work").write_text('members = ["package", "consumer"]\n', encoding="utf-8")
        results = []
        assignments = []
        for target in ("native", "js", "wasm-gc"):
            process = subprocess.run(["moon", "run", ".", "--target", target,
                                      "--target-dir", str(workspace / "build"), "--deny-warn"],
                                     cwd=consumer, text=True, capture_output=True, timeout=120)
            assert process.returncode == 0, (target, process.stdout, process.stderr)
            lines = [line for line in process.stdout.splitlines() if line.strip()]
            report_line = next(i for i, line in enumerate(lines) if line.startswith("{"))
            results.append(json.loads(lines[report_line]))
            assignments.append([int(line) for line in lines[report_line + 1:]])
        assert results[0] == results[1] == results[2]
        assert assignments[0] == assignments[1] == assignments[2]
        assert results[0]["cut_net"] == "1" and len(assignments[0]) == (12 if args.final else 6)
        if args.final:
            assert results[0]["connectivity"] == "3" and results[0]["schema_version"] == 2
        if args.exe:
            part = workspace / "cli.part"
            graph = "four_way.hgr" if args.final else "tiny_optimum.hgr"
            flags = ["--parts", "4", "--objective", "connectivity", "--capacities", "3,3,3,3"] if args.final else ["--capacities", "3,3", "--starts", "1"]
            process = subprocess.run([str(args.exe.resolve()), "partition", str(ROOT / "testdata" / graph),
                                      "--output", str(part), *flags],
                                     text=True, capture_output=True, timeout=30)
            assert process.returncode == 0, (process.stdout, process.stderr)
            assert json.loads(process.stdout) == results[0]
            assert [int(line) for line in part.read_text().splitlines()] == assignments[0]
    source = "registry" if args.registry else "packaged"
    print(f"Clean {source} consumer passed on native, JS and wasm-gc; CLI and library agree")


if __name__ == "__main__":
    main()
