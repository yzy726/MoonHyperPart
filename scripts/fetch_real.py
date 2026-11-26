"""Fetch only registered original CC-BY 4.0 Matrix Market members."""
from pathlib import Path
import argparse
import hashlib
import io
import json
import tarfile
import urllib.request

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--proxy")
    args = parser.parse_args()
    handlers = [urllib.request.ProxyHandler({"http": args.proxy, "https": args.proxy})] if args.proxy else []
    opener = urllib.request.build_opener(*handlers)
    manifest = json.loads((ROOT / "benchmarks/final-manifest.json").read_text())
    for item in manifest["instances"]:
        if item["kind"] != "real":
            continue
        path = ROOT / item["path"]
        if path.exists():
            data = path.read_bytes()
        else:
            with opener.open(item["download"], timeout=45) as response:
                archive = response.read(10_000_001)
            assert len(archive) <= 10_000_000, "archive exceeds download limit"
            name = path.stem
            with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as zipped:
                member = zipped.getmember(f"{name}/{name}.mtx")
                assert member.isfile() and member.size <= 10_000_000
                data = zipped.extractfile(member).read()
            assert hashlib.sha256(data).hexdigest() == item["sha256"], path
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        assert hashlib.sha256(data).hexdigest() == item["sha256"], path
        print(f"{path.name}: verified original bytes ({len(data)} bytes)")


if __name__ == "__main__":
    main()
