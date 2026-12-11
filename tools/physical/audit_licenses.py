"""Authenticate upstream crate sources and build evaluator redistribution notices.

Build only in an installed disposable stage. Native bytes are not modified.
The complete authenticated crate archives accompany extracted original notices,
so MPL-covered source and any source-level copyright notices remain available.
Unknown licence policies, missing mandatory notices or checksum errors fail closed.
"""
from __future__ import annotations
import argparse
import concurrent.futures
import datetime as dt
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import tarfile
import tempfile
import time
import tomllib
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
SOURCE_LOCK = ROOT / "addons/rapier/license-sources.lock.json"
NOTICE_NAME = re.compile(r"(?i)^(licen[cs]e|copying|notice|copyright|authors)([-_.].*)?$")
NOTICE_DIR = re.compile(r"(?i)^(licen[cs]es?|notices?|legal)$")
PERMISSIVE_NOTICE_REQUIRED = {"MIT", "MIT-0", "BSD-2-Clause", "BSD-3-Clause", "ISC",
                              "Zlib", "0BSD", "BSL-1.0", "Unicode-3.0", "Unicode-DFS-2016"}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + b"\0" + data).hexdigest()


def download(url, cache, expected_sha256=None, expected_git_blob=None, optional=False):
    """Every required immutable source has a pinned crate checksum or Git blob."""
    cache = Path(cache)
    cache.mkdir(parents=True, exist_ok=True)
    key = expected_sha256 or expected_git_blob or hashlib.sha256(url.encode()).hexdigest()
    target = cache / key
    def validate(data):
        if expected_sha256 and digest(data) != expected_sha256:
            raise RuntimeError("SHA256 mismatch: " + url)
        if expected_git_blob and git_blob(data) != expected_git_blob:
            raise RuntimeError("Git blob mismatch: " + url)
        return data
    if target.is_file():
        return validate(target.read_bytes())
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "EntropyStation-PhysicalNoticeAudit/1"})
            with urllib.request.urlopen(request, timeout=45) as response:
                data = response.read(96 * 1024 * 1024 + 1)
            if len(data) > 96 * 1024 * 1024:
                raise RuntimeError("Unexpectedly large source asset: " + url)
            validate(data)
            temporary = target.with_name(target.name + "." + str(os.getpid()) + "." + str(time.time_ns()))
            temporary.write_bytes(data)
            temporary.replace(target)
            return data
        except urllib.error.HTTPError as error:
            if optional and error.code == 404:
                return None
            if attempt == 2:
                raise
        except (urllib.error.URLError, OSError):
            if attempt == 2:
                raise
        time.sleep(attempt + 1)
    raise RuntimeError("Source acquisition failed: " + url)


def safe_relative(name):
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or "\\" in name or ":" in name:
        raise RuntimeError("Unsafe archive path: " + name)
    return path


def write_bytes(root, relative, content):
    relative = safe_relative(str(relative))
    target = root.joinpath(*relative.parts)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(content)
    return str(relative)


def source_url(repository, commit, path):
    return f"https://raw.githubusercontent.com/{repository}/{commit}/{path}"


def original_notice(name):
    path = PurePosixPath(name)
    return bool(NOTICE_NAME.match(path.name) or any(NOTICE_DIR.match(part) for part in path.parts[:-1]))


def mapped_repository_notices(package, declaration, vcs, mapping, cache, staging):
    """Recover a missing repository declaration without accepting unpinned notices."""
    prefix = package["name"] + "-" + package["version"]
    if package.get("checksum") != mapping["archive_sha256"]:
        raise RuntimeError("Repository mapping crate checksum mismatch: " + prefix)
    if declaration.get("license") != mapping["license_expression"]:
        raise RuntimeError("Repository mapping licence mismatch: " + prefix)
    inner = str(vcs.get("path_in_vcs", "")).strip("/")
    if inner != mapping["path_in_vcs"]:
        raise RuntimeError("Repository mapping VCS path mismatch: " + prefix)
    commit = str(vcs.get("git", {}).get("sha1", ""))
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise RuntimeError("Repository mapping requires authenticated crate VCS commit: " + prefix)
    repository = mapping["repository"]
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repository):
        raise RuntimeError("Invalid pinned repository mapping: " + prefix)

    def acquire(entry):
        relative = safe_relative(entry["path"]).as_posix()
        link = source_url(repository, commit, relative)
        content = download(link, cache, expected_git_blob=entry["git_blob_sha1"])
        if len(content) != entry["bytes"]:
            raise RuntimeError("Mapped upstream source length mismatch: " + link)
        return relative, link, content

    relative, link, content = acquire(mapping["package_manifest"])
    upstream = tomllib.loads(content.decode("utf-8")).get("package", {})
    for key in ("name", "version", "license"):
        if upstream.get(key) != declaration.get(key):
            raise RuntimeError("Mapped source manifest differs from crate: " + prefix + " " + key)
    manifest_path = write_bytes(staging, f"provenance/{prefix}/{relative}", content)
    proof = {
        "repository": repository, "commit_from_authenticated_crate": commit,
        "path_in_vcs": inner, "manifest_url": link, "manifest_path": manifest_path,
        "manifest_sha256": digest(content), "manifest_git_blob_sha1": git_blob(content),
        "release_metadata_witness_commit": mapping["release_metadata_witness_commit"],
    }
    notices = []
    for entry in mapping["notices"]:
        relative, link, content = acquire(entry)
        if not original_notice(relative):
            raise RuntimeError("Mapped source is not an original notice: " + relative)
        path = write_bytes(staging, f"original-notices/{prefix}/upstream/{relative}", content)
        notices.append({
            "path": path, "sha256": digest(content),
            "origin": "pinned_repository_mapping_at_authenticated_crate_vcs",
            "url": link, "commit": commit, "git_blob_sha1_observed": git_blob(content),
        })
    if not notices:
        raise RuntimeError("Pinned repository mapping has no original notices: " + prefix)
    return notices, proof


def inspect_crate(package, source_lock, cache, staging):
    name, version = package["name"], package["version"]
    if not re.fullmatch(r"[A-Za-z0-9_.+-]+", name) or not re.fullmatch(r"[A-Za-z0-9_.+-]+", version):
        raise RuntimeError("Unexpected package identity")
    expected = package.get("checksum", "")
    if not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise RuntimeError("Missing authenticated crate checksum: " + name)
    prefix = f"{name}-{version}"
    url = f"https://static.crates.io/crates/{name}/{prefix}.crate"
    raw = download(url, cache, expected_sha256=expected)
    archive_path = write_bytes(staging, f"source-archives/{prefix}.crate", raw)
    files = {}
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        for member in archive.getmembers():
            path = safe_relative(member.name)
            if not member.isfile():
                continue
            if not path.parts or path.parts[0] != prefix:
                raise RuntimeError("Unexpected crate root: " + member.name)
            relative = PurePosixPath(*path.parts[1:]).as_posix()
            if relative in ("Cargo.toml", ".cargo_vcs_info.json") or original_notice(relative):
                if member.size > 8 * 1024 * 1024:
                    raise RuntimeError("Unexpectedly large metadata/notice: " + member.name)
                stream = archive.extractfile(member)
                files[relative] = stream.read()
    if "Cargo.toml" not in files:
        raise RuntimeError("Crate has no package metadata: " + prefix)
    metadata = tomllib.loads(files["Cargo.toml"].decode("utf-8"))
    declaration = metadata.get("package", {})
    if declaration.get("name") != name or declaration.get("version") != version:
        raise RuntimeError("Crate package metadata identity mismatch: " + prefix)
    expression = declaration.get("license", "")
    if not isinstance(expression, str) or not expression.strip():
        raise RuntimeError("Unresolved license expression: " + prefix)
    identifiers = sorted(set(re.findall(r"[A-Za-z0-9][A-Za-z0-9.+-]*", expression)) - {"AND", "OR", "WITH"})
    unsupported = sorted(set(identifiers) - set(source_lock["policy"]["allowed_identifiers"]))
    if unsupported:
        raise RuntimeError("Licence policy review required for " + prefix + ": " + ",".join(unsupported))
    vcs = json.loads(files.get(".cargo_vcs_info.json", b"{}"))
    notices = []
    for relative, content in files.items():
        if original_notice(relative):
            path = write_bytes(staging, f"original-notices/{prefix}/{relative}", content)
            notices.append({"path": path, "sha256": digest(content), "origin": "authenticated_crate",
                            "source_path": relative})
    # A few upstream archives omit the repository-root licence. Recover it from
    # the exact source commit embedded in the checksum-authenticated crate.
    repository = str(declaration.get("repository", ""))
    repo_match = re.fullmatch(r"https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?", repository)
    commit = str(vcs.get("git", {}).get("sha1", ""))
    if not notices and repo_match and re.fullmatch(r"[0-9a-f]{40}", commit):
        upstream_repo = repo_match.group(1)
        bases = [""]
        inner = str(vcs.get("path_in_vcs", "")).strip("/")
        if inner and ".." not in PurePosixPath(inner).parts:
            bases.insert(0, inner + "/")
        for base in bases:
            for filename in ["LICENSE", "LICENSE-MIT", "LICENSE-APACHE", "License.txt", "COPYING", "NOTICE"]:
                relative = base + filename
                link = source_url(upstream_repo, commit, relative)
                content = download(link, cache, optional=True)
                if content is None:
                    continue
                path = write_bytes(staging, f"original-notices/{prefix}/upstream/{relative}", content)
                notices.append({"path": path, "sha256": digest(content), "origin": "upstream_crate_vcs_commit",
                                "url": link, "commit": commit, "git_blob_sha1_observed": git_blob(content)})
    mapping_proof = None
    mapping = source_lock.get("repository_mappings", {}).get(prefix)
    if not notices and mapping:
        notices, mapping_proof = mapped_repository_notices(package, declaration, vcs, mapping, cache, staging)
    if not notices and set(identifiers) & PERMISSIVE_NOTICE_REQUIRED:
        raise RuntimeError("Original permissive copyright/licence notice missing: " + prefix)
    for identifier in identifiers:
        if identifier not in source_lock["spdx"]["files"]:
            raise RuntimeError("Unpinned standard licence text: " + identifier)
    return {
        "name": name, "version": version, "archive_url": url, "archive_sha256": digest(raw),
        "archive_bytes": len(raw), "archive_path": archive_path, "license_expression": expression,
        "license_identifiers": identifiers, "authors_as_declared": declaration.get("authors", []),
        "repository": repository, "vcs": vcs, "notices": notices,
        "repository_mapping_proof": mapping_proof,
        "standard_text_only": not bool(notices),
        "covered_source": "Complete original checksum-authenticated crate archive is included.",
    }


def verify(bundle):
    bundle = Path(bundle)
    manifest_path = bundle / "license-audit.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("status") != "PASS" or manifest.get("unresolved"):
        raise RuntimeError("Native notice audit is not complete: " + str(manifest_path))
    for relative, expected in manifest["files"].items():
        path = bundle.joinpath(*safe_relative(relative).parts)
        if not path.is_file() or file_digest(path) != expected["sha256"] or path.stat().st_size != expected["bytes"]:
            raise RuntimeError("Notice/source hash mismatch: " + relative)
    return {"status": "PASS", "manifest_sha256": file_digest(manifest_path),
            "registry_crates": manifest["registry_crates"], "file_count": len(manifest["files"]),
            "wrapper_source_commit": manifest["wrapper_source_commit"],
            "scope": manifest["scope"]}


def build(stage, cache_dir=None):
    stage = Path(stage).resolve()
    # Both the checkout and worktree .git file count. Source writes are forbidden.
    if (stage / ".git").exists() or not (stage / "project.godot").is_file() or not (stage / "override.cfg").is_file():
        raise ValueError("Notice build requires an installed disposable project stage, without .git")
    for dimension in ("2d", "3d"):
        if not (stage / "addons" / ("godot-rapier" + dimension)).is_dir():
            raise ValueError("Install both pinned extension packages before auditing notices")
    source_lock = json.loads(SOURCE_LOCK.read_text(encoding="utf-8"))
    cache = Path(cache_dir) if cache_dir else Path(tempfile.gettempdir()) / "entropy-physical-license-cache"
    parent = stage / "addons/rapier"
    parent.mkdir(parents=True, exist_ok=True)
    destination = parent / "licenses"
    if destination.is_symlink() or not destination.resolve().is_relative_to(stage):
        raise ValueError("Derived licence directory must remain within the disposable stage")
    staging = Path(tempfile.mkdtemp(prefix=".notice-audit-", dir=parent))
    unresolved = []
    upstream = source_lock["rapier"]
    acquired = {}
    for path, expected in upstream["files"].items():
        raw = download(source_url(upstream["repository"], upstream["commit"], path), cache,
                       expected_git_blob=expected["git_blob_sha1"])
        if len(raw) != expected["bytes"]:
            raise RuntimeError("Pinned upstream source length mismatch: " + path)
        acquired[path] = raw
        write_bytes(staging, "upstream/" + path, raw)
    native_candidate = None
    stage_receipt = stage / "physical-stage.json"
    if stage_receipt.is_file() and json.loads(stage_receipt.read_text(encoding="utf-8")).get("native_candidate"):
        from native_candidate import verify_native_override
        receipt = json.loads(stage_receipt.read_text(encoding="utf-8"))
        verify_native_override(stage, receipt)
        native_candidate = json.loads((stage / "native-candidate.json").read_text(encoding="utf-8"))
        build_receipt = json.loads((stage / "native-candidate-build.json").read_text(encoding="utf-8"))
        if native_candidate.get("wrapper_commit") != upstream["commit"]:
            raise RuntimeError("Candidate wrapper source is outside this notice inventory")
        if build_receipt.get("original_cargo_lock_sha256") != digest(acquired["Cargo.lock"]):
            raise RuntimeError("Candidate original dependency lock is outside this notice inventory")
    write_bytes(staging, "license-sources.lock.json", SOURCE_LOCK.read_bytes())
    packages = tomllib.loads(acquired["Cargo.lock"].decode("utf-8"))["package"]
    registry = [package for package in packages if str(package.get("source", "")).startswith("registry+")]
    if len(registry) != source_lock["expected_registry_crates"]:
        raise RuntimeError("Unexpected number of locked registry dependencies")
    if any(package.get("source") and package not in registry for package in packages):
        raise RuntimeError("Unresolved non-registry source dependency")
    inventory = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        pending = [(package, pool.submit(inspect_crate, package, source_lock, cache, staging)) for package in registry]
        for package, future in pending:
            try:
                inventory.append(future.result())
            except Exception as error:
                unresolved.append({"name": package["name"], "version": package["version"],
                                   "reason": type(error).__name__ + ": " + str(error)})
    identifiers = sorted({identifier for entry in inventory for identifier in entry["license_identifiers"]})
    for identifier in identifiers:
        expected = source_lock["spdx"]["files"][identifier]
        raw = download(source_url(source_lock["spdx"]["repository"], source_lock["spdx"]["commit"], expected["path"]),
                       cache, expected_git_blob=expected["git_blob_sha1"])
        write_bytes(staging, "standard-license-texts/" + identifier + ".txt", raw)
    inventory.sort(key=lambda entry: (entry["name"], entry["version"]))
    write_bytes(staging, "crate-inventory.json", (json.dumps(inventory, indent=2) + "\n").encode("utf-8"))
    readme = """# Evaluator native dependency sources and notices

This directory accompanies the unmodified Godot Rapier native binaries. Its
inventory conservatively includes every registry package in the pinned wrapper
Cargo.lock, including build-only and target-specific dependencies. It is not a
reproduced native binary linkage map.

The upstream wrapper MIT licence is in upstream/LICENSE. Original dependency
notices are in original-notices. Complete original .crate source archives are in
source-archives. Standard licence texts are additionally supplied in
standard-license-texts from the independently pinned SPDX data release. They do
not replace the original authors' notices or change any package licence.

For MPL-2.0 covered files, the corresponding source is available locally in the
identified crate archive. The inventory provides its original download URL and
authenticated checksum as well. Open the .crate as a gzip-compressed tar archive.
No covered dependency source was modified for this evaluator. Some upstream crate
metadata reports a dirty source Git worktree; the crate archive checksum, not a
claim of pristine Git reproduction, identifies the redistributed source.

Godot's executable and its separate bundled dependencies have their own notice
bundle supplied by the evaluator packager. Keep this complete directory beside
the evaluator. license-audit.json records every included byte hash and any
unresolved obligation. A PASS here certifies source/notice acquisition coverage,
not legal certification, owner acceptance or independent binary reproducibility.
"""
    if native_candidate is not None:
        readme = readme.replace("This directory accompanies the unmodified Godot Rapier native binaries.",
            "This directory accompanies an explicitly identified research Godot Rapier rebuild.")
        readme = readme.replace("No covered dependency source was modified for this evaluator.",
            "NATIVE-CANDIDATE.json and NATIVE-BUILD.json identify any source changes; the separately packaged native-candidate-source directory retains the matching source/patch inventory. The original archives here remain unmodified.")
    write_bytes(staging, "README.md", readme.encode("utf-8"))
    manifest = {
        "schema_version": 1, "status": "FAIL" if unresolved else "PASS",
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "wrapper_source_commit": upstream["commit"], "registry_crates": len(inventory),
        "expected_registry_crates": len(registry), "license_identifiers": identifiers,
        "scope": source_lock["policy"]["scope"], "unresolved": unresolved,
        "native_candidate": native_candidate.get("candidate_id") if native_candidate else None,
        "files": {path.relative_to(staging).as_posix(): {"sha256": file_digest(path), "bytes": path.stat().st_size}
                  for path in sorted(staging.rglob("*")) if path.is_file()},
    }
    write_bytes(staging, "license-audit.json", (json.dumps(manifest, indent=2) + "\n").encode("utf-8"))
    if destination.exists():
        shutil.rmtree(destination)
    staging.replace(destination)
    if unresolved:
        raise RuntimeError("Incomplete native notice audit; retained " + str(destination / "license-audit.json"))
    receipt = verify(destination)
    receipt["manifest_relative_path"] = "addons/rapier/licenses/license-audit.json"
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, required=True)
    parser.add_argument("--cache", type=Path)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    result = verify(args.stage / "addons/rapier/licenses") if args.verify_only else build(args.stage, args.cache)
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
