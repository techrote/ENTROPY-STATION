"""Publish an immutable ES006 prerelease only from matching native and rendered evidence.

The workflow grants this one job contents:write. No branch is merged or updated.
Any failed upload remains a draft; existing tags/releases are never overwritten.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import zipfile

NATIVE_REQUIRED = {
    "retained-es002-suite", "source-assets-and-preservation", "production-asset-pipeline",
    "registered-passage-source-geometry", "machinery-clearance-bindings",
    "restored-passage-traversal", "three-gate-save-writer", "three-gate-fresh-process-reader",
    "authoring-workbench", "package-authoring-roundtrip", "strict-production-import",
    "authored-traversal", "portable-scene", "exact-source-identity",
}
RENDER_REQUIRED = NATIVE_REQUIRED | {
    "actual-atlas-render", "rendered-machinery-pixels", "articulated-crane-and-shadows",
    "authoritative-machinery-studies", "source-safe-actor-framing", "source-foreground-occlusion",
    "rendered-three-gate-restoration", "actual-authoring-editor", "benchmark-integrity",
    "rendered-sustained-observation",
}


def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def one(paths, description: str) -> Path:
    values = list(paths)
    if len(values) != 1:
        raise RuntimeError(f"Expected exactly one {description}; found {len(values)}")
    return values[0]


def read(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def qualify(receipt: dict, commit: str, tree: str, required: set[str]) -> None:
    if receipt.get("source_commit") != commit or receipt.get("source_tree") != tree:
        raise RuntimeError("Qualification belongs to a different immutable source")
    if receipt.get("status") != "PASS" or receipt.get("development_only") or receipt.get("source_dirty") or not receipt.get("source_unchanged"):
        raise RuntimeError("Failed, development-only or changing-source evidence cannot release an evaluator")
    tests = receipt.get("tests", [])
    if not tests or any(not item.get("passed") for item in tests):
        raise RuntimeError("Every recorded qualification group must pass")
    missing = required - {item["name"] for item in tests}
    if missing:
        raise RuntimeError("Required geometric/native/rendered evidence is absent: " + ", ".join(sorted(missing)))


def gh(arguments: list[str], *, check: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(["gh", *arguments], text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=check)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifacts", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--repository", default=os.environ.get("GITHUB_REPOSITORY", "techrote/ENTROPY-STATION"))
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=root, text=True).strip()
    if os.environ.get("GITHUB_SHA", commit) != commit:
        raise RuntimeError("Workflow checkout and trigger SHA disagree")
    if args.output.exists():
        raise RuntimeError("Use a fresh release preparation directory")
    args.output.mkdir(parents=True)
    tag = "es006-evaluator-" + commit[:12]
    run_url = f"https://github.com/{args.repository}/actions/runs/{args.run_id}"
    release_base = f"https://github.com/{args.repository}/releases/download/{tag}/"
    product = {"schema_version": 1, "source_commit": commit, "source_tree": tree,
               "disposition": "Experimental / Draft / HOLD", "owner_hardware_acceptance": "PENDING",
               "tag": tag, "qualified_run": run_url, "packages": [],
               "physics_scope": "Authored builtin Godot laboratory fixtures; no mission004/Rapier acceptance"}
    assets: list[Path] = []
    for platform in ("Windows-x64", "Linux-x64"):
        folder = one(args.artifacts.glob(f"ES-006-{platform}-{commit}"), platform + " artifact")
        qualification_path = one((p for p in folder.rglob("qualification.json") if p.parent.name == "es006-native"), platform + " native qualification")
        qualification = read(qualification_path)
        qualify(qualification, commit, tree, NATIVE_REQUIRED)
        fresh = read(one(folder.rglob("fresh-extraction.json"), platform + " fresh extraction"))
        retained_path = one(folder.rglob("retention.json"), platform + " metadata retention")
        retention = read(retained_path)
        identity = read(retained_path.parent / "BUILD_IDENTITY.json")
        for value in (fresh, retention, identity):
            if value.get("source_commit") != commit or value.get("source_tree") != tree:
                raise RuntimeError("Package/extraction/retention source identity disagreement")
        if fresh.get("status") != "PASS" or retention.get("status") != "PASS" or fresh.get("platform") != platform:
            raise RuntimeError("Native package and fresh extraction must both pass on their target OS")
        if fresh.get("engine_error_count") != 0 or not fresh.get("scene_probe_ran"):
            raise RuntimeError("The actual extracted launcher must run without engine errors")
        archive = one(folder.rglob("ENTROPY-STATION-Environmental006-" + platform + "-" + commit[:12] + ".zip"), platform + " evaluator ZIP")
        sha = digest(archive)
        sidecar = archive.with_suffix(".zip.sha256")
        if sha != fresh.get("archive_sha256") or sidecar.read_text().split()[0] != sha:
            raise RuntimeError("Evaluator ZIP differs from the freshly verified bytes")
        with zipfile.ZipFile(archive) as packed:
            prefix = one((Path(n).parent for n in packed.namelist() if n.count("/") == 1 and n.endswith("/BUILD_IDENTITY.json")), "packed identity root").as_posix()
            launcher = "000PLAY.bat" if platform == "Windows-x64" else "000PLAY.sh"
            if prefix + "/" + launcher not in packed.namelist():
                raise RuntimeError("The advertised ordinary launcher is absent")
            for name in ("BUILD_IDENTITY.json", "QUALIFICATION.json", "MANIFEST.json", "PORTABLE_SMOKE.json"):
                if packed.read(prefix + "/" + name) != (retained_path.parent / name).read_bytes():
                    raise RuntimeError("Retained metadata differs from the actual evaluator ZIP: " + name)
        destination = args.output / archive.name
        shutil.copy2(archive, destination)
        shutil.copy2(sidecar, args.output / sidecar.name)
        assets.extend([destination, args.output / sidecar.name])
        product["packages"].append({"platform": platform, "archive": archive.name, "bytes": archive.stat().st_size,
                                    "sha256": sha, "download": release_base + archive.name,
                                    "verified_files": fresh["verified_files"], "verified_bytes": fresh["verified_bytes"],
                                    "native_groups": len(qualification["tests"]), "fresh_launcher": "PASS"})
    rendered_folder = one(args.artifacts.glob(f"ES-006-Rendered-Software-{commit}"), "rendered software artifact")
    rendered = read(one((p for p in rendered_folder.rglob("qualification.json") if p.parent.name == "es006-rendered"), "rendered qualification"))
    qualify(rendered, commit, tree, RENDER_REQUIRED)
    product["rendered_groups"] = len(rendered["tests"])
    product["rendering_scope"] = "Actual Forward+/software Vulkan correctness; not owner-hardware performance"
    evidence = args.output / ("ES006-EVIDENCE-" + commit[:12] + ".zip")
    with zipfile.ZipFile(evidence, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as packed:
        for path in sorted(args.artifacts.rglob("*")):
            if path.is_file() and path.suffix.lower() != ".zip" and "project" not in path.relative_to(args.artifacts).parts:
                packed.write(path, path.relative_to(args.artifacts).as_posix())
    product["evidence"] = {"archive": evidence.name, "bytes": evidence.stat().st_size, "sha256": digest(evidence), "download": release_base + evidence.name,
                           "scope": "Complete retained qualification logs/captures/benchmark history; duplicate isolated-editor project and evaluator ZIPs excluded"}
    assets.append(evidence)
    for source, name in ((root / "presentation/atlas_006/OWNER_GUIDE.md", "START_HERE.md"), (root / "docs/006/INTEGRATION-007.md", "INTEGRATION_007.md")):
        shutil.copy2(source, args.output / name)
        assets.append(args.output / name)
    identity_path = args.output / "ES006_DELIVERY.json"
    identity_path.write_text(json.dumps(product, indent=2) + "\n", encoding="utf-8")
    assets.append(identity_path)
    hashes = args.output / "SHA256SUMS"
    hashes.write_text("".join(digest(p) + "  " + p.name + "\n" for p in assets), encoding="utf-8")
    assets.append(hashes)
    notes = args.output / "RELEASE_NOTES.md"
    notes.write_text(
        "# Environmental Atlas006 — Experimental / Draft / HOLD\n\n"
        f"Immutable product source `{commit}`, tree `{tree}`. No game-main merge.\n\n"
        "Download the Windows or Linux evaluator ZIP, extract the entire folder, then run `000PLAY.bat` or `000PLAY.sh`. The official Godot runtime is bundled. "
        "Five new environments, the original five ES002 scenes, independent machinery, connected traversal and authoring are included. "
        "See `START_HERE.md` for controls and the short feature tour.\n\n"
        "Both native OS packages passed exact-source qualification and their actual launcher after fresh spaced-path extraction. "
        "Measured aperture crossovers, crouched partial membrane passage, stand refusal and fresh-process saved-stance restoration are required release gates. "
        "Rendered software Vulkan evidence is retained separately; owner hardware performance remains unmeasured.\n\n"
        f"Qualified run: {run_url}\n\n"
        "Package/source/evidence hashes are in `ES006_DELIVERY.json` and `SHA256SUMS`; 007 intake is in `INTEGRATION_007.md`. "
        "These laboratory collision/state fixtures do not establish Rapier or mission004 production authority.\n",
        encoding="utf-8")
    if args.publish:
        for endpoint in (f"repos/{args.repository}/releases/tags/{tag}", f"repos/{args.repository}/git/ref/tags/{tag}"):
            found = gh(["api", endpoint], check=False)
            if found.returncode == 0:
                raise RuntimeError("Refusing to overwrite an existing release or tag: " + tag)
            if "404" not in found.stderr:
                raise RuntimeError("Could not safely determine existing publication state: " + found.stderr)
        gh(["release", "create", tag, *[str(p) for p in assets], "--repo", args.repository,
            "--target", commit, "--title", "ES006 evaluator " + commit[:12] + " — Experimental / Draft / HOLD",
            "--notes-file", str(notes), "--draft", "--prerelease"])
        prepared = json.loads(gh(["api", f"repos/{args.repository}/releases/tags/{tag}"]).stdout)
        uploaded = {row["name"]: row for row in prepared["assets"]}
        if not prepared["draft"] or not prepared["prerelease"] or set(uploaded) != {p.name for p in assets}:
            raise RuntimeError("Prepared draft release does not have the expected asset set")
        for path in assets:
            remote = uploaded[path.name]
            if remote["size"] != path.stat().st_size or (remote.get("digest") and remote["digest"] != "sha256:" + digest(path)):
                raise RuntimeError("Prepared release asset identity disagreement: " + path.name)
        gh(["release", "edit", tag, "--repo", args.repository, "--draft=false", "--prerelease"])
        published = json.loads(gh(["api", f"repos/{args.repository}/releases/tags/{tag}"]).stdout)
        target = json.loads(gh(["api", f"repos/{args.repository}/commits/{tag}"]).stdout)
        if published["draft"] or not published["prerelease"] or target["sha"] != commit:
            raise RuntimeError("Published prerelease identity or disposition disagreement")
        (args.output / "PUBLISHED_RELEASE.json").write_text(json.dumps({"url": published["html_url"], "tag": tag, "source_commit": commit,
            "assets": [{"name": x["name"], "bytes": x["size"], "digest": x.get("digest"), "url": x["browser_download_url"]} for x in published["assets"]]}, indent=2) + "\n")
    print(json.dumps({"status": "PUBLISHED" if args.publish else "PREPARED", "source_commit": commit, "source_tree": tree,
                      "tag": tag, "output": str(identity_path), "package_count": len(product["packages"])}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
