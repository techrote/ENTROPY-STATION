"""Dependency-free foundation checks; not a full JSON Schema or Godot validator."""
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
def check(condition, message):
    if not condition:
        raise ValueError(message)

def load(rel):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"),
                      parse_constant=lambda value: (_ for _ in ()).throw(ValueError(value)))

def shape(schema, value, root=None, path="$"):
    # Deliberately supports only the subset used by the checked-in v1 schemas.
    import re
    root = schema if root is None else root
    if "$ref" in schema:
        target = root
        for part in schema["$ref"].removeprefix("#/").split("/"):
            target = target[part]
        return shape(target, value, root, path)
    if "const" in schema:
        check(value == schema["const"], path + " const")
    if "enum" in schema:
        check(value in schema["enum"], path + " enum")
    t = schema.get("type")
    if t:
        types = {"object": dict, "array": list, "string": str, "integer": int, "number": (int, float)}
        check(isinstance(value, types[t]) and (t not in ("integer", "number") or not isinstance(value, bool)), path + " type")
    if isinstance(value, dict):
        props = schema.get("properties", {})
        check(all(k in value for k in schema.get("required", [])), path + " required")
        check(len(value) >= schema.get("minProperties", 0), path + " minProperties")
        for k, v in value.items():
            child = props.get(k, schema.get("additionalProperties", True))
            check(child is not False, path + " unexpected " + k)
            if isinstance(child, dict):
                shape(child, v, root, path + "." + k)
    elif isinstance(value, list):
        check(schema.get("minItems", 0) <= len(value) <= schema.get("maxItems", float("inf")), path + " length")
        for i, v in enumerate(value):
            shape(schema.get("items", {}), v, root, path + "." + str(i))
    elif isinstance(value, str):
        check(len(value) >= schema.get("minLength", 0), path + " minLength")
        if "pattern" in schema:
            check(re.search(schema["pattern"], value) is not None, path + " pattern")
    elif isinstance(value, (int, float)) and not isinstance(value, bool):
        check(math.isfinite(value), path + " finite")
        if "minimum" in schema:
            check(value >= schema["minimum"], path + " minimum")
        if "maximum" in schema:
            check(value <= schema["maximum"], path + " maximum")
        if "exclusiveMinimum" in schema:
            check(value > schema["exclusiveMinimum"], path + " exclusiveMinimum")

def unique(rows):
    ids = [r["id"] for r in rows]
    check(len(ids) == len(set(ids)), "duplicate ID")
    return set(ids)

def main():
    for f in ("README.md", "AGENTS.md", "LICENSE_STATUS.md", "THIRD_PARTY_NOTICES.md",
              "project.godot", "scenes/foundation/bootstrap.tscn", "scenes/foundation/bootstrap.gd",
              "core/contracts/foundation_contracts.gd", "docs/design/ES-DESIGN-001.md",
              "docs/architecture/contracts.md", "docs/development/parallel-foundation.md"):
        check((ROOT / f).is_file(), "missing " + f)
    for name in ("entity", "environment", "habitat"):
        schema, fixture = load(f"schemas/{name}.schema.json"), load(f"tests/fixtures/{name}.json")
        shape(schema, fixture)
    entity = load("tests/fixtures/entity.json")
    q = entity["pose_m"]["quaternion_xyzw"]
    check(abs(sum(x*x for x in q) - 1) < 1e-6, "quaternion normalization")
    if entity["physics_domain"] == "2d":
        check(abs(entity["pose_m"]["position_xyz"][2]) < 1e-6, "planar position")
        check(abs(q[0]) + abs(q[1]) < 1e-6, "planar orientation")
        check(abs(entity["linear_velocity_m_s"][2]) < 1e-6, "planar linear velocity")
        check(sum(abs(x) for x in entity["angular_velocity_rad_s"][:2]) < 1e-6, "planar angular velocity")
    environment = load("tests/fixtures/environment.json")
    for rows in (environment["layers"], environment["colliders"], environment["anchors"]):
        unique(rows)
    for row in environment["layers"]:
        for ref in [row["albedo"], *row.get("maps", {}).values()]:
            target = (ROOT / ref.removeprefix("res://")).resolve()
            check(target.is_relative_to(ROOT) and target.is_file(), "missing/unsafe layer asset " + ref)
    habitat = load("tests/fixtures/habitat.json")
    ids = unique(habitat["compartments"])
    check("vacuum" not in ids, "reserved vacuum ID")
    unique(habitat["connections"])
    for c in habitat["connections"]:
        check(c["a"] in ids and c["b"] in ids | {"vacuum"} and c["a"] != c["b"], "invalid graph link")
    lock = load("dependencies.lock.json")
    check(lock["schema_version"] == 1, "dependency manifest version")
    check(lock["renderer"] == "forward_plus", "renderer policy")
    check(lock["production"]["godot"]["version"] == "4.7.2-stable", "foundation stable candidate")
    check(lock["experimental"]["godot"]["version"] == "4.8-rc3", "experimental isolation")
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    if (ROOT / "scripts/reclamation/game.gd").is_file():
        check('run/main_scene="res://scenes/reclamation/mooring_loom.tscn"' in project, "ES007 ordinary district main scene")
        check('2d/physics_engine="Rapier2D"' in project, "ES007 declared planar backend")
    else:
        check('run/main_scene="res://scenes/foundation/bootstrap.tscn"' in project, "bootstrap main scene")
    design = (ROOT / "docs/design/ES-DESIGN-001.md").read_text(encoding="utf-8")
    check(all(f"|{i}|" in design for i in range(1, 31)), "all questionnaire answers")
    print("ES-FOUNDATION-000 static checks PASS (schema subset, fixtures, graph, provenance manifest, required paths). No runtime qualification.")

if __name__ == "__main__":
    main()
