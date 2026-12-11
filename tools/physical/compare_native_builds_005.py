"""Authenticate two native CI artifacts and compare their actual library bytes.

No file is normalized or replaced. A Windows metadata-only result requires every
differing byte to fall inside a parsed COFF/debug timestamp or CodeView GUID.
This compares reproducibility; it supplies no physical qualification.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import zipfile


def digest(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def pe_layout(value: bytes) -> dict:
    pe = struct.unpack_from("<I", value, 0x3C)[0]
    if value[pe:pe + 4] != b"PE\0\0":
        raise ValueError("Native Windows library is not a PE image")
    machine, count, timestamp, _, _, optional_size, _ = struct.unpack_from("<HHIIIHH", value, pe + 4)
    result = {"machine": machine, "timestamp": timestamp, "sections": [], "metadata_ranges": [
        {"kind": "coff_timestamp", "start": pe + 8, "end": pe + 12}
    ], "debug": []}
    for index in range(count):
        offset = pe + 24 + optional_size + 40 * index
        name = value[offset:offset + 8].rstrip(b"\0").decode("ascii")
        _, rva, size, position = struct.unpack_from("<IIII", value, offset + 8)
        if position + size > len(value):
            raise ValueError("PE section exceeds actual library bytes")
        result["sections"].append({"name": name, "rva": rva, "size": size, "offset": position,
                                   "sha256": digest(value[position:position + size])})
    magic = struct.unpack_from("<H", value, pe + 24)[0]
    if magic not in (0x10B, 0x20B):
        raise ValueError("Unsupported PE optional header")
    directory = pe + 24 + (112 if magic == 0x20B else 96)
    debug_rva, debug_size = struct.unpack_from("<II", value, directory + 8 * 6)
    sections = [section for section in result["sections"]
                if section["rva"] <= debug_rva < section["rva"] + section["size"]]
    if len(sections) != 1 or debug_size % 28:
        raise ValueError("Ambiguous or malformed PE debug directory")
    position = sections[0]["offset"] + debug_rva - sections[0]["rva"]
    for index in range(debug_size // 28):
        offset = position + 28 * index
        _, stamp, _, _, kind, size, _, pointer = struct.unpack_from("<IIHHIIII", value, offset)
        data = value[pointer:pointer + size]
        if len(data) != size:
            raise ValueError("PE debug payload exceeds actual library bytes")
        result["metadata_ranges"].append({"kind": "debug_timestamp", "start": offset + 4, "end": offset + 8})
        entry = {"kind": kind, "timestamp": stamp, "bytes": size, "sha256": digest(data)}
        if kind == 2 and data.startswith(b"RSDS"):
            if size < 24:
                raise ValueError("Truncated CodeView RSDS payload")
            result["metadata_ranges"].append({"kind": "codeview_guid", "start": pointer + 4, "end": pointer + 20})
            entry.update(guid_bytes=data[4:20].hex(), age=struct.unpack_from("<I", data, 20)[0],
                         path=data[24:].rstrip(b"\0").decode("utf-8", errors="replace"))
        result["debug"].append(entry)
    return result


def artifact(path: Path, expected: str) -> tuple[zipfile.ZipFile, dict, dict]:
    actual = digest(path.read_bytes())
    if actual != expected:
        raise ValueError("Artifact SHA-256 mismatch: " + str(path))
    archive = zipfile.ZipFile(path)
    value = archive.read("native/native-candidate.json")
    manifest = json.loads(value)
    receipt = {"file": path.name, "sha256": actual, "bytes": path.stat().st_size,
               "native_manifest_sha256": digest(value), "candidate_id": manifest["candidate_id"],
               "engine": manifest["engine_version"], "platform": manifest["platform"]}
    return archive, manifest, receipt


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--first", type=Path, required=True)
    parser.add_argument("--second", type=Path, required=True)
    parser.add_argument("--first-sha256", required=True)
    parser.add_argument("--second-sha256", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise ValueError("Comparison requires a fresh output file")
    first, a, ar = artifact(args.first, args.first_sha256)
    second, b, br = artifact(args.second, args.second_sha256)
    for field in ("candidate_id", "engine_version", "runtime_version", "platform"):
        if a[field] != b[field]:
            raise ValueError("This repeat-build comparison requires matching " + field)
    a_files = {(row["dimension"], row["role"]): row for row in a["files"]}
    b_files = {(row["dimension"], row["role"]): row for row in b["files"]}
    expected = {(dim, role) for dim in ("2d", "3d") for role in ("editor", "runtime")}
    if set(a_files) != expected or set(b_files) != expected or len(a["files"]) != 4 or len(b["files"]) != 4:
        raise ValueError("Expected exactly both dimensions and both library roles")
    report = {"schema_version": 1, "status": "BUILD_COMPARISON_COMPLETE", "first": ar, "second": br,
              "native_files_modified": False, "physical_qualification": False, "rows": []}
    for key in sorted(expected):
        left, right = a_files[key], b_files[key]
        x, y = first.read("native/" + left["path"]), second.read("native/" + right["path"])
        for data, record in ((x, left), (y, right)):
            if digest(data) != record["sha256"] or len(data) != record["bytes"]:
                raise ValueError("Library bytes disagree with their authenticated manifest")
        row = {"dimension": key[0], "role": key[1], "first": left, "second": right,
               "complete_binary_equal": x == y, "outcome": "IDENTICAL" if x == y else "DIFFERENT"}
        if a["platform"] == "windows" and x != y:
            px, py = pe_layout(x), pe_layout(y)
            differences = [i for i, (u, v) in enumerate(zip(x, y)) if u != v]
            ranges = px["metadata_ranges"]
            metadata_only = (len(x) == len(y) and ranges == py["metadata_ranges"] and
                             all(any(r["start"] <= i < r["end"] for r in ranges) for i in differences))
            row.update(first_pe=px, second_pe=py, differing_byte_offsets=differences,
                       metadata_only=metadata_only)
            if metadata_only:
                row["outcome"] = "ONLY_COFF_DEBUG_TIMESTAMPS_AND_CODEVIEW_GUID"
        report["rows"].append(row)
    report["all_complete_binaries_equal"] = all(row["complete_binary_equal"] for row in report["rows"])
    report["all_differences_accounted_for"] = all(row["outcome"] != "DIFFERENT" for row in report["rows"])
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"report": str(args.output), "all_complete_binaries_equal": report["all_complete_binaries_equal"],
                      "all_differences_accounted_for": report["all_differences_accounted_for"],
                      "outcomes": [row["outcome"] for row in report["rows"]]}))
    return 0 if report["all_differences_accounted_for"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
