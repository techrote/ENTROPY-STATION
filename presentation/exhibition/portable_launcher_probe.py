"""Exercise the shipped 000PLAY launcher through one explicit diagnostic mode.

No engine override is accepted. Both platforms receive exactly the same fixed
user arguments; a spaced argument and shell metacharacters are byte witnesses.
This proves native launcher/layout behavior, never graphics performance.
"""
from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import signal
import subprocess
import tempfile

MODE = "--portable-smoke"
SCRIPT = "res://tests/visual/portable_smoke.gd"
PROBE_ARGS = [
    MODE,
    "--launcher-witness=argument with spaces",
    "--launcher-marker=ES_PORTABLE_LAUNCHER_V1",
    "--launcher-literal=semi;colon&literal",
    "--launcher-empty=",
]
ERROR = re.compile(r"^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)", re.MULTILINE)


def _bounded_run(command, cwd: Path, windows: bool, timeout: int):
    options = {"cwd": cwd, "stdin": subprocess.DEVNULL, "stdout": subprocess.PIPE,
               "stderr": subprocess.STDOUT, "text": True, "encoding": "utf-8",
               "errors": "replace", "start_new_session": not windows}
    if windows:
        options["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP
    process = subprocess.Popen(command, **options)
    timed_out = False
    try:
        output, _ = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        timed_out = True
        if windows:
            # Kill the command interpreter and its engine child, not just cmd.exe.
            taskkill = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32/taskkill.exe"
            subprocess.run([str(taskkill), "/PID", str(process.pid), "/T", "/F"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15, check=False)
        else:
            os.killpg(process.pid, signal.SIGKILL)
        if process.poll() is None:
            process.kill()
        output, _ = process.communicate(timeout=15)
    return process.returncode, output, timed_out


def probe_launcher(package: Path, logfile: Path, *, require_spaced_path: bool = False,
                   timeout: int = 180) -> dict:
    package = package.resolve()
    windows = platform.system() == "Windows"
    if platform.system() not in ("Linux", "Windows"):
        raise RuntimeError("Native evaluator launcher qualification supports Linux and Windows")
    launcher = package / ("000PLAY.bat" if windows else "000PLAY.sh")
    if not launcher.is_file() or launcher.is_symlink():
        raise RuntimeError("The shipped native 000PLAY launcher is missing or unsafe")
    has_spaces = " " in str(package)
    if require_spaced_path and not has_spaces:
        raise RuntimeError("Fresh extracted launcher qualification must use a path containing spaces")
    if windows:
        interpreter = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32/cmd.exe"
        # cmd.exe /s /c requires the outer quote pair around a quoted batch path.
        # This is passed as a native command-line string, not list2cmdline-escaped
        # again. Probe arguments are fixed constants, not a command override.
        arguments = " ".join('"' + arg + '"' for arg in PROBE_ARGS)
        command = f'"{interpreter}" /d /s /c ""{launcher}" {arguments}"'
    else:
        command = [str(launcher), *PROBE_ARGS]
    with tempfile.TemporaryDirectory(prefix="es-portable-unrelated-cwd-") as temporary:
        cwd = Path(temporary).resolve()
        unrelated = not cwd.is_relative_to(package) and not package.is_relative_to(cwd)
        if not unrelated:
            raise RuntimeError("Probe caller must be outside the extracted package")
        code, output, timed_out = _bounded_run(command, cwd, windows, max(1, min(timeout, 240)))
        caller = str(cwd)
    logfile.parent.mkdir(parents=True, exist_ok=True)
    logfile.write_text(output, encoding="utf-8")
    payloads = []
    for line in output.splitlines():
        if line.startswith("ES_PORTABLE_SMOKE="):
            try:
                payloads.append(json.loads(line.removeprefix("ES_PORTABLE_SMOKE=")))
            except json.JSONDecodeError:
                pass
    payload = payloads[0] if len(payloads) == 1 else {}
    invocation = payload.get("invocation", {})
    actual_arguments = invocation.get("user_arguments", [])
    forwarded = actual_arguments == PROBE_ARGS
    actual_project = invocation.get("project_root", "")
    project_matches = bool(actual_project) and Path(actual_project).resolve() == package / "project"
    engine_arguments = invocation.get("engine_arguments", [])
    # Godot consumes startup-only flags such as --headless and --path before
    # OS.get_cmdline_args(). Bind the observed display server and project root
    # instead; the script selector remains available as an exact argument pair.
    fixed_diagnostic = (
        invocation.get("headless") is True
        and MODE in actual_arguments
        and "--script" in engine_arguments
        and SCRIPT in engine_arguments
    )
    assertions_pass = isinstance(payload.get("checks"), int) and payload["checks"] >= 6 and payload.get("failures") == []
    engine_errors = ERROR.findall(output)
    passed = code == 0 and not timed_out and not engine_errors and len(payloads) == 1 and assertions_pass and forwarded and project_matches and fixed_diagnostic
    return {
        "schema_version": 1,
        "status": "PASS" if passed else "FAIL",
        "classification": "native_os_shipped_launcher_headless_layout",
        "platform": platform.system(),
        "launcher": str(launcher),
        "launcher_sha256": hashlib.sha256(launcher.read_bytes()).hexdigest(),
        "mode": MODE,
        "command": command,
        "caller_cwd": caller,
        "caller_cwd_unrelated_to_package": unrelated,
        "package_path_contains_spaces": has_spaces,
        "fixed_diagnostic_command_observed": fixed_diagnostic,
        "expected_user_arguments": PROBE_ARGS,
        "actual_user_arguments": actual_arguments,
        "user_arguments_preserved": forwarded,
        "project_root": actual_project,
        "project_root_matches_package": project_matches,
        "exit_code": code,
        "timed_out": timed_out,
        "engine_error_count": len(engine_errors),
        "scene_probe_ran": len(payloads) == 1,
        "scene_assertions_passed": assertions_pass,
        "scene_probe": payload,
        "hardware_rendered_acceptance": False,
        "ordinary_graphical_startup_measured": False,
        "log": str(logfile),
        "scope": "Actual shipped launcher, native OS, unrelated caller cwd, fixed headless scene/streaming diagnostic; not hardware or ordinary gameplay acceptance.",
    }
