#!/usr/bin/env python3
"""Adversarial input and real-header validation for the orbital package importer."""
import copy
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zlib

ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location("validate_environment",ROOT/"addons/entropy_authoring/validate_environment.py")
validator=importlib.util.module_from_spec(spec)
spec.loader.exec_module(validator)

def png(path,width=2,height=2,alpha=True):
    channels=4 if alpha else 3
    raw=b"".join(b"\0"+bytes([128,90,40,200] if alpha else [128,90,40])*width for _ in range(height))
    def chunk(kind,payload):
        return struct.pack(">I",len(payload))+kind+payload+struct.pack(">I",zlib.crc32(kind+payload)&0xffffffff)
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",width,height,8,6 if alpha else 2,0,0,0))+chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b""))

class ImportTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name)
        (self.root/"assets").mkdir()
        png(self.root/"assets/colour.png")
        png(self.root/"assets/normal.png")
        (self.root/"assets/proxy.json").write_text("{}")
        self.m={"schema_version":2,"environment_id":"test:room","projection":"side","extent_m":[32,18],
                "layers":[{"id":"rear","depth_m":2.0,"order":0,"albedo":"res://assets/colour.png",
                           "alpha_mode":"cutout","parallax":.5,"dimensions_px":[2,2],
                           "maps":{"normal":"res://assets/normal.png"},"map_color_spaces":{"normal":"linear"},
                           "normal_space":"camera_opengl","surface_kind":"albedo","color_space":"srgb"}],
                "colliders":[{"id":"floor","geometry_ref":"res://assets/proxy.json"}],
                "anchors":[{"id":"entry","position_m":[0,0,0]}],
                "provenance":{"type":"test_original","rights":"original test","alpha":"straight"}}
    def tearDown(self): self.tmp.cleanup()
    def check(self,m=None): return validator.validate_manifest(m if m is not None else self.m,self.root)
    def reject(self,m):
        report=self.check(m)
        self.assertFalse(report["ok"],report)
        self.assertTrue(report["errors"])
    def test_valid_package_reads_actual_image_headers(self):
        r=self.check();self.assertTrue(r["ok"],r);self.assertEqual(len(r["assets"]),3)
        self.assertEqual(r["assets"][0]["width"],2)
    def test_v1_fixture_is_still_supported(self):
        self.m["schema_version"]=1;self.m.pop("provenance")
        self.m["layers"][0].pop("dimensions_px")
        self.assertTrue(self.check()["ok"])
    def test_encoded_traversal_is_rejected(self):
        for value in ["res://assets/../colour.png","res://assets/%2e%2e/x.png","res://assets\\x.png",
                      "res://assets//x.png","res://.godot/imported/a.ctex","res://assets/.hidden",
                      "res://assets/colour.png?x=1","res://assets/colour.png#frag","https://example.com/a.png",
                      "/tmp/x.png","user://x.png","res://assets/a\0.png"]:
            with self.subTest(value=value):
                m=copy.deepcopy(self.m);m["layers"][0]["albedo"]=value;self.reject(m)
    def test_symlink_escape_is_rejected(self):
        with tempfile.TemporaryDirectory() as outside:
            target=Path(outside)/"x.png";png(target)
            try: (self.root/"assets/escape.png").symlink_to(target)
            except OSError: self.skipTest("symlinks unavailable")
            self.m["layers"][0]["albedo"]="res://assets/escape.png";self.reject(self.m)
    def test_dimensions_are_not_trusted(self):
        self.m["layers"][0]["dimensions_px"]=[2000,2000];self.reject(self.m)
    def test_auxiliary_registration_mismatch(self):
        png(self.root/"assets/normal.png",4,2)
        self.reject(self.m)
    def test_missing_asset_is_rejected(self):
        (self.root/"assets/normal.png").unlink();self.reject(self.m)
    def test_non_alpha_source_cannot_claim_cutout(self):
        png(self.root/"assets/colour.png",alpha=False);self.reject(self.m)
    def test_opaque_rgb_is_allowed(self):
        png(self.root/"assets/colour.png",alpha=False)
        self.m["layers"][0]["alpha_mode"]="opaque";self.assertTrue(self.check()["ok"])
    def test_duplicate_layer_id(self):
        self.m["layers"].append(copy.deepcopy(self.m["layers"][0]));self.reject(self.m)
    def test_empty_layer_set(self):
        self.m["layers"]=[];self.reject(self.m)
    def test_unbounded_layer_set(self):
        self.m["layers"]=[dict(self.m["layers"][0],id=str(i)) for i in range(97)];self.reject(self.m)
    def test_nonfinite_values_rejected(self):
        for value in [float("inf"),float("nan"),True,"2",None]:
            with self.subTest(value=value):
                m=copy.deepcopy(self.m);m["layers"][0]["depth_m"]=value
                if value is None: m["extent_m"]=[None,18]
                self.reject(m)
    def test_negative_extent(self):
        self.m["extent_m"]=[32,-18];self.reject(self.m)
    def test_unsupported_normal_coordinate_system(self):
        self.m["layers"][0]["normal_space"]="opencv_y_down";self.reject(self.m)
    def test_colour_space_mistake(self):
        self.m["layers"][0]["map_color_spaces"]["normal"]="srgb";self.reject(self.m)
    def test_depth_requires_calibration(self):
        self.m["layers"][0]["maps"]["depth"]="res://assets/normal.png";self.reject(self.m)
    def test_depth_bounds_must_increase(self):
        layer=self.m["layers"][0];layer["maps"]["depth"]="res://assets/normal.png"
        layer["depth_encoding"]={"mode":"linear_offset","min_m":1,"max_m":-1,"reference":"authored_geometry"}
        self.reject(self.m)
    def test_estimated_depth_is_explicit_warning(self):
        layer=self.m["layers"][0];layer["maps"]["depth"]="res://assets/normal.png"
        layer["depth_encoding"]={"mode":"linear_offset","min_m":-1,"max_m":1,"reference":"estimated"}
        r=self.check();self.assertTrue(r["ok"],r);self.assertTrue(any("estimated artistic depth" in x for x in r["warnings"]))
    def test_duplicate_anchor(self):
        self.m["anchors"].append(copy.deepcopy(self.m["anchors"][0]));self.reject(self.m)
    def test_unknown_connection_anchor(self):
        self.m["connections"]=[{"anchor_id":"missing","target_environment_id":"x","target_anchor_id":"entry"}]
        self.reject(self.m)
    def test_camera_clip_range(self):
        self.m["camera"]={"near_m":10,"far_m":1};self.reject(self.m)
    def test_camera_zero_view_direction(self):
        self.m["camera"]={"position_m":[0,0,1],"target_m":[0,0,1]};self.reject(self.m)
    def test_fx_intensity_bounds(self):
        self.m["fx_regions"]=[{"id":"vent","kind":"steam","position_m":[0,0,0],"intensity":100}]
        self.reject(self.m)
    def test_fx_descriptor_types_and_bounds(self):
        region={"id":"vent","kind":"steam","position_m":[0,0,0],"extent_m":[1,2,1],"intensity":.5,"colour":[1,1,1],"enabled":True}
        for key,value in [("id",[]),("position_m",[0,0]),("extent_m",[1,1000,1]),("colour",[-1,1,1]),("enabled","true")]:
            with self.subTest(key=key):
                m=copy.deepcopy(self.m);m["fx_regions"]=[dict(region,**{key:value})];self.reject(m)
    def test_fx_duplicate_ids_and_count_are_rejected(self):
        region={"id":"dust","kind":"dust","position_m":[0,0,0]}
        self.m["fx_regions"]=[region,region.copy()];self.reject(self.m)
        self.m["fx_regions"]=[dict(region,id=str(i)) for i in range(33)];self.reject(self.m)
    def test_light_data_is_validated_before_instantiation(self):
        light={"id":"lamp","position_m":[0,1,2],"color":[1,.5,.3],"energy":1,"range_m":10}
        for key,value in [("color","orange"),("color",[-1,0,0]),("energy",{}),("range_m",0),("id",[])]:
            with self.subTest(key=key,value=value):
                m=copy.deepcopy(self.m);m["lights"]=[dict(light,**{key:value})];self.reject(m)
    def test_traversal_and_display_text_types(self):
        for key,value in [("title",{}),("description",[]),("traversal",[]),("traversal",{"bounds_m":[4,-4,0,10]}),("traversal",{"floor_y_m":"floor"})]:
            with self.subTest(key=key,value=value):
                m=copy.deepcopy(self.m);m[key]=value;self.reject(m)
    def test_malformed_provenance_does_not_crash_inventory(self):
        self.m["provenance"]=[]
        path=self.root/"environment.json";path.write_text(json.dumps(self.m))
        (self.root/"asset_index.json").write_text(json.dumps({"files":[]}))
        self.assertFalse(validator.validate_file(path,self.root,verify_index=True)["ok"])
    def test_unknown_field_catches_typo(self):
        self.m["layers"][0]["norml_space"]="camera_opengl";self.reject(self.m)
    def test_malformed_enumerations_do_not_crash(self):
        for key in ["schema_version","projection"]:
            for value in [[],{},None]:
                with self.subTest(key=key,value=value):
                    m=copy.deepcopy(self.m);m[key]=value;self.reject(m)
    def test_invalid_json_is_reported(self):
        path=self.root/"bad.json";path.write_text("{broken")
        self.assertFalse(validator.validate_file(path,self.root)["ok"])
    def test_nonfinite_json_is_reported(self):
        path=self.root/"bad.json";path.write_text('{"x":NaN}')
        self.assertFalse(validator.validate_file(path,self.root)["ok"])
    def test_asset_index_detects_modified_bytes(self):
        path=self.root/"environment.json";path.write_text(json.dumps(self.m))
        (self.root/"asset_index.json").write_text(json.dumps({"files":[{"path":"environment.json","bytes":path.stat().st_size,"sha256":"0"*64}]}))
        r=validator.validate_file(path,self.root,verify_index=True)
        self.assertFalse(r["ok"]);self.assertTrue(any("SHA-256 mismatch" in x for x in r["errors"]))
    def test_svg_external_entity_is_rejected(self):
        path=self.root/"assets/a.svg";path.write_text('<!DOCTYPE svg [<!ENTITY x SYSTEM "file:///etc/passwd">]><svg/>')
        with self.assertRaises(ValueError): validator.image_header(path)

if __name__=="__main__":
    unittest.main(verbosity=2)

