#!/usr/bin/env python3
"""Texture-boundary qualification, including actual Godot import when requested.

python3 tests/visual/foundry_data_pipeline_test.py
python3 tests/visual/foundry_data_pipeline_test.py --godot /usr/local/bin/godot --receipt /tmp/receipt.json
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art_source"))
sys.path.insert(0, str(ROOT / "addons/entropy_authoring"))
import apply_import_presets as presets
import convert_depth as depth
import validate_environment as validator


def chunk(kind, payload):
    return struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", zlib.crc32(kind + payload) & 0xffffffff)


def png16(path, width=6, rows=8, colour=2, values=None):
    samples = values or [0, 1, 32768, 32769, 65534, 65535] * rows
    channels = 3 if colour == 2 else 1
    encoded = bytearray()
    previous = bytes(width * channels * 2)
    for y in range(rows):
        raw = b"".join(struct.pack(">H", value) * channels for value in samples[y * width:(y + 1) * width])
        method = y % 5
        filtered = bytearray(len(raw))
        bpp = 2 * channels
        for x, value in enumerate(raw):
            a = raw[x - bpp] if x >= bpp else 0
            b = previous[x]
            c = previous[x - bpp] if x >= bpp else 0
            if method == 0: predict = 0
            elif method == 1: predict = a
            elif method == 2: predict = b
            elif method == 3: predict = (a + b) // 2
            else:
                p = a + b - c
                distances = [abs(p - a), abs(p - b), abs(p - c)]
                predict = [a, b, c][distances.index(min(distances))]
            filtered[x] = (value - predict) & 255
        encoded.extend(bytes([method]) + filtered)
        previous = raw
    header = struct.pack(">IIBBBBB", width, rows, 16, colour, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(encoded)) + chunk(b"IEND", b""))
    return samples


def png8(path, colour=(31, 113, 59), width=6, height=8):
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    raw = b"".join(b"\0" + bytes(colour) * width for _ in range(height))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


class DataTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name)
    def tearDown(self):
        self.tmp.cleanup()
    def test_all_five_png_filters_preserve_uint16(self):
        expected = png16(self.path / "depth.png")
        width, height, result = depth.read_png16(self.path / "depth.png")
        self.assertEqual((width, height), (6, 8))
        self.assertEqual(list(result), expected)
    def test_grayscale_uint16_also_supported(self):
        expected = png16(self.path / "depth.png", colour=0)
        self.assertEqual(list(depth.read_png16(self.path / "depth.png")[2]), expected)
    def test_crc_damage_is_rejected(self):
        png16(self.path / "depth.png")
        data = bytearray((self.path / "depth.png").read_bytes()); data[45] ^= 1
        (self.path / "depth.png").write_bytes(data)
        with self.assertRaisesRegex(ValueError, "CRC"):
            depth.read_png16(self.path / "depth.png")
    def test_byte_png_cannot_be_mislabelled_as_16bit(self):
        png8(self.path / "depth.png")
        with self.assertRaisesRegex(ValueError, "16-bit"):
            depth.read_png16(self.path / "depth.png")
    def test_exr_header_matches_source_without_alpha(self):
        png16(self.path / "depth.png")
        before = depth.digest(self.path / "depth.png")
        report = depth.convert_png(self.path / "depth.png", self.path / "depth.exr")
        self.assertEqual(validator.image_header(self.path / "depth.exr"), (6, 8, False))
        self.assertEqual(before, depth.digest(self.path / "depth.png"))
        self.assertEqual(report["source_sha256"], before)
    def test_exr_deep_or_multipart_rejected_before_decode(self):
        depth.write_exr(self.path / "x.exr", 1, 1, [32768])
        data = bytearray((self.path / "x.exr").read_bytes())
        data[5] = 0x10
        with self.assertRaisesRegex(ValueError, "multipart"):
            validator.exr_header(data)
    def test_exr_header_length_is_bounded(self):
        data = struct.pack("<II", 20000630, 2) + b"dataWindow\0box2i\0" + struct.pack("<I", 0xffffffff)
        with self.assertRaisesRegex(ValueError, "64 KiB"):
            validator.exr_header(data)
    def test_existing_import_uid_and_metadata_are_preserved(self):
        original = '[remap]\nuid="uid://abc"\nmetadata={\n"vram_texture": true\n}\n\n[params]\ncompress/mode=2\nmipmaps/generate=false\ncustom/unknown=42\n'
        updated = presets.rewrite_params(original, presets.options_for({"normal"}, ".png"), "res://normal.png")
        for text in ['uid="uid://abc"', 'metadata={\n"vram_texture": true\n}', 'custom/unknown=42', 'compress/normal_map=2', 'mipmaps/generate=true']:
            self.assertIn(text, updated)
        self.assertEqual(updated, presets.rewrite_params(updated, presets.options_for({"normal"}, ".png"), "res://normal.png"))
    def test_empty_metadata_can_be_authored_before_first_import(self):
        output = presets.rewrite_params("", presets.options_for({"depth"}, ".exr"), "res://depth.exr")
        self.assertIn('source_file="res://depth.exr"', output)
        self.assertIn('compress/mode=3', output)
        self.assertIn('process/fix_alpha_border=false', output)
    def test_one_asset_cannot_be_colour_and_linear_data(self):
        with self.assertRaises(ValueError):
            presets.options_for({"albedo", "normal"}, ".png")
    def test_colour_edge_fix_never_premultiplies(self):
        config = presets.options_for({"albedo"}, ".png")
        self.assertTrue(config["process/fix_alpha_border"])
        self.assertFalse(config["process/premult_alpha"])

    def test_import_metadata_symlink_cannot_redirect_writes(self):
        png8(self.path / "normal.png")
        (self.path / "project.godot").write_text("original project settings")
        (self.path / "normal.png.import").symlink_to(self.path / "project.godot")
        manifest = {"schema_version":1,"environment_id":"test","projection":"side","extent_m":[2,2],
                    "layers":[{"id":"layer","depth_m":0,"order":0,"albedo":"res://normal.png","alpha_mode":"opaque","parallax":1}],
                    "colliders":[],"anchors":[]}
        source = self.path / "environment.json"
        source.write_text(json.dumps(manifest))
        with self.assertRaisesRegex(ValueError, "symlink texture metadata"):
            presets.apply(self.path, [source])
        self.assertEqual((self.path / "project.godot").read_text(), "original project settings")


    def test_dangling_staging_symlink_cannot_redirect_writes(self):
        png8(self.path / "normal.png")
        victim = self.path / "must-not-be-created.txt"
        staging = self.path / "normal.png.import.pending"
        staging.symlink_to(victim)
        self.assertTrue(staging.is_symlink())
        self.assertFalse(staging.exists())
        manifest = {"schema_version":1,"environment_id":"test","projection":"side","extent_m":[2,2],
                    "layers":[{"id":"layer","depth_m":0,"order":0,"albedo":"res://normal.png","alpha_mode":"opaque","parallax":1}],
                    "colliders":[],"anchors":[]}
        descriptor = self.path / "environment.json"
        descriptor.write_text(json.dumps(manifest))
        with self.assertRaisesRegex(ValueError, "symlink metadata staging path"):
            presets.apply(self.path, [descriptor])
        self.assertFalse(victim.exists())
        self.assertFalse((self.path / "normal.png.import").exists())


ENGINE_SCRIPT = '''extends SceneTree
func _initialize():
\tvar report = {"engine":Engine.get_version_info(), "images":[]}
\tfor name in ["depth.png", "depth.exr", "normal.png"]:
\t\tvar texture = load("res://" + name)
\t\tvar img = texture.get_image()
\t\tvar samples = []
\t\tfor y in img.get_height():
\t\t\tfor x in img.get_width():
\t\t\t\tvar c = img.get_pixel(x, y)
\t\t\t\tsamples.append([c.r,c.g,c.b,c.a])
\t\treport.images.append({"file":name,"format":img.get_format(),"mipmaps":img.get_mipmap_count(),"bytes":img.get_data().size(),"samples":samples})
\tprint("ES_TEXTURE_PRECISION " + JSON.stringify(report))
\tquit()
'''


def qualify_engine(binary, receipt):
    with tempfile.TemporaryDirectory(prefix="es-foundry-data-") as directory:
        path = Path(directory)
        expected = png16(path / "depth.png")
        png8(path / "normal.png")
        conversion = depth.convert_png(path / "depth.png", path / "depth.exr")
        source_hashes = {file.name: depth.digest(file) for file in path.iterdir()}
        for name, role in [("depth.png", "depth"), ("depth.exr", "depth"), ("normal.png", "normal")]:
            file = path / name
            file.with_suffix(file.suffix + ".import").write_text(presets.rewrite_params("", presets.options_for({role}, file.suffix), "res://" + name))
        (path / "project.godot").write_text('config_version=5\n[application]\nconfig/name="ES texture precision qualification"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        (path / "probe.gd").write_text(ENGINE_SCRIPT)
        imported = subprocess.run([binary, "--headless", "--editor", "--import", "--path", str(path)], capture_output=True, text=True, timeout=60)
        if imported.returncode:
            raise AssertionError(imported.stdout + imported.stderr)
        ran = subprocess.run([binary, "--headless", "--path", str(path), "--script", str(path / "probe.gd")], capture_output=True, text=True, timeout=30)
        line = next((line for line in ran.stdout.splitlines() if line.startswith("ES_TEXTURE_PRECISION ")), None)
        if ran.returncode or not line:
            raise AssertionError(ran.stdout + ran.stderr)
        report = json.loads(line.removeprefix("ES_TEXTURE_PRECISION "))
        images = {item["file"]: item for item in report["images"]}
        linear = [sample[0] for sample in images["depth.exr"]["samples"]]
        max_error = max(abs(actual - source / 65535.0) for actual, source in zip(linear, expected))
        assert images["depth.exr"]["format"] == 8, "EXR must remain Image.FORMAT_RF"
        assert max_error <= 3.1e-8, "float depth data was altered by import"
        assert linear[2] != linear[3], "adjacent PNG16 samples collapsed"
        for pixel in images["normal.png"]["samples"]:
            assert [round(channel * 255) for channel in pixel[:3]] == [31, 113, 59], "normal RGB changed or blue reconstructed"
        assert all(item["mipmaps"] > 0 for item in images.values()), "preset did not generate mipmaps"
        assert source_hashes == {name: depth.digest(path / name) for name in source_hashes}, "source files changed"
        report.update(ok=True, evidence_class="actual Godot 4.7.2 headless CPU texture decode/import; not a GPU timing measurement", conversion=conversion,
                      max_float_absolute_error=max_error, source_hashes=source_hashes,
                      png16_import_format=images["depth.png"]["format"], exr_import_format=images["depth.exr"]["format"])
        if receipt:
            receipt.parent.mkdir(parents=True, exist_ok=True)
            receipt.write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps({key: report[key] for key in ["ok", "max_float_absolute_error", "png16_import_format", "exr_import_format"]}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot")
    parser.add_argument("--receipt", type=Path)
    args = parser.parse_args()
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(DataTests))
    if not result.wasSuccessful():
        sys.exit(1)
    if args.godot:
        qualify_engine(args.godot, args.receipt)
