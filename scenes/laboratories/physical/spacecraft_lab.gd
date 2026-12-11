extends Node3D
## Focused physical spacecraft laboratory. Cumulative actor expedition remains
## the mission's gameplay demonstration; this scene exposes engineering controls.
const SHIP = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const INPUT = preload("res://gameplay/spacecraft/spacecraft_input.gd")
const DEFINITIONS = preload("res://gameplay/spacecraft/spacecraft_definition.gd")
const LINKS = preload("res://gameplay/spacecraft/mechanical_links.gd")
const HATCH = preload("res://gameplay/spacecraft/mechanical_hatch.gd")
var ship
var links
var hatch
var cargo: RigidBody3D
var home_anchor: StaticBody3D
var target_anchor: StaticBody3D
var camera: Camera3D
var status: Label
var input_profile = INPUT.new()
var vessel_id: String = "utility_shuttle"
var sequence: int = 0
var vessel_generation: int = 0
var hatch_sequence: int = 0
var module_sequence: int = 0
var tow_id: String = ""
var message: String = "Select a vessel with 1–5. Enter captures the nearby berth."
var show_help: bool = true
var damaged: bool = false

func _ready() -> void:
    var environment := WorldEnvironment.new()
    var settings := Environment.new()
    settings.background_mode = Environment.BG_COLOR
    settings.background_color = Color(0.012, 0.022, 0.035)
    settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    settings.ambient_light_color = Color(0.45, 0.65, 0.8)
    settings.ambient_light_energy = 0.8
    environment.environment = settings
    add_child(environment)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-45, -25, 0)
    light.light_energy = 1.5
    add_child(light)
    links = LINKS.new()
    add_child(links)
    home_anchor = StaticBody3D.new()
    target_anchor = StaticBody3D.new()
    add_child(home_anchor)
    add_child(target_anchor)
    target_anchor.global_position = Vector3(0, 0, -28)
    for point in [Vector3.ZERO, Vector3(0, 0, -28)]:
        for side in [-1.0, 1.0]:
            fixture(point + Vector3(side * 8, 0, 0), Vector3(0.3, 7, 0.4), Color(0.25, 0.5, 0.55))
            fixture(point + Vector3(0, side * 3.6, 0), Vector3(16, 0.3, 0.4), Color(0.25, 0.5, 0.55))
    for i in range(9):
        marker(Vector3(-8, -3.8, -float(i) * 4), Vector3(16, 0.04, 0.04), Color(0.08, 0.22, 0.28))
    cargo = RigidBody3D.new()
    cargo.mass = 600
    cargo.inertia = Vector3(100, 100, 100)
    cargo.gravity_scale = 0
    cargo.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    cargo.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
    cargo.linear_damp = 0
    cargo.angular_damp = 0
    cargo.can_sleep = false
    cargo.continuous_cd = true
    cargo.collision_layer = 8
    cargo.collision_mask = 15
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3.ONE
    shape.shape = box
    cargo.add_child(shape)
    add_child(cargo)
    cargo.global_position = Vector3(5, 0, -5)
    marker(Vector3.ZERO, Vector3.ONE, Color(0.72, 0.47, 0.23), cargo)
    hatch = HATCH.new()
    add_child(hatch)
    hatch.configure(home_anchor, Transform3D(Basis.IDENTITY, Vector3(-11, 0, -3)), "hatch:spacecraft-lab")
    camera = Camera3D.new()
    camera.fov = 55
    camera.far = 200
    add_child(camera)
    camera.current = true
    var canvas := CanvasLayer.new()
    add_child(canvas)
    status = Label.new()
    status.position = Vector2(20, 20)
    status.add_theme_font_size_override("font_size", 17)
    canvas.add_child(status)
    replace_vessel(vessel_id)

func marker(point: Vector3, size: Vector3, color: Color, parent: Node3D = null) -> void:
    var visual := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    visual.mesh = box
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.8
    visual.material_override = material
    var target: Node3D = parent if is_instance_valid(parent) else self
    target.add_child(visual)
    visual.position = point

func fixture(point: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    body.set_meta("es_magnetic", true)
    add_child(body)
    body.global_position = point
    marker(Vector3.ZERO, size, color, body)

func replace_vessel(next_id: String) -> void:
    if is_instance_valid(ship):
        if ship.docked:
            links.release_dock(ship)
        if not tow_id.is_empty():
            links.release_tow(tow_id)
            tow_id = ""
        ship.set_physics_authority(false)
        remove_child(ship)
        ship.queue_free()
    vessel_generation += 1
    vessel_id = next_id
    ship = SHIP.new()
    ship.configure(vessel_id, "ship:spacecraft-lab", vessel_generation)
    add_child(ship)
    input_profile.assist = bool(ship.model.definition.default_assist)
    damaged = false
    sequence = 0
    message = str(ship.model.definition.title) + " ready; explicit reset creates a new generation."

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        var key: Key = event.physical_keycode
        if key >= KEY_1 and key <= KEY_5:
            replace_vessel(DEFINITIONS.ids()[int(key - KEY_1)])
        elif key == KEY_TAB:
            input_profile.assist = not input_profile.assist
        elif key == KEY_ENTER:
            toggle_dock()
        elif key == KEY_T:
            toggle_tow()
        elif key == KEY_Y and not tow_id.is_empty():
            links.reel_tow(tow_id, -0.25)
        elif key == KEY_H:
            hatch_sequence += 1
            hatch.submit_command({"generation": hatch.generation, "sequence": hatch_sequence, "open": not hatch.target_open})
        elif key == KEY_M:
            stage_fixture_module()
        elif key == KEY_K:
            damaged = not damaged
            for nozzle in ship.model.definition.thrusters:
                if nozzle.direction.z < -0.5 and nozzle.position_m.x > 0:
                    ship.set_component_enabled(nozzle.id, not damaged)
            message = "Starboard forward nozzles disabled." if damaged else "Forward nozzles restored."
        elif key == KEY_R:
            replace_vessel(vessel_id)
        elif key == KEY_F1:
            show_help = not show_help
    elif event is InputEventJoypadButton and event.pressed:
        if event.button_index == JOY_BUTTON_A:
            toggle_dock()
        elif event.button_index == JOY_BUTTON_Y:
            input_profile.assist = not input_profile.assist
        elif event.button_index == JOY_BUTTON_X:
            toggle_tow()

func toggle_dock() -> void:
    if ship.docked:
        message = str(links.release_dock(ship).reason)
        return
    var target: StaticBody3D = home_anchor if ship.global_position.distance_to(home_anchor.global_position) < ship.global_position.distance_to(target_anchor.global_position) else target_anchor
    var result: Dictionary = links.request_dock(ship, target)
    message = str(result.reason)

func toggle_tow() -> void:
    if not tow_id.is_empty():
        links.release_tow(tow_id)
        tow_id = ""
        message = "Tow released."
        return
    if ship.global_position.distance_to(cargo.global_position) > 12:
        message = "Cargo outside the 12 m attachment reach."
        return
    var attached: Dictionary = links.attach_tow(ship, cargo, ship.model.definition.tow_point_m, Vector3.ZERO, 6.0)
    if bool(attached.accepted):
        tow_id = str(attached.tow_id)
    message = str(attached.reason)

func stage_fixture_module() -> void:
    module_sequence += 1
    var receipt: Dictionary = {"approved": true, "transaction_id": "lab:module:" + str(module_sequence),
        "entity_id": ship.entity_id, "expected_generation": ship.generation, "operation": "attach_module",
        "module": {"id": "fixture:" + str(module_sequence), "kind": "cargo", "mass_kg": 600.0,
            "position_m": Vector3(3, 2, 1), "size_m": Vector3.ONE},
        "incoming_linear_velocity_m_s": ship.velocity_at_hull_point(Vector3(3, 2, 1)),
        "incoming_angular_velocity_rad_s": ship.angular_velocity}
    # Explicit laboratory fixture supply; this does not consume the tow body or
    # pretend to authorize an inventory transaction from mission 003.
    message = str(ship.queue_construction(receipt).reason)

func _physics_process(_delta: float) -> void:
    if not is_instance_valid(ship):
        return
    sequence += 1
    ship.submit_command(input_profile.sample(ship.generation, sequence, Engine.get_physics_frames()))
    if not tow_id.is_empty() and not links.tows.has(tow_id):
        tow_id = ""

func _process(delta: float) -> void:
    if not is_instance_valid(ship):
        return
    var frame: Basis = ship.hull_basis()
    var distance: float = maxf(12.0, float(ship.model.definition.size_m.length()) * 1.5)
    var desired: Vector3 = ship.global_position + frame * Vector3(distance * 0.35, distance * 0.4, distance)
    camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-5.0 * delta))
    camera.look_at(ship.global_position, frame.y)
    var data: Dictionary = ship.snapshot()
    var text: String = "SPACECRAFT PHYSICAL LAB — %s\nMass %.0f kg  |  speed %.2f m/s  |  spin %.2f rad/s\nCOM %s  |  energy %.2f MJ\nAssist %s  |  dock %s  |  tow %s\n%s" % [
        ship.model.definition.title, ship.mass, ship.linear_velocity.length(), ship.angular_velocity.length(),
        str(data.center_of_mass_m), ship.model.energy_j / 1000000.0,
        str(input_profile.assist), str(ship.docked), tow_id if not tow_id.is_empty() else "free", message]
    if show_help:
        text += "\n\nWASD translate / Space–Ctrl vertical / arrows pitch–yaw / Q–E roll\nShift brake / Tab assist / Enter dock / T tow / Y reel / H hatch\n1–5 vessel / K disable starboard forward thrust / M approved test module / R reset\nController: left stick translate, triggers lift, right stick rotate, bumpers roll;\nA dock / B brake / X tow / Y assist. F1 hides controls.\nExperimental HOLD: dynamic collision envelope and owner control feel await acceptance."
    status.text = text
