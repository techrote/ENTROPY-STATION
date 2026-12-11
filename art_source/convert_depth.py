#!/usr/bin/env python3
"""Preserve Blender PNG16 depth precision in Godot with single-channel float EXR.

The PNG remains an immutable source; its integer samples are divided by 65535 and
stored as IEEE float32, without a transfer curve, colour transform or resampling.
The small scanline EXR writer uses lossless ZIP compression (16 rows per block).
No Blender, OpenEXR Python wheel or image-editing dependency is required.

Format reference: https://openexr.com/en/latest/OpenEXRFileLayout.html
The ZIP byte shuffle/predictor follows the published OpenEXR format, with an
independently implemented encoder qualified against Godot's EXR decoder.
"""
from __future__ import annotations

import argparse
from array import array
import hashlib
import json
from pathlib import Path
import struct
import sys
import time
import zlib

MAX_BYTES = 128 * 1024 * 1024
MAX_DIMENSION = 8192
SCRIPT = Path(__file__).resolve()


def digest(path):
    result = hashlib.sha256()
    with Path(path).open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def read_png16(path):
    """Read bounded, noninterlaced 16-bit grayscale or equal-RGB PNG samples."""
    if path.stat().st_size > MAX_BYTES:
        raise ValueError("PNG exceeds 128 MiB")
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    offset = 8
    compressed = bytearray()
    config = None
    ended = False
    while offset + 12 <= len(data):
        length = struct.unpack_from(">I", data, offset)[0]
        kind = data[offset + 4:offset + 8]
        end = offset + 12 + length
        if end > len(data):
            raise ValueError("truncated PNG chunk")
        payload = data[offset + 8:offset + 8 + length]
        crc = struct.unpack_from(">I", data, offset + 8 + length)[0]
        if zlib.crc32(kind + payload) & 0xffffffff != crc:
            raise ValueError("PNG chunk CRC mismatch")
        if kind == b"IHDR":
            if config is not None or length != 13:
                raise ValueError("invalid duplicate PNG header")
            config = struct.unpack(">IIBBBBB", payload)
        elif kind == b"IDAT":
            compressed.extend(payload)
        elif kind == b"IEND":
            ended = True
            break
        offset = end
    if not config or not ended:
        raise ValueError("incomplete PNG")
    width, height, bits, colour, compression, filtering, interlace = config
    if not 1 <= width <= MAX_DIMENSION or not 1 <= height <= MAX_DIMENSION:
        raise ValueError("PNG dimensions outside 1..8192")
    if bits != 16 or colour not in (0, 2) or compression or filtering or interlace:
        raise ValueError("requires noninterlaced 16-bit grayscale or RGB PNG")
    channels = 1 if colour == 0 else 3
    bpp = channels * 2
    stride = width * bpp
    expected = height * (stride + 1)
    if expected > MAX_BYTES:
        raise ValueError("decoded PNG exceeds 128 MiB")
    stream = zlib.decompressobj()
    decoded = stream.decompress(compressed, expected + 1)
    if len(decoded) != expected or stream.unconsumed_tail or not stream.eof:
        raise ValueError("PNG compressed payload has an invalid decoded length")
    result = array("H")
    previous = bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        method = decoded[start]
        row = bytearray(decoded[start + 1:start + 1 + stride])
        if method == 1:
            for x in range(bpp, stride):
                row[x] = (row[x] + row[x - bpp]) & 255
        elif method == 2:
            for x in range(stride):
                row[x] = (row[x] + previous[x]) & 255
        elif method == 3:
            for x in range(stride):
                left = row[x - bpp] if x >= bpp else 0
                row[x] = (row[x] + ((left + previous[x]) >> 1)) & 255
        elif method == 4:
            for x in range(stride):
                a = row[x - bpp] if x >= bpp else 0
                b = previous[x]
                c = previous[x - bpp] if x >= bpp else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                predictor = a if pa <= pb and pa <= pc else b if pb <= pc else c
                row[x] = (row[x] + predictor) & 255
        elif method != 0:
            raise ValueError("unsupported PNG filter")
        values = array("H")
        values.frombytes(row)
        if sys.byteorder == "little":
            values.byteswap()
        if channels == 3:
            if values[0::3] != values[1::3] or values[0::3] != values[2::3]:
                raise ValueError("RGB depth channels disagree; refusing implicit colour conversion")
            result.extend(values[0::3])
        else:
            result.extend(values)
        previous = row
    return width, height, result


def _attribute(name, kind, payload):
    return name.encode("ascii") + b"\0" + kind.encode("ascii") + b"\0" + struct.pack("<I", len(payload)) + payload


def _zip_block(raw):
    # Even bytes followed by odd bytes, then one-byte first differences.
    shuffled = raw[0::2] + raw[1::2]
    predicted = bytearray(len(shuffled))
    predicted[0] = shuffled[0]
    for i in range(1, len(shuffled)):
        predicted[i] = (shuffled[i] - shuffled[i - 1] + 128) & 255
    compressed = zlib.compress(predicted, 6)
    return compressed if len(compressed) < len(raw) else raw


def write_exr(path, width, height, samples):
    if len(samples) != width * height:
        raise ValueError("sample count differs from dimensions")
    channels = b"R\0" + struct.pack("<iB3xii", 2, 1, 1, 1) + b"\0"
    box = struct.pack("<iiii", 0, 0, width - 1, height - 1)
    header = (struct.pack("<II", 20000630, 2)
              + _attribute("channels", "chlist", channels)
              + _attribute("compression", "compression", b"\x03")
              + _attribute("dataWindow", "box2i", box)
              + _attribute("displayWindow", "box2i", box)
              + _attribute("lineOrder", "lineOrder", b"\0")
              + _attribute("pixelAspectRatio", "float", struct.pack("<f", 1))
              + _attribute("screenWindowCenter", "v2f", struct.pack("<ff", 0, 0))
              + _attribute("screenWindowWidth", "float", struct.pack("<f", 1))
              + _attribute("comments", "string", b"ES calibrated linear depth; R=float32(PNG16/65535); no colour transform")
              + b"\0")
    blocks = []
    for y in range(0, height, 16):
        stop = min(y + 16, height) * width
        values = array("f", (value / 65535.0 for value in samples[y * width:stop]))
        if sys.byteorder != "little":
            values.byteswap()
        encoded = _zip_block(values.tobytes())
        blocks.append(struct.pack("<ii", y, len(encoded)) + encoded)
    offset = len(header) + len(blocks) * 8
    offsets = []
    for block in blocks:
        offsets.append(struct.pack("<Q", offset))
        offset += len(block)
    path.write_bytes(header + b"".join(offsets) + b"".join(blocks))


def convert_png(source, destination):
    width, height, samples = read_png16(source)
    pending = destination.with_suffix(destination.suffix + ".pending")
    if pending.is_symlink() or destination.is_symlink():
        raise ValueError("refusing symlink output")
    write_exr(pending, width, height, samples)
    pending.replace(destination)
    coordinates = sorted({(0, 0), (width // 2, height // 2), (width - 1, height - 1),
                          (width // 3, height // 3), (2 * width // 3, 2 * height // 3)})
    return {"source": source.name, "source_sha256": digest(source),
            "destination": destination.name, "destination_sha256": digest(destination),
            "source_bytes": source.stat().st_size, "destination_bytes": destination.stat().st_size,
            "dimensions_px": [width, height], "channel": "R", "pixel_type": "FLOAT",
            "samples": [{"pixel": [x, y], "uint16": samples[y * width + x],
                         "linear_value": samples[y * width + x] / 65535.0} for x, y in coordinates]}


def convert_pack(path, project):
    root = project.resolve()
    manifest = json.loads(path.read_text())
    records = []
    for layer in manifest["layers"]:
        resource = layer.get("maps", {}).get("depth")
        if resource is None:
            continue
        if not isinstance(resource, str) or not resource.startswith("res://"):
            raise ValueError("depth path must be res://")
        tail = resource[6:]
        if any(p.startswith(".") or not p for p in tail.split("/")) or any(c in tail for c in "\\%?#:"):
            raise ValueError("unsafe depth path")
        source = (root / tail).resolve()
        if not source.is_relative_to(root):
            raise ValueError("depth path escapes project")
        if source.suffix.lower() == ".exr":
            source = source.with_suffix(".png")
        if source.suffix.lower() != ".png":
            raise ValueError("conversion accepts PNG16 source only")
        target = source.with_suffix(".exr")
        report = convert_png(source, target)
        report["layer_id"] = layer["id"]
        records.append(report)
        layer["maps"]["depth"] = "res://" + target.relative_to(root).as_posix()
        layer.setdefault("map_color_spaces", {})["depth"] = "linear"
    manifest.setdefault("provenance", {})["depth_conversion"] = {
        "tool": "res://art_source/convert_depth.py", "tool_sha256": digest(SCRIPT),
        "method": "PNG16 integer / 65535 to float32 R, lossless ZIP OpenEXR; no colour transform",
        "source_png_retained": True, "source_quantization": "declared metre range / 65535",
        "runtime_requirement": "Uncompressed float import; verify Image FORMAT_RF and numeric values",
        "files": records}
    path.write_text(json.dumps(manifest, indent=2) + "\n")
    target = path.parent
    entries = [{"path": file.name, "bytes": file.stat().st_size, "sha256": digest(file)}
               for file in sorted(target.iterdir())
               if file.is_file() and file.name != "asset_index.json" and not file.name.endswith((".import", ".pending"))]
    index_path = target / "asset_index.json"
    index = json.loads(index_path.read_text()) if index_path.is_file() else {"schema_version": 1, "environment_id": manifest["environment_id"]}
    index.update(files=entries, total_bytes=sum(entry["bytes"] for entry in entries))
    index_path.write_text(json.dumps(index, indent=2) + "\n")
    return {"environment_id": manifest["environment_id"], "converted": len(records), "files": records}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path("."))
    parser.add_argument("--output", type=Path)
    parser.add_argument("manifests", type=Path, nargs="*")
    args = parser.parse_args()
    started = time.monotonic()
    try:
        manifests = args.manifests or sorted(args.project.glob("content/architecture/*/environment.json"))
        if not manifests:
            raise ValueError("no environment manifests found")
        reports = [convert_pack(path, args.project) for path in manifests]
        result = {"ok": True, "seconds": round(time.monotonic() - started, 3), "packs": reports}
    except (OSError, ValueError, KeyError, zlib.error) as error:
        result = {"ok": False, "errors": [str(error)]}
    serialized = json.dumps(result, indent=2) + "\n"
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(serialized)
    print(serialized)
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
