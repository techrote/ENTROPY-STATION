"""Verify source content independently of Git's cached worktree stat flags.

Windows Godot imports can leave status reporting modified .import paths despite
byte-identical files and an empty diff. This gate verifies every tracked path,
its canonical working content and the complete staged index against HEAD.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

def git(root, arguments, *, data=None):
    return subprocess.check_output(["git", *arguments], cwd=root, input=data,
                                   timeout=120)

def head_entries(root, commit):
    result = {}
    for record in git(root, ["ls-tree", "-rz", commit]).split(b"\0"):
        if not record:
            continue
        prefix, encoded = record.split(b"\t", 1)
        mode, kind, digest = prefix.decode("ascii").split()
        name = encoded.decode("utf-8")
        if any(ord(char) < 32 for char in name):
            raise RuntimeError("Source path requires explicit control-character review")
        result[name] = (mode, kind, digest)
    return result

def snapshot_source(root):
    root = Path(root).resolve()
    started = time.monotonic()
    commit = git(root, ["rev-parse", "--verify", "HEAD"]).decode().strip()
    tree = git(root, ["rev-parse", "HEAD^{tree}"]).decode().strip()
    expected = head_entries(root, commit)
    if len(expected) > 25000:
        raise RuntimeError("Source file count exceeds the reviewed verification bound")
    index = {}
    unmerged = []
    for record in git(root, ["ls-files", "--stage", "-z"]).split(b"\0"):
        if not record:
            continue
        prefix, encoded = record.split(b"\t", 1)
        mode, digest, stage = prefix.decode("ascii").split()
        name = encoded.decode("utf-8")
        if stage != "0":
            unmerged.append(name)
        index[name] = (mode, "blob", digest)
    mismatches = []
    paths = []
    checked_bytes = 0
    for name, (mode, kind, digest) in sorted(expected.items()):
        path = root / name
        if kind != "blob" or mode not in ("100644", "100755"):
            mismatches.append({"path": name, "reason": "unreviewed Git object mode/type"})
        elif path.is_symlink() or not path.is_file():
            mismatches.append({"path": name, "reason": "missing, non-file or symlink working path"})
        else:
            paths.append(name)
            checked_bytes += path.stat().st_size
    # --stdin-paths reads actual files, bypassing index stat, assume-unchanged and
    # fsmonitor shortcuts. Git's declared text filters normalize only canonical
    # repository content; the committed .gitattributes is checked in the same set.
    payload = "".join(json.dumps(name, ensure_ascii=False) + "\n" for name in paths).encode("utf-8")
    hashes = git(root, ["hash-object", "--stdin-paths"], data=payload).decode("ascii").splitlines() if paths else []
    if len(hashes) != len(paths):
        raise RuntimeError("Git did not return one working-content hash per tracked path")
    inventory = hashlib.sha256()
    for name, observed in zip(paths, hashes):
        wanted = expected[name][2]
        inventory.update((name + "\0" + observed + "\n").encode("utf-8"))
        if observed != wanted:
            mismatches.append({"path": name, "reason": "working content differs from HEAD",
                               "expected_git_blob": wanted, "observed_canonical_git_blob": observed})
    index_changes = sorted(name for name in set(index) | set(expected)
                           if index.get(name) != expected.get(name))
    final_commit = git(root, ["rev-parse", "HEAD"]).decode().strip()
    final_tree = git(root, ["rev-parse", "HEAD^{tree}"]).decode().strip()
    raw_status = git(root, ["status", "--porcelain", "--untracked-files=no"]).decode("utf-8")
    clean = not mismatches and not index_changes and not unmerged and commit == final_commit and tree == final_tree
    return {"schema_version": 1, "source_commit": commit, "source_tree": tree,
            "canonical_source_clean": clean, "tracked_files": len(expected),
            "hashed_working_files": len(paths), "checked_working_bytes": checked_bytes,
            "canonical_inventory_sha256": inventory.hexdigest(),
            "working_content_mismatches": mismatches, "index_changes": index_changes,
            "unmerged_paths": sorted(set(unmerged)), "identity_stable": commit == final_commit and tree == final_tree,
            "raw_git_status": raw_status, "raw_status_is_content_authority": False,
            "verification": "Every tracked working path is hashed using repository text attributes; full index entries match HEAD. No cached stat flag can hide or invent a content change.",
            "elapsed_s": round(time.monotonic() - started, 4)}

def require_clean(snapshot):
    if not snapshot.get("canonical_source_clean"):
        raise RuntimeError("Source content/index identity is not clean: " + json.dumps({
            "working_content_mismatches": snapshot.get("working_content_mismatches"),
            "index_changes": snapshot.get("index_changes"),
            "unmerged_paths": snapshot.get("unmerged_paths"),
            "identity_stable": snapshot.get("identity_stable")}, ensure_ascii=False))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = snapshot_source(args.project)
    serialized = json.dumps(result, indent=2) + "\n"
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(serialized, encoding="utf-8")
    print(serialized)
    return 0 if result["canonical_source_clean"] else 1

if __name__ == "__main__":
    raise SystemExit(main())
