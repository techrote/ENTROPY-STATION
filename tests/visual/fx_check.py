#!/usr/bin/env python3
"""Run FX qualification with engine-error-aware gates and exact-source receipts."""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import platform
import re
import shutil
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[2]
ERROR = re.compile(r"^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)", re.MULTILINE)


def digest(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def git(*args: str) -> str:
    return subprocess.check_output(["git", "-C", str(ROOT), *args], text=True).strip()


def main() -> int:
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--render", action="store_true", help="Also run actual rendered occlusion probe")
    parser.add_argument("--output", type=pathlib.Path, default=ROOT / ".godot" / "fx-evidence")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    binary = pathlib.Path(shutil.which(args.godot) or args.godot).resolve()
    version = subprocess.check_output([str(binary), "--version"], text=True).strip()
    source_files = sorted({*ROOT.glob("presentation/fx/**/*.gd"),
                           *ROOT.glob("presentation/fx/**/*.gdshader"),
                           *ROOT.glob("presentation/telemetry/*.gd"),
                           *ROOT.glob("tests/visual/fx*")})
    sources = {str(p.relative_to(ROOT)): digest(p) for p in source_files if p.is_file()}
    tracked = set(git("ls-files").splitlines())
    untracked_sources = sorted(set(sources) - tracked)
    receipt = {
        "schema_version": 1, "mission": "ES-LAYERED-VISUAL-RENAISSANCE-002",
        "git_commit": git("rev-parse", "HEAD"), "git_tree": git("rev-parse", "HEAD^{tree}"),
        "working_tree_dirty": bool(git("status", "--porcelain", "--untracked-files=no")) or bool(untracked_sources),
        "untracked_source_files": untracked_sources,
        "source_sha256": sources, "engine_version": version,
        "engine_binary_sha256": digest(binary), "host": platform.platform(),
        "tests": [], "hardware_performance": "NOT_QUALIFIED", "status": "RUNNING",
    }
    commands = [
        ("headless_functional", [str(binary), "--headless", "--path", str(ROOT),
                                 "--script", "tests/visual/fx_smoke.gd"], "ES_FX_TEST_REPORT=", 90),
    ]
    if args.render:
        commands.append(("rendered_occlusion", [str(binary), "--path", str(ROOT),
                         "--rendering-method", "forward_plus", "--audio-driver", "Dummy", "--script",
                         "tests/visual/fx_render_probe.gd", "--", f"--output={output}"],
                         "ES_FX_RENDER_REPORT=", 240))
    success = True
    for name, command, marker, timeout in commands:
        start = time.monotonic()
        timed_out = False
        try:
            result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=timeout)
            log, code = result.stdout, result.returncode
        except subprocess.TimeoutExpired as error:
            log = error.stdout or ""
            if isinstance(log, bytes):
                log = log.decode("utf-8", errors="replace")
            code, timed_out = -1, True
        log_path = output / f"{name}.log"
        log_path.write_text(log, encoding="utf-8")
        reports = [line[len(marker):] for line in log.splitlines() if line.startswith(marker)]
        report = None
        if reports:
            try:
                report = json.loads(reports[-1])
            except json.JSONDecodeError:
                pass
        engine_errors = ERROR.findall(log)
        passed = code == 0 and not engine_errors and report is not None and not report.get("failures")
        success &= passed
        receipt["tests"].append({
            "name": name, "command": command, "returncode": code,
            "elapsed_s": time.monotonic() - start, "timed_out": timed_out,
            "engine_error_count": len(engine_errors), "passed": passed,
            "log": log_path.name, "log_sha256": digest(log_path), "report": report,
        })
        print(f"{name}: {'PASS' if passed else 'FAIL'}; engine errors={len(engine_errors)}; exit={code}")
        if not passed:
            print(log[-12000:])
    receipt["status"] = "PASS" if success else "FAIL"
    (output / "fx_qualification.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(f"Receipt: {output / 'fx_qualification.json'}")
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
