#!/usr/bin/env python3
"""Finalize selected HV1 authoring metadata without changing rendered pixels.

calibrate: authenticate recipes and indexed bytes, align machinery anchors,
record nominal catwalk dimensions, reindex only environment.json.
report: after committing those changes, bind the selected collection to that
exact commit/tree and preserve superseded selection and rendered comparison refs.
"""
from __future__ import annotations
import argparse
import copy
import hashlib
import json
from pathlib import Path
import subprocess

BASE_SHA = "8f22307a33a49cc2fc27d8fb6a937bf28fb82a1a61fac9fa4de640c4953ae5a6"
WRAPPER_SHA = "cf47954bdbf8a8e9dcc9b34d4ff7843f2682abcacc7f03baf2c960738ce64675"
REVISION = "ES-HV-METADATA-1"
RUN = 48693282954
PACKS = {
    "pressure_habitat": {
        "anchor": [-11.8, -2.91, 0.02], "deck_z": -0.6, "grating_z": 0.0,
        "render_artifact_commit": "144ae94d1191ff6546381ea8b5af8c3ce3fb02e6",
        "render_pack_tree": "38d4b4d2b7b04783479d64622b64b3625841fb10",
        "objects": 205, "image": "03-pressure_habitat.png",
        "review": "Selected after exact Godot before/after review: broken asymmetric pressure fragments preserve the green refuge vista and remove the regular foreground hex grid.",
    },
    "biomechanical_vault": {
        "anchor": [-10.7, -3.7, -0.15], "deck_z": -0.4, "grating_z": 0.2,
        "render_artifact_commit": "82c22ad7631a4548726c3e9c4f5b4f5f08a567f6",
        "render_pack_tree": "84d2fa85133222c5a9623deab08dd024ad6032bb",
        "objects": 194, "image": "04-biomechanical_vault.png",
        "review": "Selected after exact Godot before/after review: asymmetric shadowed cradle and service harnesses reveal the distant cold aperture; the luminous radial wheel and repeated bright lamps are removed.",
    },
}


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def json_bytes(value) -> bytes:
    return (json.dumps(value, indent=2, ensure_ascii=True) + "\n").encode("utf-8")


def read_json(path: Path):
    if path.is_symlink():
        raise ValueError(f"refusing symlink: {path}")
    return json.loads(path.read_bytes())


def git(root: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(root), *args], text=True).strip()


def authenticate_source(root: Path):
    for relative, expected in [
        ("art_source/build_orbitals.py", BASE_SHA),
        ("art_source/refine_habitat_vault.py", WRAPPER_SHA),
    ]:
        path = root / relative
        if path.is_symlink() or digest(path.read_bytes()) != expected:
            raise ValueError(f"source recipe authentication failed: {relative}")


def verify_index(folder: Path, index: dict) -> dict[str, tuple[int, str]]:
    result = {}
    for entry in index["files"]:
        name = entry["path"]
        if not isinstance(name, str) or not name or name in (".", "..") or "/" in name or "\\" in name:
            raise ValueError("expected a safe pack-local filename")
        if name in result:
            raise ValueError(f"duplicate indexed path: {name}")
        path = folder / name
        if path.is_symlink():
            raise ValueError(f"refusing symlink asset: {path}")
        data = path.read_bytes()
        witness = (len(data), digest(data))
        if witness != (entry["bytes"], entry["sha256"]):
            raise ValueError(f"indexed bytes changed before metadata edit: {name}")
        result[name] = witness
    if sum(v[0] for v in result.values()) != index["total_bytes"]:
        raise ValueError("asset index total does not match indexed file sizes")
    if "environment.json" not in result:
        raise ValueError("manifest is missing from the asset index")
    return result


def edited_manifest(manifest: dict, env_id: str, tool_sha: str) -> dict:
    result = copy.deepcopy(manifest)
    spec = PACKS[env_id]
    provenance = result["provenance"]
    if result["environment_id"] != "es:" + env_id:
        raise ValueError("environment identity mismatch")
    if provenance.get("recipe_sha256") != WRAPPER_SHA or provenance.get("base_recipe", {}).get("sha256") != BASE_SHA:
        raise ValueError("metadata calibration only applies to the authenticated HV1 wrapper")
    if result.get("traversal", {}).get("mode") != "visual_mock" or result["traversal"].get("floor_y_m") != -5.5:
        raise ValueError("expected the original explicit visual_mock traversal envelope")
    matches = [anchor for anchor in result["anchors"] if anchor["id"] == "machinery"]
    if len(matches) != 1 or matches[0]["position_m"] not in ([8, -2, 0], spec["anchor"]):
        raise ValueError("unexpected machinery anchor; refusing to replace an authored correction")
    matches[0]["position_m"] = spec["anchor"]
    provenance["authoring_metadata"] = {
        "revision": REVISION,
        "tool": "res://art_source/finalize_refinement_selection.py",
        "tool_sha256": tool_sha,
        "rendered_pixels_modified": False,
        "render_recipe_modified": False,
        "coordinate_space": "canonical sector XYZ metres; Y up, source camera convention unchanged",
        "machinery_anchor": {
            "prior_generic_position_m": [8, -2, 0],
            "selected_position_m": spec["anchor"],
            "source": "exact dead_meter origin in the authenticated refinement builder",
            "meaning": "service-controller authoring anchor; not an authoritative simulated mechanism",
        },
        "catwalk_reference": {
            "source": "build_orbitals.catwalk(group='infrastructure', y=-5.8, z=deck_z, rail=False)",
            "geometry_space": "nominal authored box dimensions before edge bevel; not reconstructed from the image",
            "deck_center_m": [0, -5.8, spec["deck_z"]],
            "deck_size_m": [32, 0.38, 1.2],
            "deck_nominal_top_y_m": -5.61,
            "deck_bevel_m": 0.04,
            "grating_count": 96,
            "grating_first_center_m": [-16, -5.58, spec["grating_z"]],
            "grating_spacing_x_m": 0.33,
            "grating_size_m": [0.09, 0.07, 0.1],
            "grating_bevel_m": 0.01,
            "grating_nominal_top_y_m": -5.545,
            "visual_mock_floor_y_m": -5.5,
            "visual_mock_clearance_above_grating_m": 0.045,
            "collision_status": "authored visual reference only; existing independent proxy remains approximate and unbound to authoritative contact simulation",
        },
    }
    return result


def calibrate(root: Path) -> dict:
    authenticate_source(root)
    tool_sha = digest(Path(__file__).read_bytes())
    plans = []
    for env_id in PACKS:
        folder = root / "content" / "architecture" / env_id
        if folder.is_symlink():
            raise ValueError(f"refusing symlink pack: {folder}")
        manifest_path, index_path = folder / "environment.json", folder / "asset_index.json"
        manifest, index = read_json(manifest_path), read_json(index_path)
        before = verify_index(folder, index)
        updated = edited_manifest(manifest, env_id, tool_sha)
        raw = json_bytes(updated)
        new_index = copy.deepcopy(index)
        for entry in new_index["files"]:
            if entry["path"] == "environment.json":
                entry.update(bytes=len(raw), sha256=digest(raw))
        new_index["total_bytes"] = sum(entry["bytes"] for entry in new_index["files"])
        plans.append((env_id, folder, before, raw, new_index))
    receipts = []
    # Both packs and all source bytes are verified before either pack is edited.
    for env_id, folder, before, raw, new_index in plans:
        (folder / "environment.json").write_bytes(raw)
        (folder / "asset_index.json").write_bytes(json_bytes(new_index))
        after = verify_index(folder, new_index)
        unchanged = [name for name in before if name != "environment.json" and before[name] == after[name]]
        if len(unchanged) != len(before) - 1:
            raise ValueError("a non-manifest indexed source changed")
        receipts.append({
            "environment_id": env_id,
            "manifest_before": {"bytes": before["environment.json"][0], "sha256": before["environment.json"][1]},
            "manifest_after": {"bytes": len(raw), "sha256": digest(raw)},
            "indexed_non_manifest_files_verified_unchanged": len(unchanged),
            "indexed_files": len(after),
            "indexed_bytes": new_index["total_bytes"],
            "pixels_modified": False,
            "machinery_anchor_m": PACKS[env_id]["anchor"],
            "visual_mock_floor_y_m": -5.5,
            "nominal_grating_top_y_m": -5.545,
            "visual_clearance_m": 0.045,
        })
    return {"schema_version": 1, "revision": REVISION, "ok": True,
            "tool_sha256": tool_sha, "base_recipe_sha256": BASE_SHA,
            "wrapper_recipe_sha256": WRAPPER_SHA, "packs": receipts}


def report(root: Path) -> dict:
    authenticate_source(root)
    receipt_path = root / "art_source/evidence/selected_collection.json"
    selected = read_json(receipt_path)
    commit, tree = git(root, "rev-parse", "HEAD"), git(root, "rev-parse", "HEAD^{tree}")
    if git(root, "diff", "--name-only", "HEAD", "--", "content/architecture/pressure_habitat", "content/architecture/biomechanical_vault"):
        raise ValueError("commit calibrated pack metadata before binding the selected collection")
    superseded = selected.setdefault("superseded_packs", [])
    for env_id, spec in PACKS.items():
        pack = next(p for p in selected["packs"] if p["id"] == env_id)
        if pack.get("source_recipe_sha256") != WRAPPER_SHA:
            superseded.append(copy.deepcopy(pack))
        folder = root / "content/architecture" / env_id
        manifest = read_json(folder / "environment.json")
        index = read_json(folder / "asset_index.json")
        verify_index(folder, index)
        evidence = f"art_source/evidence/refinement-{RUN}/{env_id}"
        preview = read_json(root / evidence / "godot-comparison/preview-intake.json")
        rendered = read_json(root / evidence / "godot-comparison/exhibition-render.json")
        frame = next(x for x in rendered["images"] if x["file"] == spec["image"])
        pack.update(
            asset_commit=commit, asset_tree=tree,
            asset_pack_tree=git(root, "rev-parse", f"HEAD:content/architecture/{env_id}"),
            workflow_run=RUN,
            workflow_url=f"https://github.com/techrote/ENTROPY-STATION/actions/runs/{RUN}",
            source_head="9b63e55a6ebc0fb0d877ee2c2350e1e1cbae7cae",
            source_recipe="art_source/refine_habitat_vault.py",
            source_recipe_revision="ES-FOUNDRY-002.4-HV1",
            source_recipe_sha256=WRAPPER_SHA,
            manifest_git_blob=git(root, "rev-parse", f"HEAD:content/architecture/{env_id}/environment.json"),
            asset_index_git_blob=git(root, "rev-parse", f"HEAD:content/architecture/{env_id}/asset_index.json"),
            indexed_files=len(index["files"]), indexed_bytes=index["total_bytes"],
            source_objects=spec["objects"],
            source_object_count_semantics="mesh construction counter; excludes authored curve primitives, cameras and lights",
            offline_render_seconds=manifest["provenance"]["render_seconds"],
            render_camera=manifest["provenance"]["render_camera"],
            receipt_directory=evidence,
            tracked_receipt_names=["blender-prefetch.json", "blender-receipt.json", "refinement-intake.json",
                                   "render_receipt.json", "depth-conversion.json", "foundry-validation.json",
                                   "root-import-check.json", "root-asset-validation.json", "refinement-native-import.log"],
            rendered_artifact={
                "commit": spec["render_artifact_commit"], "pack_tree": spec["render_pack_tree"],
                "metadata_superseded_only": True, "pixels_modified": False,
            },
            metadata_revision=REVISION,
            metadata_receipt="art_source/evidence/refinement-selection/metadata-calibration.json",
            comparison={
                "image": f"{evidence}/godot-comparison/{spec['image']}",
                "source_commit": preview["source_commit"], "source_tree": preview["source_tree"],
                "decoded_pixel_sha256": frame["decoded_pixel_sha256"],
                "classification": rendered["renderer"]["classification"],
                "hardware_acceptance": False,
                "prior_evidence_commit": "6967b6148d8f93e7a39e0bd6e6fc142c4469b4ce",
                "selection_review": spec["review"],
            },
        )
        pack["shared_source"]["role"] = "unlit painted remote radiance; no geometric auxiliary channels"
        pack["checks"].update(actual_godot_comparison="PASS", metadata_only_reindex="PASS")
    selected["selection_revision"] = "ES-FOUNDRY-002.4-HV1-selected"
    selected["evidence_class"] = (
        "Exact-source offline Blender CPU renders, manifest/index validation, native import and actual "
        "Godot Forward+ software-Vulkan artistic comparisons. No hardware gameplay-performance acceptance."
    )
    selected["refinement_recipe"] = {
        "path": "art_source/refine_habitat_vault.py", "revision": "ES-FOUNDRY-002.4-HV1",
        "sha256": WRAPPER_SHA, "source_commit": "9b63e55a6ebc0fb0d877ee2c2350e1e1cbae7cae",
        "base_recipe_sha256": BASE_SHA,
        "selected_environments": list(PACKS),
        "metadata_postprocess": "art_source/finalize_refinement_selection.py",
        "metadata_revision": REVISION,
    }
    total = selected["totals"]
    total["indexed_pack_files"] = sum(p["indexed_files"] for p in selected["packs"])
    total["indexed_pack_bytes"] = sum(p["indexed_bytes"] for p in selected["packs"])
    total["combined_bytes_excluding_import_metadata_and_evidence"] = total["indexed_pack_bytes"] + total["shared_painting_bytes"]
    total["offline_render_seconds_sum"] = round(sum(p["offline_render_seconds"] for p in selected["packs"]), 3)
    depth_png = depth_exr = 0
    for pack in selected["packs"]:
        index = read_json(root / pack["asset_index"])
        depth_png += sum(e["bytes"] for e in index["files"] if e["path"].endswith("_depth.png"))
        depth_exr += sum(e["bytes"] for e in index["files"] if e["path"].endswith("_depth.exr"))
    total["retained_png16_depth_bytes"], total["selected_exr_depth_bytes"] = depth_png, depth_exr
    selected["refinement_recovery"] = {
        "archive_fetch_failure_run": 48692037393,
        "render_success_native_import_failure_run": 48692405087,
        "selected_success_run": RUN,
        "failure_reason": "Godot scanned Blender startup .blend files inside the temporary out tool cache; no environment asset failed.",
        "correction": "Place out/.gdignore before acquiring authoring tools. Keep exact frozen render settings and archive pin.",
        "earlier_rendered_results_preserved": True,
    }
    selected["limitations"] = [
        item for item in selected["limitations"]
        if not item.startswith("Native import logs") and not item.startswith("Whole-exhibition")
    ] + [
        "Original ES-FOUNDRY-002.3 import logs remain in Actions; selected refinement logs are force-committed with their receipts.",
        "Artistic selection reviewed actual Godot frames. Procedural foreground microdetail remains lower than the painted radiance.",
        "Metadata floor height and catwalk dimensions are explicit visual references, not authoritative contact simulation.",
        "Parent integration owns the final combined exhibition, streaming, package source gate and hardware acceptance.",
    ]
    receipt_path.write_bytes(json_bytes(selected))
    qpath = root / "art_source/QUALIFICATION-002.md"
    q = qpath.read_text(encoding="utf-8")
    rows = []
    for pack in selected["packs"]:
        camera = {"side": "Side orthographic", "oblique": "Oblique orthographic", "perspective": "Perspective"}[pack["projection"]]
        ref = pack["asset_commit"]
        rows.append(f"| {pack['title']} | {camera} | {pack['source_objects']} | {pack['offline_render_seconds']:.3f} | {pack['indexed_bytes']:,} | [{ref[:7]}](https://github.com/techrote/ENTROPY-STATION/commit/{ref}) |")
    table = "| Original location | Source camera | Recipe-counted meshes | Offline seconds | Indexed pack bytes | Selected asset commit |\n| --- | --- | ---: | ---: | ---: | --- |\n" + "\n".join(rows)
    q = q.replace("<!-- SELECTED-PACK-TABLE -->", table)
    size = f"{total['indexed_pack_bytes']:,} indexed pack bytes plus {total['shared_painting_bytes']:,} shared radiance bytes: **{total['combined_bytes_excluding_import_metadata_and_evidence']:,} bytes** combined ({total['combined_bytes_excluding_import_metadata_and_evidence']/1048576:.2f} MiB)"
    q = q.replace("<!-- SELECTED-STORAGE -->", size)
    q = q.replace("<!-- SELECTED-DEPTH-SIZES -->", f"{depth_png:,} source PNG16 bytes and {depth_exr:,} selected float EXR bytes")
    qpath.write_text(q, encoding="utf-8", newline="\n")
    return {"ok": True, "asset_commit": commit, "asset_tree": tree,
            "selection_revision": selected["selection_revision"], "totals": total}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path("."))
    parser.add_argument("--phase", choices=("calibrate", "report"), default="calibrate")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    root = args.project.resolve()
    result = calibrate(root) if args.phase == "calibrate" else report(root)
    raw = json_bytes(result)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        if args.output.is_symlink():
            raise ValueError("refusing symlink receipt destination")
        args.output.write_bytes(raw)
    print(raw.decode("utf-8"), end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
