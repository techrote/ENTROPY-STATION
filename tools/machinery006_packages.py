#!/usr/bin/env python3
"""Reproduce ES-006 machinery metadata from the selected native-resolution assets.

This authors presentation calibration, not recovered 3D geometry or physical state.
Image bytes are never changed by this script. Run after tools/art006_build.py.
"""
from __future__ import annotations

import json
from pathlib import Path
from passage006_authoring import clearance_for

ROOT = Path(__file__).resolve().parents[1]
CONTENT = ROOT / "content/environments_006"


def write(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n")


def component(location: str, name: str, motion: str = "static", **extra) -> dict:
    environment = json.loads((CONTENT / location / "environment.json").read_text())
    production = json.loads((CONTENT / location / "production.json").read_text())
    value = {
        "id": name,
        "albedo": f"res://content/environments_006/{location}/{name}.png",
        "dimensions_px": production["source"]["dimensions_px"],
        "extent_m": environment["extent_m"],
        "depth_m": 0.0,
        "parallax": 1.0,
        "motion": motion,
        "alpha_mode": "blend",
        "surface_kind": "baked_lit_color",
        "baked_preserve": 0.85,
        "relight_strength": 0.2,
        "registration": production["detail"]["registration"],
    }
    value.update(extra)
    return value


def machine(location: str, name: str, label: str, kind: str, components: list, **extra) -> dict:
    value = {
        "id": name,
        "label": label,
        "title": label,
        "description": "Registered layers follow completed laboratory state. Commands can be refused by power, damage or pressure interlocks; source bindings can be replaced by mission 004.",
        "default_command": "toggle",
        "binding": {"entity_id": "es006-fixture:" + name,
                    "sector_id": "es:" + location, "source_kind": "laboratory_fixture"},
        "commands": ["toggle", "toggle_power", "damage", "repair", "remove", "install"],
        "fixture": {"kind": kind, "actuation_seconds": 1.6},
        "components": components,
        "state_owner": "explicit ES-006 laboratory fixture; replace with the mission 004 authority binding",
    }
    value.update(extra)
    calibration = clearance_for(name)
    if calibration is not None:
        value["fixture"]["passage_clearance"] = calibration
    return value


def emit(location: str, mechanism: dict, limits: list[str]) -> None:
    write(CONTENT / location / "machinery.json", {
        "schema_version": 1, "environment_id": "es:" + location,
        "authority": "presentation_only", "disposition": "Experimental / Draft / HOLD",
        "units": "art-frame metres for placement; image pixels for source pivots; radians for rotation",
        "mechanisms": [mechanism], "limits": limits,
    })


def main() -> None:
    loc = "low_bell_bunks"
    curtain = component(loc, "curtain", "translation", field="position_fraction",
                        translation_m=[1.65, 0, 0], show_damage=True)
    emit(loc, machine(loc, "low_bell_privacy_curtain", "Bunk privacy curtain", "curtain", [curtain],
                      commands=["toggle", "set_position", "remove", "install", "damage", "repair"],
                      fixture={"kind": "curtain", "powered": False, "actuation_seconds": 1.4}), [
        "Right-clipped source remains clipped. The curtain slides off the authored viewing window.",
        "The cloth and fixed tie are an actuator presentation fixture, not a textile simulation.",
        "Passable is explicit laboratory proxy state, not native physics qualification.",
    ])
    loc = "inversion_clinic"
    frame = component(loc, "divider_frame", "translation", field="position_fraction",
                      translation_m=[-1.4, -0.52, 0], pivot_px=[1234, 800], show_damage=True)
    glass = component(loc, "divider_clear", "pose", field="insert_state", parent_component="divider_frame",
                      pivot_px=[1234, 800], states={
                          "clear": f"res://content/environments_006/{loc}/divider_clear.png",
                          "smoked": f"res://content/environments_006/{loc}/divider_glass.png"})
    contact = component(loc, "divider_contact_shadow", "translation", field="position_fraction",
                        translation_m=[-1.4, -0.52, 0], depth_m=1.97, lit=False)
    emit(loc, machine(loc, "inversion_clinic_divider", "Clinic rail divider", "divider", [frame, glass, contact],
                      commands=["toggle", "cycle_insert", "set_position", "toggle_power", "damage", "repair", "remove", "install"],
                      fixture={"kind": "divider", "actuation_seconds": 2.2,
                               "insert_states": ["clear", "smoked"], "initial_state": {"insert_state": "smoked"}}), [
        "Registered frame moves along an authored image-plane rail; this is not recovered metric depth.",
        "Glass coverage is an artistic control with one RGBA composite; no measured optical transmission.",
        "The contact shadow follows accepted position and remains an authored approximation.",
    ])
    loc = "white_keel_yard"
    base = component(loc, "crane_base", pivot_px=[237, 803], show_damage=True)
    inner = component(loc, "crane_inner_boom", "rotation", field="position_fraction", pivot_px=[237, 803],
                      parent_component="crane_base", rotation_rad=[0, 0.3], show_damage=True)
    outer = component(loc, "crane_outer_boom", "rotation", field="position_fraction", pivot_px=[371, 671],
                      parent_component="crane_inner_boom", rotation_rad=[0, 1.1], show_damage=True)
    hook = component(loc, "crane_hook", "rotation", field="position_fraction", pivot_px=[569, 707],
                     parent_component="crane_outer_boom", rotation_rad=[0, -1.4])
    cylinder = component(loc, "crane_cylinder", "link", pivot_px=[280, 790], rest_to_px=[371, 704],
                         link_from={"component": "crane_base", "position_px": [280, 790]},
                         link_to={"component": "crane_outer_boom", "position_px": [371, 704]})
    emit(loc, machine(loc, "white_keel_crane", "Keel service crane", "crane", [base, inner, outer, hook, cylinder],
                      commands=["toggle", "set_position", "toggle_power", "damage", "repair", "remove", "install"],
                      fixture={"kind": "crane", "actuation_seconds": 3.5},
                      cast_shadow_proxy={"origin_px": [237, 838], "height_shear": 0.2, "height_scale": -0.055,
                                         "opacity": 0.30, "depth_m": 1.97,
                                         "classification": "authored planar alpha projection; not measured sun geometry"}), [
        "Exact original source pixels and independently held-out texture witnesses replace the earlier affine-fit crane donor.",
        "Inner, outer and hook components articulate about fixed source pivots with a counter-rotated hanging hook.",
        "The hydraulic rod is an explicitly stretched image-plane display link between moving attachments.",
        "The bounded service pose is an authored 2.5D rig, not recovered 3D kinematics or a collision-qualified physical crane.",
        "Moving projected alpha shadows are artistic and pose-coupled; they are not physically calibrated cast shadows.",
    ])
    loc = "brine_conservatory"
    frond = component(loc, "frond_dry", "colour", field="frost_fraction",
                      alternate_albedo=f"res://content/environments_006/{loc}/frond_frost.png")
    contact = component(loc, "frond_contact_shadow", depth_m=1.97, lit=False)
    emit(loc, machine(loc, "brine_conservatory_frond", "Frond frost state", "frost", [contact, frond],
                      commands=["toggle", "set_frost", "toggle_power", "remove", "install"],
                      fixture={"kind": "frost", "actuation_seconds": 2.0}), [
        "Dry/frost RGB is interpolated in linear light and composited once using an identical source coverage mask.",
        "The redraw remains an approximately placed botanical donor, not exact source geometry.",
        "Frost is a laboratory material condition; no physical growth, mass or thermal claim is made.",
    ])
    loc = "cartographers_wake"
    instrument = component(loc, "instrument_clear", "pose", field="insert_state", show_damage=True, states={
        "clear": f"res://content/environments_006/{loc}/instrument_clear.png",
        "smoked": f"res://content/environments_006/{loc}/instrument_smoke.png",
        "opaque": f"res://content/environments_006/{loc}/instrument_closed.png"})
    contact = component(loc, "instrument_contact_shadow", depth_m=1.97, lit=False)
    emit(loc, machine(loc, "cartographers_wake_insert", "Survey instrument insert", "insert", [contact, instrument],
                      default_command="cycle_insert",
                      commands=["cycle_insert", "toggle_power", "damage", "repair", "remove", "install"],
                      fixture={"kind": "insert", "actuation_seconds": 1.0,
                               "insert_states": ["clear", "smoked", "opaque"]}), [
        "Clear, smoked and opaque instrument inserts are discrete registered RGBA states.",
        "Moving-backing tests qualify digital coverage; they do not measure physical optical transmission or refraction.",
        "Source hardware is independently checked against original pixels; local recovered backing remains authored.",
    ])
    print("Wrote five ES-006 machinery packages without modifying image bytes.")


if __name__ == "__main__":
    main()
