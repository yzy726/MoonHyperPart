"""Mt-KaHyPar black-box comparison with exact shared integer capacities."""
from pathlib import Path
import argparse
import hashlib
import importlib.metadata
import json
import subprocess
import sys
import tempfile
import time
from benchmark_final import ROOT, MANIFEST, independent_score, load_graph, measured, metadata, verify


def worker(args, manifest):
    if args.module_dir:
        sys.path.insert(0, str(args.module_dir.resolve()))
    import mtkahypar as mt
    item = manifest["instances"][args.instance]
    vw, edges, ew = load_graph(item)
    capacities = list(map(int, item["capacities"]))
    initializer = mt.initialize(1, False)
    context = initializer.context_from_preset(mt.PresetType.DEFAULT)
    objective = mt.Objective.CUT if args.objective == "cut-net" else mt.Objective.KM1
    context.set_partitioning_parameters(len(capacities), 0.0, objective)
    context.set_individual_target_block_weights(capacities)
    assert context.compute_max_block_weights(sum(vw)) == capacities
    context.logging = False
    mt.set_seed(args.seed)
    graph = initializer.create_hypergraph(context, len(vw), len(edges), edges, vw, ew)
    started = time.perf_counter()
    partitioned = graph.partition(context)
    solve_seconds = time.perf_counter() - started
    assignment = partitioned.get_partition()
    score = independent_score((vw, edges, ew), assignment, capacities)
    assert int(score["cut_net"]) == partitioned.cut()
    assert int(score["connectivity"]) == partitioned.km1()
    args.partition.write_text("".join(f"{p}\n" for p in assignment), encoding="utf-8", newline="\n")
    canonical = (f"{len(edges)} {len(vw)} 11\n" +
                 "".join(str(w) + " " + " ".join(str(v + 1) for v in pins) + "\n" for pins, w in zip(edges, ew)) +
                 "".join(f"{w}\n" for w in vw)).encode()
    print(json.dumps({**score, "status": "ok", "objective": args.objective,
                      "objective_value": score["cut_net" if args.objective == "cut-net" else "connectivity"],
                      "package_version": importlib.metadata.version("mtkahypar"), "module_version": mt.__version__,
                      "threads": 1, "preset": "DEFAULT", "effective_capacities": list(map(str, capacities)),
                      "vertices": len(vw), "edges": len(edges), "pins": sum(map(len, edges)),
                      "canonical_hgr_sha256": hashlib.sha256(canonical).hexdigest(),
                      "solve_seconds_excluding_load_and_process_startup": solve_seconds}), flush=True)
    # Native handles depend on their parent objects. Release in reverse creation
    # order before Python clears function locals, especially on Windows wheels.
    del partitioned
    del graph
    del context
    del initializer


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--exe", type=Path)
    parser.add_argument("--module-dir", type=Path, help="directory passed to pip --target")
    parser.add_argument("--moon-results", type=Path, default=ROOT / "benchmarks/final-windows.json")
    parser.add_argument("--output", type=Path, default=ROOT / ".agent-workplace/reference.json")
    parser.add_argument("--worker", action="store_true")
    parser.add_argument("--instance", type=int)
    parser.add_argument("--objective", choices=("cut-net", "connectivity"))
    parser.add_argument("--seed", type=int)
    parser.add_argument("--partition", type=Path)
    args = parser.parse_args()
    manifest = json.loads(MANIFEST.read_text())
    if args.worker:
        worker(args, manifest)
        return
    assert args.exe is not None
    exe = args.exe.resolve()
    moon = json.loads(args.moon_results.read_text())
    assert moon["manifest_sha256"] == hashlib.sha256(MANIFEST.read_bytes()).hexdigest()
    assert moon["executable_sha256"] == hashlib.sha256(exe.read_bytes()).hexdigest()
    comparisons = []
    with tempfile.TemporaryDirectory(prefix="moonhyperpart-reference-") as directory:
        temporary = Path(directory)
        for index, item in enumerate(manifest["instances"]):
            for objective in manifest["objectives"]:
                for seed in manifest["seeds"]:
                    part = temporary / "external.part"
                    part.unlink(missing_ok=True)
                    command = [sys.executable, Path(__file__).resolve(), "--worker", "--instance", index,
                               "--objective", objective, "--seed", seed, "--partition", part]
                    if args.module_dir:
                        command += ["--module-dir", args.module_dir.resolve()]
                    report, timing = measured(command)
                    row = {"instance": item["path"], "sha256": item["sha256"], "seed": seed, "objective": objective,
                           "capacities": item["capacities"], "mtkahypar": {"report": report, "measurement": timing},
                           "command": [str(x).replace(str(ROOT), "$ROOT") for x in command]}
                    own = next(r["multilevel"] for r in moon["runs"] if r["instance"] == item["path"] and r["objective"] == objective and r["seed"] == seed)
                    row["moonhyperpart"] = {"report": own["report"], "measurement": own["measurement"]}
                    if timing["status"] == "ok":
                        checked = verify(exe, item, part, objective, report)
                        assert report["effective_capacities"] == item["capacities"]
                        row["mtkahypar"]["independently_verified"] = checked
                        row["comparable"] = True
                        row["objective_gap_moon_minus_mt"] = int(own["report"]["objective_value"]) - int(report["objective_value"])
                    else:
                        row["comparable"] = False
                        row["reason"] = "external run failed/timed out; no quality ranking"
                    comparisons.append(row)
                    print(item["path"], objective, seed, timing["status"],
                          row.get("objective_gap_moon_minus_mt"), flush=True)
    result = {**metadata(exe, moon["build_profile"]), "reference_package": manifest["external"],
              "moon_results_sha256": hashlib.sha256(args.moon_results.read_bytes()).hexdigest(),
              "comparison_limits": ["Python wheel includes interpreter startup and memory, Moon CLI is a native executable",
                                    "one configured algorithm thread in both tools; overhead differs",
                                    "DEFAULT external preset, three related small survey matrices, no optimality claim",
                                    "only successful independently feasible equal-capacity, equal-objective runs are ranked"],
              "comparable_runs": sum(r["comparable"] for r in comparisons), "runs": comparisons}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8", newline="\n")
    assert result["comparable_runs"] > 0
    print("Comparable reference runs:", result["comparable_runs"])


if __name__ == "__main__":
    main()
