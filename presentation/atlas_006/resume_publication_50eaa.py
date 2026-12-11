"""Resume only the existing, hash-matching ES006 50eaa draft; never rebuild assets.

The product's publisher successfully uploaded its draft but used the public
tag-release lookup before publication. Drafts are found through the release list
and addressed by release ID here. Product identity remains the qualified SHA,
independent of this delivery-only workflow's GITHUB_SHA.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import time
import zipfile

REPO = "techrote/ENTROPY-STATION"
PRODUCT = "50eaa02f609668ad2e28f82189e576bcdd065fa6"
TREE = "c543d119937d474e851e2c866b4cf9ec4674eab8"
TAG = "es006-evaluator-50eaa02f6096"
RUN = 48840143027
JOBS = {150177579255: "Native Windows-x64 evaluator", 150177579508: "Native Linux-x64 evaluator",
        150177579120: "Rendered software correctness and full-history observation"}
ARTIFACTS = {
    16552627962: "0a9c136bd248aca2dffea7d866380d40b3f689d2f37180d6a9fa5562d62524b1",
    16552829302: "2136e5f68e6596973bc806075aad0f190cdc26a691cb8d7904e409b17a8139d4",
    16553973881: "28c2fbe714fdaeabc81f455b465a0d727509dfb67fa2fc032e4f8a153e45f0d2",
    16554218486: "75bc5326cfaff5f8277e9913b7a9596b9bc94340dd97f51c7a4173d4481726c4",
}
PACKAGE_HASHES = {
    "Windows-x64": "52b718357bba522fa57f9d4a47ee5491676bddc057c5cf97b8189a3a4b5fabc4",
    "Linux-x64": "db6ceceaecba027fd4f2789ba717041a7bea70c5865a21ebce79da34e22458a5",
}


def api(endpoint: str, *, method: str = "GET", body: dict | None = None):
    command = ["gh", "api", "repos/" + REPO + "/" + endpoint, "--method", method]
    if body is not None:
        command += ["--input", "-"]
    result = subprocess.run(command, input=json.dumps(body) if body is not None else None,
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        raise RuntimeError("GitHub API request failed: " + endpoint + ": " + result.stderr)
    return json.loads(result.stdout)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifacts", type=Path, required=True)
    parser.add_argument("--qualified-project", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    root = args.qualified_project.resolve()
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip() == PRODUCT,
            "Qualified product checkout differs from the evaluator")
    require(subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=root, text=True).strip() == TREE,
            "Qualified product tree differs from the evaluator")
    spec = importlib.util.spec_from_file_location("qualified_publisher", root / "presentation/atlas_006/publish_evaluator.py")
    original = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(original)
    one, read, digest, qualify = original.one, original.read, original.digest, original.qualify
    prepared = one(args.artifacts.glob("ES006-Publication-" + PRODUCT), "prepared publication artifact")
    delivery = read(prepared / "ES006_DELIVERY.json")
    require(delivery.get("source_commit") == PRODUCT and delivery.get("source_tree") == TREE and delivery.get("tag") == TAG,
            "Prepared release metadata belongs to a different product")

    # The overall original run failed only in publication. Its three product
    # qualification jobs must individually be successful on the product SHA.
    run = api(f"actions/runs/{RUN}")
    require(run["head_sha"] == PRODUCT, "Qualification workflow belongs to another source")
    actual_jobs = {j["id"]: j for j in api(f"actions/runs/{RUN}/jobs?filter=all&per_page=100")["jobs"]}
    for job_id, name in JOBS.items():
        row = actual_jobs.get(job_id, {})
        require(row.get("name") == name and row.get("status") == "completed" and row.get("conclusion") == "success",
                "Required native/rendered job did not succeed: " + name)
    for artifact_id, expected_hash in ARTIFACTS.items():
        row = api(f"actions/artifacts/{artifact_id}")
        require(not row.get("expired") and row.get("digest") == "sha256:" + expected_hash,
                "Qualification/preparation artifact identity changed")
        require(row.get("workflow_run", {}).get("head_sha") == PRODUCT, "Artifact is not tied to the qualified product")

    # Reuse the immutable product's gate validator, then re-hash the already
    # built native ZIPs and compare their actual packed metadata. No rebuilding.
    for platform, expected_hash in PACKAGE_HASHES.items():
        folder = one(args.artifacts.glob(f"ES-006-{platform}-{PRODUCT}"), platform + " artifact")
        qualification = read(one((p for p in folder.rglob("qualification.json") if p.parent.name == "es006-native"), "native qualification"))
        qualify(qualification, PRODUCT, TREE, original.NATIVE_REQUIRED)
        require(len(qualification["tests"]) == 24, "Native qualification group count changed")
        fresh = read(one(folder.rglob("fresh-extraction.json"), "fresh extraction"))
        retained_path = one(folder.rglob("retention.json"), "metadata retention")
        retention = read(retained_path)
        identity = read(retained_path.parent / "BUILD_IDENTITY.json")
        for value in (fresh, retention, identity):
            require(value.get("source_commit") == PRODUCT and value.get("source_tree") == TREE,
                    "Native package/extraction/retention source mismatch")
        require(fresh.get("status") == "PASS" and retention.get("status") == "PASS" and fresh.get("platform") == platform
                and fresh.get("engine_error_count") == 0 and fresh.get("scene_probe_ran"), "Fresh native launcher did not qualify")
        archive = one(folder.rglob(f"ENTROPY-STATION-Environmental006-{platform}-{PRODUCT[:12]}.zip"), "evaluator ZIP")
        require(digest(archive) == expected_hash == fresh.get("archive_sha256") == archive.with_suffix(".zip.sha256").read_text().split()[0],
                "Native evaluator ZIP bytes changed")
        with zipfile.ZipFile(archive) as packed:
            prefix = one((Path(n).parent for n in packed.namelist() if n.count("/") == 1 and n.endswith("/BUILD_IDENTITY.json")), "packed identity root").as_posix()
            launcher = "000PLAY.bat" if platform == "Windows-x64" else "000PLAY.sh"
            require(prefix + "/" + launcher in packed.namelist(), "Advertised launcher missing")
            for name in ("BUILD_IDENTITY.json", "QUALIFICATION.json", "MANIFEST.json", "PORTABLE_SMOKE.json"):
                require(packed.read(prefix + "/" + name) == (retained_path.parent / name).read_bytes(), "Packed metadata mismatch: " + name)
        package = one((x for x in delivery["packages"] if x["platform"] == platform), "delivery package")
        require(package["sha256"] == expected_hash and package["bytes"] == archive.stat().st_size and package["native_groups"] == 24,
                "Prepared release differs from qualified ZIP")
    rendered_folder = one(args.artifacts.glob("ES-006-Rendered-Software-" + PRODUCT), "rendered artifact")
    rendered = read(one((p for p in rendered_folder.rglob("qualification.json") if p.parent.name == "es006-rendered"), "rendered qualification"))
    qualify(rendered, PRODUCT, TREE, original.RENDER_REQUIRED)
    require(len(rendered["tests"]) == delivery["rendered_groups"] == 34, "Rendered qualification group count changed")
    for source, name in ((root / "presentation/atlas_006/OWNER_GUIDE.md", "START_HERE.md"), (root / "docs/006/INTEGRATION-007.md", "INTEGRATION_007.md")):
        require(source.read_bytes() == (prepared / name).read_bytes(), "Prepared owner/integration guide differs from the product")

    expected = {}
    for line in (prepared / "SHA256SUMS").read_text().splitlines():
        sha, name = line.split("  ", 1)
        require(len(sha) == 64 and name not in expected and "/" not in name, "Invalid prepared checksum list")
        expected[name] = sha
        if (prepared / name).is_file():
            require(digest(prepared / name) == sha, "Prepared metadata checksum mismatch: " + name)
    expected["SHA256SUMS"] = digest(prepared / "SHA256SUMS")
    require(len(expected) == 9 and expected.get(delivery["evidence"]["archive"]) == delivery["evidence"]["sha256"],
            "Prepared evidence identity/asset count differs")

    # Public tag lookup cannot discover the unpublished draft. List releases,
    # select exactly this tag and target, then address its immutable release ID.
    matches = []
    for page in range(1, 11):
        rows = api(f"releases?per_page=100&page={page}")
        matches.extend(row for row in rows if row["tag_name"] == TAG)
        if len(rows) < 100:
            break
    release = one(matches, "existing prepared release")
    require(release.get("target_commitish") == PRODUCT and release.get("prerelease")
            and PRODUCT in release.get("body", "") and TREE in release.get("body", ""),
            "Existing release target/disposition does not match the qualified candidate")
    assets = {a["name"]: a for a in release["assets"]}
    require(set(assets) == set(expected), "Existing draft asset set differs; nothing will be overwritten")
    verified = []
    for name, expected_sha in expected.items():
        remote = assets[name]
        remote_digest = remote.get("digest")
        if remote_digest is None:
            temporary = args.output / ("verify-asset-" + str(remote["id"]))
            with temporary.open("wb") as output:
                subprocess.run(["gh", "api", f"repos/{REPO}/releases/assets/{remote['id']}",
                                "-H", "Accept: application/octet-stream"], stdout=output, check=True)
            remote_digest = "sha256:" + digest(temporary)
            temporary.unlink()
        require(remote_digest == "sha256:" + expected_sha, "Uploaded asset hash does not match: " + name)
        verified.append({"name": name, "bytes": remote["size"], "digest": remote_digest, "url": remote["browser_download_url"]})
    for value in delivery["packages"] + [delivery["evidence"]]:
        require(assets[value["archive"]]["size"] == value["bytes"], "Uploaded archive size differs")

    receipt = {"source_commit": PRODUCT, "source_tree": TREE, "tag": TAG, "release_id": release["id"],
               "qualified_run": RUN, "qualified_jobs": JOBS, "artifact_hashes": ARTIFACTS,
               "delivery_source_commit": os.environ.get("GITHUB_SHA"), "delivery_run": os.environ.get("GITHUB_RUN_ID"),
               "native_groups_per_os": 24, "rendered_groups": 34, "verified_assets": verified,
               "status": "VERIFIED_EXISTING_DRAFT" if release["draft"] else "VERIFIED_EXISTING_PRERELEASE", "rebuild_performed": False}
    (args.output / "RECOVERY_RECEIPT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    existing_tag = subprocess.run(["gh", "api", f"repos/{REPO}/git/ref/tags/{TAG}"],
                                  text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if existing_tag.returncode == 0:
        require(api("commits/" + TAG)["sha"] == PRODUCT, "Existing tag targets another commit; refusing publication")
    else:
        require("404" in existing_tag.stderr, "Cannot safely establish the existing tag state: " + existing_tag.stderr)
    if release["draft"]:
        release = api(f"releases/{release['id']}", method="PATCH",
                      body={"draft": False, "prerelease": True, "target_commitish": PRODUCT})
    published = api(f"releases/{release['id']}")
    require(not published["draft"] and published["prerelease"] and published["tag_name"] == TAG
            and published["target_commitish"] == PRODUCT, "Published release identity/disposition differs")
    target = None
    for attempt in range(5):
        try:
            target = api("commits/" + TAG)
            break
        except RuntimeError:
            if attempt == 4:
                raise
            time.sleep(2)
    require(target["sha"] == PRODUCT and target["commit"]["tree"]["sha"] == TREE, "Published tag is not the qualified commit/tree")
    require({a["name"] for a in published["assets"]} == set(expected), "Publication changed the asset set")
    # GitHub gives a draft temporary untagged download URLs. Refresh them from
    # the published release before producing the user-facing final receipt.
    published_assets = {a["name"]: a for a in published["assets"]}
    for row in verified:
        actual = published_assets[row["name"]]
        require(actual["size"] == row["bytes"] and (actual.get("digest") in (None, row["digest"])),
                "Published asset identity changed: " + row["name"])
        row["url"] = actual["browser_download_url"]
    receipt.update(status="PUBLISHED", url=published["html_url"], tag_target=target["sha"])
    (args.output / "PUBLISHED_RELEASE.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({"status": "PUBLISHED", "url": published["html_url"], "source_commit": PRODUCT,
                      "source_tree": TREE, "tag": TAG, "assets": len(verified), "rebuild_performed": False}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
