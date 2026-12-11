"""Reassemble immutable evidence transport parts, validating all original bytes."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("index", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    record = json.loads(args.index.read_text(encoding="utf-8"))
    if record.get("schema_version") != 1 or record.get("format") != "ordered_byte_concatenation":
        raise ValueError("Unknown evidence transport format")
    if args.output.exists():
        raise ValueError("Choose an absent output; existing evidence is never overwritten")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    digest = hashlib.sha256()
    total = 0
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=args.output.parent, delete=False) as target:
            temporary = Path(target.name)
            for row in record["parts"]:
                if Path(row["path"]).name != row["path"] or row["path"] in ("", ".", ".."):
                    raise ValueError("Invalid part name")
                data = (args.index.parent / row["path"]).read_bytes()
                if len(data) != row["bytes"] or hashlib.sha256(data).hexdigest() != row["sha256"]:
                    raise ValueError("Evidence part differs: " + row["path"])
                target.write(data)
                digest.update(data)
                total += len(data)
        if total != record["bytes"] or digest.hexdigest() != record["sha256"]:
            raise ValueError("Complete original evidence identity mismatch")
        os.replace(temporary, args.output)
        print(json.dumps({"status": "EXACT_ORIGINAL_BYTES", "path": str(args.output),
                          "bytes": total, "sha256": digest.hexdigest()}))
    finally:
        if temporary is not None and temporary.exists():
            temporary.unlink()


if __name__ == "__main__":
    main()
