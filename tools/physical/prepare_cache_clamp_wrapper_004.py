"""Source-only D056 preflight for isolated wrapper prototype A; never compiles."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path

from native_collision_build_005 import prepare_sources
from native_momentum_binding_005 import source_rows

EXPECTED = {
    "src/dynamics/ccd/ccd_solver.rs": "f93ce8f847c714e6e789fa72c53ab9fc40704d6894e83577162de90b1b3008f8",
    "src/pipeline/physics_pipeline/substep.rs": "b93f4293149dc241d7f0c2106fbb7709d9df2be331590002a6d68d9c47edd101",
    "src/geometry/narrow_phase/queries.rs": "855e1910a167b20788d18f7ed5b3ff4560a46daed3fb0c16d0db4bb76f0c3aaf",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("work", "reports", "cache", "reference-inventory"):
        parser.add_argument("--" + name, type=Path, required=True)
    args = parser.parse_args()
    if args.work.exists() and any(args.work.iterdir()):
        raise ValueError("Source preparation requires an empty work directory")
    args.work.mkdir(parents=True, exist_ok=True)
    args.reports.mkdir(parents=True, exist_ok=True)
    expected = json.loads(args.reference_inventory.read_text())["scoped-spin"]
    outputs = {}
    derivations = {}
    options = dict(momentum_mode="state-joints-v2", cooperative_bvh_join=True,
        empty_contact_recycle=True, capsule_support=True, capsule_empty_scope=True,
        ccd_spin_transport=True, relative_rotation=False, gap_continuation=False)
    for label, enabled in (("d047-control", False), ("cache-A", True)):
        work = args.work / label
        reports = args.reports / label
        work.mkdir(); reports.mkdir()
        sources, derivations[label] = prepare_sources(work, reports, args.cache, "capsule-bvh",
            **options, ccd_empty_cache=enabled)
        outputs[label] = {name: {row["path"]: row["sha256"] for row in source_rows(root)}
                          for name, root in sources.items()}
    if outputs["d047-control"] != expected:
        raise ValueError("Disabled A selector changed selected D047 native source")
    changes = []
    for crate, files in expected.items():
        if outputs["cache-A"][crate].keys() != files.keys():
            raise ValueError("A changed the native source file population")
        for path, before in files.items():
            after = outputs["cache-A"][crate][path]
            if after != before:
                changes.append({"crate": crate, "path": path, "before": before, "after": after})
    if {(row["crate"], row["path"]): row["after"] for row in changes} != {
            ("rapier3d", path): sha for path, sha in EXPECTED.items()}:
        raise ValueError("A generated native source differs from the independently frozen donor")
    import native_ccd_empty_cache_005 as helper
    import native_collision_build_005 as builder
    receipt = {"schema_version": 1, "status": "SOURCE_PREPARED_NATIVE_NOT_RUN",
        "authorization": "D056_PREPARATION_ONLY", "donor_source": "5486680c22e7d97ffacbd3134e0476aa23f8a691",
        "selected_D047_checkout": "66acdfbf22240e1f3ab88556cea5fd73db5d6397",
        "helper_sha256": hashlib.sha256(Path(helper.__file__).read_bytes()).hexdigest(),
        "builder_sha256": hashlib.sha256(Path(builder.__file__).read_bytes()).hexdigest(),
        "default_disabled_source_exactly_equal_D047": True,
        "all_2d_sources_unchanged": outputs["cache-A"]["rapier2d"] == expected["rapier2d"],
        "all_parry_sources_unchanged": outputs["cache-A"]["parry3d"] == expected["parry3d"],
        "source_files_per_crate": {name: len(rows) for name, rows in expected.items()},
        "changed_native_files": changes, "application_order": "Complete D047 including d52 spin, then A, then final source inventory",
        "native_compilation": "NOT_RUN", "application_qualification": "NOT_RUN",
        "physical_selection": "NOT_SELECTED", "assigned_PR_changed": False, "product_payload_changed": False}
    (args.reports / "source-preparation.json").write_text(json.dumps(receipt, indent=2) + "\n")
    (args.reports / "source-preparation-inventories.json").write_text(json.dumps(outputs, indent=2) + "\n")
    (args.reports / "source-preparation-derivations.json").write_text(json.dumps(derivations, indent=2) + "\n")
    print(json.dumps({"status": receipt["status"], "native_files": sum(receipt["source_files_per_crate"].values()),
        "changed_files": len(changes), "2d_unchanged": receipt["all_2d_sources_unchanged"]}))


if __name__ == "__main__":
    main()
