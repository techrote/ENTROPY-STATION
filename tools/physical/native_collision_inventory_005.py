"""Bind standalone collision qualification to actual post-patch native bytes."""
from __future__ import annotations
import json
from pathlib import Path
from install_dependencies import sha256
from native_momentum_binding_005 import source_rows


def begin_inventory(sources: dict[str, Path], output: Path, receipt: dict) -> dict:
    inventory = {name: source_rows(root) for name, root in sorted(sources.items())}
    path = output / "native-source-inventory.json"
    path.write_text(json.dumps(inventory, indent=2) + "\n", encoding="utf-8")
    receipt["native_source_inventory"] = {
        "path": path.name, "sha256": sha256(path),
        "file_count": sum(len(rows) for rows in inventory.values()),
        "verified_before_and_after_build": False,
        "scope": "Actual post-patch native Rust sources and Cargo manifests; wrapper feature seed is separately authenticated",
    }
    return inventory


def finish_inventory(sources: dict[str, Path], inventory: dict, receipt: dict) -> None:
    for name, root in sources.items():
        if source_rows(root) != inventory[name]:
            raise RuntimeError("Native collision source changed during compilation: " + name)
    receipt["native_source_inventory"]["verified_before_and_after_build"] = True
