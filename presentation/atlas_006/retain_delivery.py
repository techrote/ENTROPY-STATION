"""Retain small delivery receipts and bind them to the freshly verified archive."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--delivery", type=Path, required=True)
    parser.add_argument("--fresh", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    fresh = json.loads(args.fresh.read_text(encoding="utf-8")) if args.fresh.is_file() else {}
    packages = [p for p in args.delivery.glob("*") if p.is_dir() and (p / "BUILD_IDENTITY.json").is_file()]
    receipt = {"schema_version": 1, "package_count": len(packages), "fresh_status": fresh.get("status", "NOT_AVAILABLE"), "files": [], "errors": []}
    if len(packages) == 1:
        package = packages[0]
        identity = json.loads((package / "BUILD_IDENTITY.json").read_text(encoding="utf-8"))
        receipt.update({"source_commit": identity["source_commit"], "source_tree": identity["source_tree"]})
        for name in ("BUILD_IDENTITY.json", "QUALIFICATION.json", "MANIFEST.json", "PORTABLE_SMOKE.json", "PORTABLE_SMOKE.log"):
            path = package / name
            if not path.is_file():
                receipt["errors"].append("Missing metadata: " + name)
                continue
            data = path.read_bytes()
            digest = hashlib.sha256(data).hexdigest()
            extracted = Path(fresh.get("package_root", "")) / name
            matches = extracted.is_file() and hashlib.sha256(extracted.read_bytes()).hexdigest() == digest
            if fresh.get("status") == "PASS" and not matches:
                receipt["errors"].append("Metadata differs from fresh verified extraction: " + name)
            shutil.copy2(path, args.output / name)
            receipt["files"].append({"path": name, "bytes": len(data), "sha256": digest, "matches_fresh_extraction": matches})
        if fresh.get("status") == "PASS" and (fresh.get("source_commit") != identity["source_commit"] or fresh.get("source_tree") != identity["source_tree"]):
            receipt["errors"].append("Fresh extraction source identity mismatch")
    elif fresh.get("status") == "PASS":
        receipt["errors"].append("A successful extraction must have exactly one native source package")
    for digest_file in args.delivery.glob("*.zip.sha256"):
        shutil.copy2(digest_file, args.output / digest_file.name)
    receipt["status"] = "PASS" if fresh.get("status") == "PASS" and len(receipt["files"]) == 5 and not receipt["errors"] else "PARTIAL_OR_FAILED"
    (args.output / "retention.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt))
    return 1 if receipt["errors"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
