"""Reproduce the preregistered final corpus, independent scores and scaling."""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import platform
import shutil
import subprocess
import tempfile
import time
from benchmark import peak_working_set

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "benchmarks/final-manifest.json"


def load_graph(item):
    """Independent fixture decoder used for black-box score validation/conversion."""
    raw = (ROOT / item["path"]).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == item["sha256"], item["path"]
    lines = raw.decode("utf-8").splitlines()
    if item["format"] == "matrix-market":
        assert lines[0].split() == ["%%MatrixMarket", "matrix", "coordinate", "pattern", "general"]
        records = [line.split() for line in lines[1:] if line.strip() and not line.lstrip().startswith("%")]
        rows, n, nnz = map(int, records[0])
        assert len(records) == nnz + 1
        by_row = [set() for _ in range(rows)]
        for record in records[1:]:
            r, c = map(int, record)
            assert 1 <= r <= rows and 1 <= c <= n
            by_row[r - 1].add(c - 1)
        edges = [sorted(pins) for pins in by_row if pins]
        return [1] * n, edges, [1] * len(edges)
    records = [line.split() for line in lines if not line.lstrip().startswith("%")]
    m, n = map(int, records[0][:2])
    mode = int(records[0][2]) if len(records[0]) == 3 else 0
    assert mode in (0, 1, 10, 11)
    edges, ew = [], []
    for record in records[1:m + 1]:
        ew.append(int(record[0]) if mode % 10 else 1)
        pins = record[1:] if mode % 10 else record
        edges.append([int(pin) - 1 for pin in pins])
    vw = [int(record[0]) for record in records[m + 1:]] if mode >= 10 else [1] * n
    assert len(vw) == n and len(edges) == m
    return vw, edges, ew


def independent_score(graph, assignment, capacities):
    vw, edges, ew = graph
    assert len(assignment) == len(vw)
    loads = [0] * len(capacities)
    sizes = [0] * len(capacities)
    for v, p in enumerate(assignment):
        assert 0 <= p < len(capacities)
        loads[p] += vw[v]
        sizes[p] += 1
    assert all(size > 0 for size in sizes)
    assert all(w <= c for w, c in zip(loads, capacities))
    cut = km1 = 0
    for pins, w in zip(edges, ew):
        parts = {assignment[v] for v in pins}
        cut += w if len(parts) > 1 else 0
        km1 += w * (len(parts) - 1)
    return {"cut_net": str(cut), "connectivity": str(km1), "part_weights": list(map(str, loads)), "part_sizes": sizes}


def measured(arguments, timeout=120):
    """Drain pipes during execution; retain OS peak working set, not heap estimates."""
    started = time.perf_counter()
    memory_file = None
    command = list(map(str, arguments))
    if sys_platform_linux() and Path("/usr/bin/time").exists():
        handle = tempfile.NamedTemporaryFile(prefix="moonhyperpart-rss-", delete=False)
        memory_file = Path(handle.name)
        handle.close()
        command = ["/usr/bin/time", "-q", "-f", "%M", "-o", str(memory_file), *command]
    process = subprocess.Popen(command, cwd=ROOT, text=True,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    peak = peak_working_set(process)
    while True:
        reading = peak_working_set(process)
        if reading is not None:
            peak = max(peak or 0, reading)
        try:
            stdout, stderr = process.communicate(timeout=0.005)
            break
        except subprocess.TimeoutExpired:
            if time.perf_counter() - started > timeout:
                process.kill()
                process.communicate()
                if memory_file:
                    memory_file.unlink(missing_ok=True)
                return None, {"status": "timeout", "seconds": time.perf_counter() - started,
                              "observed_peak_working_set_bytes": peak, "timeout_seconds": timeout}
    reading = peak_working_set(process)
    if reading is not None:
        peak = max(peak or 0, reading)
    if memory_file:
        text = memory_file.read_text().strip()
        if text.isdecimal():
            peak = int(text) * 1024
        memory_file.unlink(missing_ok=True)
    lines = [line for line in stdout.splitlines() if line.startswith("{")]
    report = json.loads(lines[-1]) if lines else None
    timing = {"status": "ok" if process.returncode == 0 else "failed", "exit_code": process.returncode,
              "seconds": time.perf_counter() - started, "observed_peak_working_set_bytes": peak}
    if process.returncode:
        timing["stderr"] = stderr[-2000:]
    return report, timing


def sys_platform_linux():
    return platform.system() == "Linux"


def verify(exe, item, part, objective, report):
    command = [exe, "verify", ROOT / item["path"], part, "--format", item["format"],
               "--parts", len(item["capacities"]), "--capacities", ",".join(item["capacities"]),
               "--objective", objective]
    checked, timing = measured(command)
    assert timing["status"] == "ok", (command, checked, timing)
    assignment = list(map(int, part.read_text().splitlines()))
    independent = independent_score(load_graph(item), assignment, list(map(int, item["capacities"])))
    for field, value in independent.items():
        assert checked[field] == report[field] == value, (item["path"], field)
    assert report["objective"] == objective
    assert report["objective_value"] == report["cut_net" if objective == "cut-net" else "connectivity"]
    return independent


def metadata(executable, profile):
    return {"schema_version": 2, "measured_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "source_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
            "manifest_sha256": hashlib.sha256(MANIFEST.read_bytes()).hexdigest(),
            "platform": platform.platform(), "processor": platform.processor(), "logical_cpus": os.cpu_count(),
            "threads": 1, "build_profile": profile, "executable_sha256": hashlib.sha256(executable.read_bytes()).hexdigest(),
            "toolchain": subprocess.check_output(["moon", "version", "--all"], cwd=ROOT, text=True).strip(),
            "memory_method": "GetProcessMemoryInfo.PeakWorkingSetSize" if os.name == "nt" else ("GNU time maximum resident set size" if sys_platform_linux() and Path("/usr/bin/time").exists() else "unmeasured"),
            "timing_scope": "wall time including process startup, input decoding, solving and report output; independent verification excluded"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--exe", type=Path, required=True)
    parser.add_argument("--profile", choices=("debug", "release"), default="release")
    parser.add_argument("--output", type=Path, default=ROOT / ".agent-workplace/final-benchmark.json")
    parser.add_argument("--quick", action="store_true", help="all ten inputs, both objectives, first seed, no scales")
    args = parser.parse_args()
    exe = args.exe.resolve()
    manifest = json.loads(MANIFEST.read_text())
    rows, scaling = [], []
    seeds = manifest["seeds"][:1] if args.quick else manifest["seeds"]
    with tempfile.TemporaryDirectory(prefix="moonhyperpart-final-") as directory:
        temporary = Path(directory)
        for group, items in (("quality", manifest["instances"]), ("scaling", [] if args.quick else manifest["scaling"])):
            for item in items:
                load_graph(item)
                for objective in manifest["objectives"]:
                    for seed in seeds:
                        row = {"instance": item["path"], "sha256": item["sha256"], "kind": item["kind"],
                               "seed": seed, "objective": objective, "capacities": item["capacities"]}
                        phases = ("baseline", "multilevel") if group == "quality" else ("multilevel",)
                        for phase in phases:
                            part = temporary / f"run-{len(rows)}-{len(scaling)}-{phase}.part"
                            part.unlink(missing_ok=True)
                            limits = dict(manifest["solver"])
                            if phase == "baseline":
                                limits.update(manifest["baseline"])
                            command = [exe, "partition", ROOT / item["path"], "--output", part, "--format", item["format"],
                                       "--parts", len(item["capacities"]), "--objective", objective,
                                       "--capacities", ",".join(item["capacities"]), "--seed", seed]
                            for key, value in limits.items():
                                command += ["--" + key.replace("_", "-"), value]
                            report, timing = measured(command)
                            row[phase] = {"report": report, "measurement": timing,
                                          "command": [str(x).replace(str(ROOT), "$ROOT") for x in command]}
                            if timing["status"] == "ok":
                                row[phase]["independently_verified"] = verify(exe, item, part, objective, report)
                            elif phase == "multilevel":
                                raise AssertionError((item["path"], objective, seed, report, timing))
                        if group == "quality":
                            baseline = row["baseline"]
                            if baseline["measurement"]["status"] == "ok":
                                before = int(baseline["report"]["objective_value"])
                                after = int(row["multilevel"]["report"]["objective_value"])
                                row["nonworse"] = after <= before
                                row["strict_improvement"] = after < before
                            else:
                                row["nonworse"] = row["strict_improvement"] = None
                            rows.append(row)
                        else:
                            scaling.append(row)
                        print(group, item["path"], objective, seed, row["multilevel"]["report"]["objective_value"], flush=True)
    by_instance = {}
    for item in manifest["instances"]:
        matched = [r for r in rows if r["instance"] == item["path"] and r["nonworse"] is not None]
        by_instance[item["path"]] = {"comparable_runs": len(matched),
                                     "nonworse": bool(matched) and all(r["nonworse"] for r in matched),
                                     "strict_improvement": any(r["strict_improvement"] for r in matched)}
    summary = {"instances": by_instance, "nonworse_instances": sum(x["nonworse"] for x in by_instance.values()),
               "strict_instances": sum(x["strict_improvement"] for x in by_instance.values()),
               "baseline_failed_runs": sum(r["nonworse"] is None for r in rows)}
    result = {**metadata(exe, args.profile), "quick": args.quick, "summary": summary, "runs": rows, "scaling": scaling}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8", newline="\n")
    assert summary["nonworse_instances"] >= 8 and summary["strict_instances"] >= 3, summary
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
