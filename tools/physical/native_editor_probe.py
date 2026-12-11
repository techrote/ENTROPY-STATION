"""Observe custom editor libraries through a real, normally terminated editor."""
from __future__ import annotations
import hashlib
from pathlib import Path
from run_lab import run_logged

PLUGIN = "res://addons/rapier/experiments/compatibility-005/editor_probe/plugin.cfg"


def run_editor_identity(stage: Path, engine: str, expected: str, log: Path) -> dict:
    project = stage / "project.godot"
    original = project.read_bytes()
    # The selected physical foundation has no editor plugins. Refuse to replace
    # an unknown later plugin list rather than reducing editor capabilities.
    if b"[editor_plugins]" in original:
        raise ValueError("Existing editor plugin configuration needs explicit additive probe integration")
    instrumented = original + ('\n[editor_plugins]\nenabled=PackedStringArray("' + PLUGIN + '")\n').encode("utf-8")
    record = {"original_project_sha256": hashlib.sha256(original).hexdigest(),
              "instrumented_project_sha256": hashlib.sha256(instrumented).hexdigest(),
              "plugin": PLUGIN, "scope": "Temporary read-only observation plugin; ordinary editor startup/shutdown"}
    try:
        project.write_bytes(instrumented)
        row = run_logged([str(engine), "--headless", "--path", str(stage), "--editor", "--quit-after", "180",
                          "--", "--expected-native-version=" + expected], log, timeout=120, abort_on_script_error=True)
        row["editor_probe_configuration"] = record
        return row
    finally:
        project.write_bytes(original)
        record["restored_project_sha256"] = hashlib.sha256(project.read_bytes()).hexdigest()
