extends RefCounted
## Original diagnostic geometry for physical qualification, independent of art.
## All authored physical dimensions are metres; the planar boundary alone scales.

const SCALE: float = 64.0
const HULL := Color(0.12, 0.19, 0.24)
const EDGE := Color(0.19, 0.58, 0.63)
const AMBER := Color(0.96, 0.63, 0.25)
const PALE := Color(0.65, 0.81, 0.82)

static func build_interior(host: Node2D) -> Dictionary:
    var layout: Dictionary = {"hatch_m": Vector3(19.2, 1.1, 0.0),
        "tether_m": Vector3(14.0, 5.0, 0.0), "recovery_m": Vector3(2.0, 2.0, 0.0)}
    # Sloped floor, shallow risers, magnetic ceiling and a compact hatch.
    _wall_2d(host, "Floor", Vector2(10.5, -0.25), Vector2(24.0, 0.5), 0.0)
    _wall_2d(host, "PortWall", Vector2(-1.25, 3.2), Vector2(0.5, 7.0), 0.0)
    _wall_2d(host, "Roof", Vector2(10.5, 6.8), Vector2(24.0, 0.5), 0.0)
    _wall_2d(host, "StarboardWall", Vector2(22.25, 3.2), Vector2(0.5, 7.0), 0.0)
    _wall_2d(host, "Step1", Vector2(5.2, 0.10), Vector2(0.8, 0.2), 0.0)
    _wall_2d(host, "Step2", Vector2(5.9, 0.22), Vector2(0.65, 0.44), 0.0)
    _wall_2d(host, "Ramp", Vector2(8.0, 0.34), Vector2(2.7, 0.25), 0.24)
    _wall_2d(host, "RaisedWalkway", Vector2(10.4, 0.65), Vector2(2.2, 0.3), 0.0)
    var climb := _wall_2d(host, "ServiceLadder", Vector2(12.0, 4.4), Vector2(0.25, 3.6), 0.0)
    climb.add_to_group("es_climbable")
    climb.set_meta("es_climb", true)
    _wall_2d(host, "UpperWalkway", Vector2(14.6, 3.9), Vector2(5.3, 0.3), 0.0)
    _wall_2d(host, "HatchLintel", Vector2(19.2, 3.05), Vector2(2.5, 0.5), 0.0)
    _label_2d(host, "SERVICE ANCHORAGE", Vector2(0.4, 5.8), 30, PALE)
    _label_2d(host, "01 / MAINTENANCE CONCOURSE", Vector2(0.4, 5.15), 17, EDGE)
    _label_2d(host, "WALK / JUMP / CLIMB", Vector2(4.1, 1.6), 14, PALE)
    _label_2d(host, "MAGNETIC SURFACES", Vector2(12.5, 5.8), 14, EDGE)
    _label_2d(host, "SHUTTLE ACCESS [E]", Vector2(17.7, 2.4), 16, AMBER)
    var tether_anchor := StaticBody2D.new()
    tether_anchor.name = "OverheadTetherAnchor"
    tether_anchor.position = _canvas(Vector2(14.0, 5.0))
    tether_anchor.add_to_group("es_tether_anchor")
    tether_anchor.set_meta("entity_id", "anchor:interior")
    host.add_child(tether_anchor)
    var anchor_shape := CollisionShape2D.new()
    var circle := CircleShape2D.new()
    circle.radius = 0.12 * SCALE
    anchor_shape.shape = circle
    tether_anchor.add_child(anchor_shape)
    var mark := Polygon2D.new()
    mark.polygon = PackedVector2Array([Vector2(-10,-10),Vector2(10,-10),Vector2(10,10),Vector2(-10,10)])
    mark.color = AMBER
    tether_anchor.add_child(mark)
    layout["tether_anchor"] = tether_anchor
    var cargo := RigidBody2D.new()
    cargo.name = "TrainingCargo2D"
    cargo.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
    cargo.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
    cargo.linear_damp = 0.0
    cargo.angular_damp = 0.0
    cargo.mass = 12.0
    cargo.position = _canvas(Vector2(3.6, 1.0))
    cargo.gravity_scale = 0.0
    # Gravity follows the same canonical units as the actor.
    cargo.constant_force = Vector2(0.0, 12.0 * 9.81 * SCALE)
    cargo.add_to_group("es_grabbable")
    host.add_child(cargo)
    var cargo_shape := CollisionShape2D.new()
    var box := RectangleShape2D.new()
    box.size = Vector2.ONE * 0.7 * SCALE
    cargo_shape.shape = box
    cargo.add_child(cargo_shape)
    var cargo_art := Polygon2D.new()
    cargo_art.polygon = PackedVector2Array([Vector2(-22,-22),Vector2(22,-22),Vector2(22,22),Vector2(-22,22)])
    cargo_art.color = AMBER.darkened(0.25)
    cargo.add_child(cargo_art)
    layout["cargo"] = cargo
    return layout

static func build_exterior(host: Node3D) -> Dictionary:
    var environment := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.006, 0.011, 0.025)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.43, 0.56, 0.7)
    env.ambient_light_energy = 0.65
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.environment = env
    host.add_child(environment)
    var key := DirectionalLight3D.new()
    key.rotation_degrees = Vector3(-35, -25, -15)
    key.light_color = Color(0.6, 0.8, 1.0)
    key.light_energy = 1.5
    host.add_child(key)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(55, 145, 10)
    fill.light_color = Color(1.0, 0.56, 0.3)
    fill.light_energy = 0.5
    host.add_child(fill)
    # Magnetic service quay has open flight access along -Z.
    var station := _wall_3d(host, "ServiceQuay", Vector3(0,-2.0,2.0), Vector3(20,1.0,14), HULL)
    _wall_3d(host, "ServiceSpine", Vector3(-10.5,1.0,-8.0), Vector3(2.0,7.0,32.0), HULL)
    for i in range(5):
        var z: float = -3.0 - float(i) * 5.0
        _mesh_box(host, Vector3(-9.2,1.4,z), Vector3(0.2,4.6,0.12), EDGE, true)
        _mesh_box(host, Vector3(-8.9,3.6,z), Vector3(2.1,0.16,0.12), AMBER, true)
    var salvage := _wall_3d(host, "SalvagePlatform", Vector3(0,-2.0,-29.0), Vector3(15,1.0,10), HULL)
    _wall_3d(host, "SalvageBulkhead", Vector3(0,1.5,-34.0), Vector3(15,7,0.8), HULL)
    _wall_3d(host, "EVAHandrail", Vector3(5.2,0.1,-28.0), Vector3(0.18,0.18,7), EDGE)
    # Dock capture volumes are guides; collision stays on the physical deck.
    var home_anchor := StaticBody3D.new()
    home_anchor.name = "HomeDock"
    home_anchor.position = Vector3(0,0,0)
    host.add_child(home_anchor)
    var target_anchor := StaticBody3D.new()
    target_anchor.name = "SalvageDock"
    target_anchor.position = Vector3(0,0,-27.0)
    host.add_child(target_anchor)
    for anchor: StaticBody3D in [home_anchor, target_anchor]:
        anchor.add_to_group("es_dock_anchor")
        _dock_marker(host, anchor.position)
    var tether_anchor := StaticBody3D.new()
    tether_anchor.name = "SalvageTetherAnchor"
    tether_anchor.position = Vector3(4.5,1.4,-29.0)
    tether_anchor.add_to_group("es_tether_anchor")
    tether_anchor.add_to_group("es_magnetic")
    tether_anchor.set_meta("entity_id", "anchor:salvage")
    tether_anchor.set_meta("es_magnetic", true)
    host.add_child(tether_anchor)
    _mesh_box(tether_anchor, Vector3.ZERO, Vector3.ONE * 0.2, AMBER, true)
    var cargo := RigidBody3D.new()
    cargo.name = "SurveyCore"
    cargo.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    cargo.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    cargo.linear_damp = 0.0
    cargo.angular_damp = 0.0
    cargo.mass = 18.0
    cargo.gravity_scale = 0.0
    cargo.position = Vector3(4.0,0.0,-30.2)
    cargo.continuous_cd = true
    cargo.add_to_group("es_grabbable")
    host.add_child(cargo)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3.ONE * 0.7
    shape.shape = box
    cargo.add_child(shape)
    _mesh_box(cargo, Vector3.ZERO, box.size, AMBER.darkened(0.2), false)
    _mesh_box(cargo, Vector3(0,0.36,0), Vector3(0.52,0.03,0.52), EDGE, true)
    # Original sparse star/survey markers are diagnostic reference points.
    for i in range(40):
        var angle: float = float(i) * 2.399963
        var radius: float = 75.0 + float(i % 5) * 12.0
        var p := Vector3(cos(angle) * radius, sin(angle * 1.7) * 45.0, sin(angle) * radius - 20.0)
        _mesh_box(host, p, Vector3.ONE * (0.05 + 0.01 * float(i % 3)), PALE, true)
    return {"home_anchor": home_anchor, "target_anchor": target_anchor,
        "tether_anchor": tether_anchor, "cargo": cargo, "station": station,
        "salvage": salvage, "exit_m": Vector3(2.8,0.3,-27.0)}

static func _canvas(value: Vector2) -> Vector2:
    return Vector2(value.x, -value.y) * SCALE

static func _wall_2d(host: Node2D, title: String, centre: Vector2, size: Vector2, angle: float) -> StaticBody2D:
    var body := StaticBody2D.new()
    body.name = title
    body.position = _canvas(centre)
    body.rotation = -angle
    body.add_to_group("es_magnetic")
    body.set_meta("es_magnetic", true)
    host.add_child(body)
    var shape := CollisionShape2D.new()
    var box := RectangleShape2D.new()
    box.size = size * SCALE
    shape.shape = box
    body.add_child(shape)
    var art := Polygon2D.new()
    var half: Vector2 = size * SCALE * 0.5
    art.polygon = PackedVector2Array([Vector2(-half.x,-half.y),Vector2(half.x,-half.y),
        Vector2(half.x,half.y),Vector2(-half.x,half.y)])
    art.color = HULL
    body.add_child(art)
    var edge := Line2D.new()
    edge.points = PackedVector2Array([Vector2(-half.x,-half.y),Vector2(half.x,-half.y)])
    edge.width = 2.5
    edge.default_color = EDGE
    body.add_child(edge)
    return body

static func _label_2d(host: Node2D, text: String, position_m: Vector2, size: int, colour: Color) -> void:
    var label := Label.new()
    label.text = text
    label.position = _canvas(position_m)
    label.add_theme_font_size_override("font_size", size)
    label.add_theme_color_override("font_color", colour)
    host.add_child(label)

static func _wall_3d(host: Node3D, title: String, centre: Vector3, size: Vector3, colour: Color) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.name = title
    body.position = centre
    body.add_to_group("es_magnetic")
    body.set_meta("es_magnetic", true)
    host.add_child(body)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    _mesh_box(body, Vector3.ZERO, size, colour, false)
    return body

static func _mesh_box(host: Node3D, centre: Vector3, size: Vector3, colour: Color, emissive: bool) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    instance.mesh = box
    instance.position = centre
    var material := StandardMaterial3D.new()
    material.albedo_color = colour
    material.roughness = 0.8
    material.metallic = 0.25
    if emissive:
        material.emission_enabled = true
        material.emission = colour
        material.emission_energy_multiplier = 1.8
    instance.material_override = material
    host.add_child(instance)
    return instance

static func _dock_marker(host: Node3D, centre: Vector3) -> void:
    _mesh_box(host, centre + Vector3(-1.6,-1.47,0), Vector3(0.08,0.04,4.0), EDGE, true)
    _mesh_box(host, centre + Vector3(1.6,-1.47,0), Vector3(0.08,0.04,4.0), EDGE, true)
    _mesh_box(host, centre + Vector3(0,-1.47,-2.0), Vector3(3.2,0.04,0.08), AMBER, true)
