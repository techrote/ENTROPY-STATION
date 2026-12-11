#!/usr/bin/env python3
"""Pin Godot texture import settings for every image in environment manifests.

Run this before `godot --headless --editor --import --path PROJECT`. Existing
resource UIDs, remap paths and unrelated settings survive. The preset deliberately
retains RGB camera normals, disables automatic 3D compression changes and supplies
mipmaps for minified plates. Shader sampler hints implement the declared colour
space; a filename suffix does not change data into sRGB.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys

from validate_environment import safe_asset, validate_file

BASE_OPTIONS = {
    "compress/mode": 0,                 # Lossless, not GPU block compression.
    "compress/normal_map": 2,           # Disabled: preserve all three channels.
    "compress/hdr_compression": 0,
    "compress/channel_pack": 0,
    "detect_3d/compress_to": 0,          # Disabled: no surprise re-import policy.
    "mipmaps/generate": True,
    "mipmaps/limit": -1,
    "process/premult_alpha": False,
    "process/normal_map_invert_y": False,
    "process/hdr_as_srgb": False,
    "process/hdr_clamp_exposure": False,
    "process/size_limit": 0,
    "roughness/mode": 1,                # Disabled: authored values stay authored.
    "roughness/src_normal": "",
}


def options_for(roles, suffix):
    colour = bool(set(roles) & {"albedo", "emissive"})
    data = bool(set(roles) - {"albedo", "emissive"})
    if colour and data:
        raise ValueError("one image cannot serve colour and linear-data roles")
    values = dict(BASE_OPTIONS)
    values["process/fix_alpha_border"] = colour
    if suffix.lower() == ".exr":
        # Explicit uncompressed data avoids any platform-dependent HDR compressor
        # selection. The independent engine probe qualifies retained RF values.
        values["compress/mode"] = 3
    return values


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def rewrite_params(source, options, resource_path):
    """Update only [params], retaining multiline metadata elsewhere verbatim."""
    if not source.strip():
        source = ('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n'
                  '[deps]\n\nsource_file=' + encode(resource_path) + '\n\n[params]\n')
    lines = source.splitlines()
    output = []
    in_params = False
    seen = set()
    found_params = False

    def missing():
        for key in sorted(set(options) - seen):
            output.append(key + "=" + encode(options[key]))
            seen.add(key)

    for line in lines:
        section = re.fullmatch(r"\s*\[([^\]]+)\]\s*", line)
        if section:
            if in_params:
                missing()
            in_params = section.group(1) == "params"
            found_params |= in_params
            output.append(line)
            continue
        match = re.match(r"\s*([^=]+?)\s*=", line) if in_params else None
        if match and match.group(1) in options:
            key = match.group(1)
            if key not in seen:
                output.append(key + "=" + encode(options[key]))
                seen.add(key)
        else:
            output.append(line)
    if not found_params:
        output.extend(["", "[params]"])
    missing()
    return "\n".join(output).rstrip() + "\n"


def gather(project, manifests):
    assets = {}
    for manifest_path in manifests:
        report = validate_file(manifest_path, project)
        if not report["ok"]:
            raise ValueError(str(manifest_path) + ": " + "; ".join(report["errors"]))
        manifest = json.loads(manifest_path.read_text())
        for layer in manifest["layers"]:
            assets.setdefault(layer["albedo"], set()).add("albedo")
            for role, path in layer.get("maps", {}).items():
                assets.setdefault(path, set()).add(role)
    return assets


def apply(project, manifests, check=False):
    project = Path(project).resolve()
    changes = []
    for resource_path, roles in sorted(gather(project, manifests).items()):
        image = safe_asset(project, resource_path)
        # .import must be just as contained as its source. A symlink beside an
        # otherwise safe image must not redirect the metadata write.
        lexical_metadata = project / (resource_path[6:] + ".import")
        if lexical_metadata.is_symlink():
            raise ValueError("refusing symlink texture metadata")
        metadata = safe_asset(project, resource_path + ".import")
        source = metadata.read_text() if metadata.is_file() else ""
        options = options_for(roles, image.suffix)
        updated = rewrite_params(source, options, resource_path)
        changed = updated != source
        if changed and not check:
            pending = metadata.with_suffix(metadata.suffix + ".pending")
            if pending.exists() and pending.is_symlink():
                raise ValueError("refusing symlink metadata staging path")
            pending.write_text(updated)
            pending.replace(metadata)
        changes.append({"path": resource_path, "roles": sorted(roles),
                        "changed": changed, "options": options})
    return {"ok": not check or not any(item["changed"] for item in changes),
            "mode": "check" if check else "apply", "images": len(changes),
            "changed": sum(item["changed"] for item in changes), "assets": changes,
            "next_step": "Run Godot editor --headless --import so changed metadata regenerates texture caches."}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path("."))
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--output", type=Path)
    parser.add_argument("manifests", type=Path, nargs="*")
    args = parser.parse_args()
    manifests = args.manifests or sorted(args.project.glob("content/architecture/*/environment.json"))
    try:
        if not manifests:
            raise ValueError("no environment manifests found")
        report = apply(args.project, manifests, args.check)
    except (OSError, ValueError, TypeError, KeyError) as error:
        report = {"ok": False, "errors": [str(error)]}
    serialized = json.dumps(report, indent=2) + "\n"
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(serialized)
    print(serialized)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
