"""Run source-bound physical suites on the actual installed backends.

A missing suite marker, parser error, timeout or skipped suite cannot become a
pass.  Hosted/software rendering proves functional behavior only.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import platform
import shutil
import sys
import tempfile
from run_lab import stage_project, run_logged, ROOT

REQUIRED = {"engine", "domains", "actors", "spacecraft", "expedition"}

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", default="4.7.2-stable",
                        choices=["4.7.2-stable", "4.8-stable"])
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts" / "physical")
    parser.add_argument("--cache", type=Path)
    parser.add_argument("--stage", type=Path)
    parser.add_argument("--suite", action="append")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    report = {"schema_version": 1, "status": "RUNNING",
              "engine": args.engine, "platform": platform.platform(),
              "evidence_class": "headless_functional",
              "hardware_performance_accepted": False, "suites": [], "failures": [],
              "requested_suites": args.suite or sorted(REQUIRED),
              "complete_program": set(args.suite or REQUIRED) == REQUIRED}
    stage = args.stage or Path(tempfile.mkdtemp(prefix="entropy-qualification-"))
    try:
        prepared = stage_project(stage, args.engine, args.cache)
        report["source"] = prepared["receipt"]["source"]
        report["dependencies"] = prepared["receipt"]["dependencies"]
        base = [prepared["engine"], "--headless", "--path", str(stage)]
        imported = run_logged(base + ["--editor", "--import"], args.output / "import.log")
        report["import"] = imported
        if imported["returncode"] or imported["script_errors"]:
            report["failures"].append("import")
        else:
            files = sorted((stage / "tests" / "physical").glob("*_test.gd"))
            wanted = set(args.suite) if args.suite else REQUIRED
            seen = set()
            for path in files:
                suite = path.name.removesuffix("_test.gd")
                if suite not in wanted:
                    continue
                row = run_logged(base + ["--script", "res://" + path.relative_to(stage).as_posix()],
                                 args.output / (suite + ".log"), timeout=300)
                row["suite"] = suite
                text = (args.output / row["log"]).read_text(encoding="utf-8")
                markers = [line.split("ES_PHYSICAL_RESULT ", 1)[1] for line in text.splitlines()
                           if "ES_PHYSICAL_RESULT " in line]
                try:
                    if len(markers) != 1:
                        raise ValueError("Expected exactly one final suite marker")
                    row["result"] = json.loads(markers[0])
                    if row["result"].get("suite") != suite:
                        raise ValueError("Suite marker identity mismatch")
                    if not isinstance(row["result"].get("checks"), int) or row["result"]["checks"] <= 0:
                        raise ValueError("No executed checks")
                    if row["result"].get("failures") != 0:
                        raise ValueError("Suite contains failed checks")
                except (ValueError, TypeError) as exc:
                    row["marker_error"] = str(exc)
                row["pass"] = not (row["returncode"] or row["script_errors"] or row.get("marker_error"))
                seen.add(suite)
                if not row["pass"]:
                    report["failures"].append(suite)
                report["suites"].append(row)
            for missing in sorted(wanted - seen):
                report["failures"].append("missing_suite:" + missing)
        stage_receipt = stage / "physical-stage.json"
        if stage_receipt.exists():
            shutil.copy2(stage_receipt, args.output / stage_receipt.name)
    except Exception as exc:
        report["failures"].append(type(exc).__name__ + ": " + str(exc))
    report["status"] = "FAIL" if report["failures"] else "PASS"
    report["artifact_hashes"] = {
        path.name: hashlib.sha256(path.read_bytes()).hexdigest()
        for path in sorted(args.output.glob("*")) if path.is_file() and path.name != "qualification.json"}
    (args.output / "qualification.json").write_text(json.dumps(report, indent=2, default=str) + "\n",
                                                   encoding="utf-8")
    print(json.dumps(report, indent=2, default=str), flush=True)
    return 1 if report["failures"] else 0

if __name__ == "__main__":
    raise SystemExit(main())
