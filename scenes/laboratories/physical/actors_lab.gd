extends Node
## Focused movement laboratory. The cumulative expedition owns cross-domain handoffs.
const Actor2 = preload("res://gameplay/actors/astronaut_2d.gd")
const Actor3 = preload("res://gameplay/actors/astronaut_3d.gd")
const InputBridge = preload("res://gameplay/actors/actor_input.gd")
const Profiles = preload("res://gameplay/actors/control_profile.gd")
var actor2
var actor3
var plane: Node2D
var volume: Node3D
var camera2: Camera2D
var camera3: Camera3D
var status: Label
var help: Label
var domain: String = "2d"
var gravity_mode: int = 0
var profile_index: int = 0
var notices: String = "Walk through the corridor into the zero-gravity cargo bay."
var anchors2: Array[Node2D] = []
var anchors3: Array[Node3D] = []
var cargo2: Array[RigidBody2D] = []
var cargo3: Array[RigidBody3D] = []
var rope_visual: MeshInstance3D
var rope_mesh: ImmediateMesh
var _grabbed2: bool = false
var _grabbed3: bool = false

func _ready() -> void:
	InputBridge.install()
	_build_plane()
	_build_volume()
	_build_interface()
	_switch("2d")

func _unhandled_input(event: InputEvent) -> void:
	InputBridge.motion(event)

func _physics_process(_delta: float) -> void:
	_grabbed2 = bool(actor2.grip_state().active)
	_grabbed3 = bool(actor3.grip_state().active)
	if InputBridge.pressed("switch"):
		_switch("3d" if domain == "2d" else "2d")
	if InputBridge.pressed("reset"):
		_reset()
	if InputBridge.pressed("profile"):
		_profile()
	if InputBridge.pressed("gravity"):
		gravity_mode = (gravity_mode + 1) % 3
	if InputBridge.pressed("tether"):
		_tether()
	if InputBridge.pressed("grab"):
		_grab()
	var actor = actor2 if domain == "2d" else actor3
	if domain == "2d":
		var pos: Vector3 = Actor2.canonical(actor2.global_position)
		var gravity: Vector3 = Vector3.ZERO if pos.x >= 18.0 else Vector3(0.0, -9.81, 0.0)
		if gravity_mode == 1:
			gravity = Vector3.ZERO
		elif gravity_mode == 2:
			gravity = Vector3(-4.0, 0.0, 0.0)
		actor2.set_gravity(gravity)
	else:
		actor3.set_gravity(Vector3(0.0, -2.0, 0.0) if gravity_mode == 2 else Vector3.ZERO)
	actor.submit_input(InputBridge.sample(domain, Engine.get_physics_frames(), actor.generation))
	# Cargo samples the same authored field at its own position, in either laboratory.
	for body: RigidBody2D in cargo2:
		if not is_instance_valid(body):
			continue
		var cargo_gravity := Vector3.ZERO if Actor2.canonical(body.global_position).x >= 18.0 else Vector3(0.0, -9.81, 0.0)
		if gravity_mode == 1:
			cargo_gravity = Vector3.ZERO
		elif gravity_mode == 2:
			cargo_gravity = Vector3(-4.0, 0.0, 0.0)
		body.constant_force = Actor2.canvas(cargo_gravity * body.mass)
	for body: RigidBody3D in cargo3:
		if is_instance_valid(body):
			body.constant_force = Vector3(0.0, -2.0, 0.0) * body.mass if gravity_mode == 2 else Vector3.ZERO

func _process(delta: float) -> void:
	if actor2 == null or actor3 == null:
		return
	if domain == "2d":
		camera2.global_position = camera2.global_position.lerp(actor2.global_position + Vector2(150.0, -80.0), 1.0 - exp(-delta * 6.0))
	else:
		var desired: Vector3 = actor3.global_position + Vector3(0.0, 3.3, 8.0)
		camera3.global_position = camera3.global_position.lerp(desired, 1.0 - exp(-delta * 5.0))
		camera3.look_at(actor3.global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP)
		_draw_rope()
	var actor = actor2 if domain == "2d" else actor3
	var velocity: Vector3 = Actor2.canonical(actor2.linear_velocity) if domain == "2d" else actor3.linear_velocity
	status.text = "ENTROPY STATION  /  PHYSICAL ASTRONAUT LAB\n%s  |  %s  |  %s  |  %.2f m/s  |  Propellant %.0f N·s\nBoots %s  |  Translation assist %s  |  Tether %.0f N  |  Gravity %s\n%s" % [
		domain.to_upper(), str(actor.session.profile.id).to_upper(), actor.session.mode,
		velocity.length(), actor.session.propellant_ns,
		"ARMED" if actor.session.boots_armed else "OFF", "ON" if actor.session.translation_assist else "OFF",
		actor.session.tether.tension_n, str(actor.gravity_m_s2), notices]

func _switch(value: String) -> void:
	domain = value
	plane.visible = domain == "2d"
	volume.visible = domain == "3d"
	camera2.enabled = domain == "2d"
	camera3.current = domain == "3d"
	actor2.set_physics_authority(domain == "2d")
	actor3.set_physics_authority(domain == "3d")
	notices = "Separate control laboratories; use Expedition for authenticated ownership transfer."
	if domain == "3d":
		camera3.global_position = actor3.global_position + Vector3(0.0, 3.3, 8.0)

func _toggle_domain() -> void:
	_switch("3d" if domain == "2d" else "2d")

func _reset() -> void:
	var actor = actor2 if domain == "2d" else actor3
	actor.release_tether()
	actor.release_object()
	actor.session.boots_armed = false
	actor.session.propellant_ns = float(actor.session.profile.propellant_ns)
	if domain == "2d":
		actor2.global_position = Actor2.canvas(Vector3(-3.0, 1.0, 0.0))
		actor2.linear_velocity = Vector2.ZERO
		actor2.angular_velocity = 0.0
		actor2.rotation = 0.0
	else:
		actor3.global_position = Vector3(0.0, 0.0, 5.0)
		actor3.linear_velocity = Vector3.ZERO
		actor3.angular_velocity = Vector3.ZERO
		actor3.quaternion = Quaternion.IDENTITY
	_grabbed2 = false
	_grabbed3 = false
	notices = "Laboratory reset and suit refill; equipment references retained."

func _profile() -> void:
	profile_index = (profile_index + 1) % Profiles.available().size()
	var actor = actor2 if domain == "2d" else actor3
	var reserve: float = actor.session.propellant_ns
	actor.session.configure(Profiles.available()[profile_index])
	actor.session.propellant_ns = minf(reserve, actor.session.propellant_ns)
	notices = "Control profile changed. Compare assisted stopping and inertial coast."

func _tether() -> void:
	var actor = actor2 if domain == "2d" else actor3
	if actor.session.tether.active:
		actor.release_tether()
		notices = "Tether released."
		return
	var best: Node = null
	var distance: float = 28.0
	var position_m: Vector3 = Actor2.canonical(actor.global_position) if domain == "2d" else actor.global_position
	var anchors: Array = anchors2 if domain == "2d" else anchors3
	for anchor: Node in anchors:
		var p: Vector3 = Actor2.canonical(anchor.global_position) if domain == "2d" else anchor.global_position
		if p.distance_to(position_m) < distance:
			best = anchor
			distance = p.distance_to(position_m)
	if best != null and actor.attach_tether(best, Vector3.ZERO, maxf(distance, 0.8)):
		notices = "Tether secured. R retracts; V pays out; T releases."
	else:
		notices = "No tether anchor within 28 metres."

func _grab() -> void:
	var actor = actor2 if domain == "2d" else actor3
	if bool(actor.grip_state().active):
		actor.release_object()
		_grabbed2 = false
		_grabbed3 = false
		notices = "Object released with its physical velocity."
		return
	var candidates: Array = cargo2 if domain == "2d" else cargo3
	for body: Node in candidates:
		if is_instance_valid(body) and actor.grab_body(body):
			_grabbed2 = domain == "2d"
			_grabbed3 = domain == "3d"
			notices = "Object gripped by a compliant handle. Motion reacts on the suit."
			return
	notices = "Move within 2.5 metres of a cargo handle."

func _build_plane() -> void:
	plane = Node2D.new()
	add_child(plane)
	_box2(Vector3(8.0, -0.5, 0.0), Vector2(28.0, 1.0), true)
	_box2(Vector3(3.0, 0.12, 0.0), Vector2(2.0, 0.24), true)
	var slope: StaticBody2D = _box2(Vector3(8.0, 0.42, 0.0), Vector2(4.0, 0.3), true)
	slope.rotation = -0.15
	var climb: StaticBody2D = _box2(Vector3(14.0, 2.0, 0.0), Vector2(0.45, 4.0), true)
	climb.set_meta("es_climb", true)
	_box2(Vector3(26.0, 8.0, 0.0), Vector2(19.0, 0.35), true)
	_box2(Vector3(34.0, 4.0, 0.0), Vector2(0.35, 8.0), true)
	_box2(Vector3(24.0, 2.0, 0.0), Vector2(2.0, 0.3), true)
	_box2(Vector3(29.0, 5.0, 0.0), Vector2(2.0, 0.3), true)
	_label2("01 / GRAVITY CORRIDOR", Vector3(-4.0, 4.5, 0.0))
	_label2("02 / CLIMB + BOOTS", Vector3(11.0, 6.0, 0.0))
	_label2("03 / ZERO-G CARGO", Vector3(21.0, 9.4, 0.0))
	for p: Vector3 in [Vector3(12.0, 6.0, 0.0), Vector3(25.0, 7.0, 0.0), Vector3(33.0, 6.0, 0.0)]:
		var anchor := Node2D.new()
		anchor.name = "Anchor" + str(anchors2.size())
		anchor.position = Actor2.canvas(p)
		var mark := Polygon2D.new()
		mark.polygon = PackedVector2Array([Vector2(0, -11), Vector2(11, 0), Vector2(0, 11), Vector2(-11, 0)])
		mark.color = Color(0.9, 0.68, 0.27)
		anchor.add_child(mark)
		plane.add_child(anchor)
		anchors2.append(anchor)
	for i: int in range(3):
		var body := RigidBody2D.new()
		body.position = Actor2.canvas(Vector3(20.0 + i * 2.0, 3.5 + i, 0.0))
		body.mass = 35.0 + i * 20.0
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.angular_damp = 0.0
		body.collision_layer = 4
		var shape := RectangleShape2D.new()
		shape.size = Vector2(0.7, 0.7) * 64.0
		var collision := CollisionShape2D.new()
		collision.shape = shape
		body.add_child(collision)
		var visual := Polygon2D.new()
		visual.polygon = PackedVector2Array([Vector2(-22,-22), Vector2(22,-22), Vector2(22,22), Vector2(-22,22)])
		visual.color = Color(0.73, 0.49, 0.23)
		body.add_child(visual)
		plane.add_child(body)
		cargo2.append(body)
	actor2 = Actor2.new()
	actor2.configure("lab:astronaut-planar", Vector3(-3.0, 1.0, 0.0))
	plane.add_child(actor2)
	camera2 = Camera2D.new()
	camera2.position = actor2.position + Vector2(150.0, -80.0)
	camera2.zoom = Vector2(0.9, 0.9)
	plane.add_child(camera2)

func _box2(p: Vector3, size: Vector2, magnetic_surface: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = Actor2.canvas(p)
	body.set_meta("es_magnetic", magnetic_surface)
	body.collision_layer = 1
	var shape := RectangleShape2D.new()
	shape.size = size * 64.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	var visual := Polygon2D.new()
	var h: Vector2 = shape.size * 0.5
	visual.polygon = PackedVector2Array([Vector2(-h.x,-h.y), Vector2(h.x,-h.y), Vector2(h.x,h.y), Vector2(-h.x,h.y)])
	visual.color = Color(0.17, 0.3, 0.34) if magnetic_surface else Color(0.22, 0.24, 0.28)
	body.add_child(visual)
	plane.add_child(body)
	return body

func _label2(text_value: String, p: Vector3) -> void:
	var label := Label.new()
	label.text = text_value
	label.position = Actor2.canvas(p)
	label.modulate = Color(0.38, 0.7, 0.74)
	label.add_theme_font_size_override("font_size", 18)
	plane.add_child(label)

func _build_volume() -> void:
	volume = Node3D.new()
	add_child(volume)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.018, 0.028, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.65, 0.85)
	env.ambient_light_energy = 0.65
	environment.environment = env
	volume.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	light.light_energy = 1.4
	volume.add_child(light)
	_box3(Vector3(0.0, -3.0, 0.0), Vector3(14.0, 1.0, 14.0), true)
	_box3(Vector3(-7.0, 0.0, 0.0), Vector3(0.5, 6.0, 14.0), true)
	_box3(Vector3(7.0, 0.0, 0.0), Vector3(0.5, 6.0, 14.0), true)
	var ladder: StaticBody3D = _box3(Vector3(0.0, 0.0, -6.0), Vector3(5.0, 6.0, 0.4), true)
	ladder.set_meta("es_climb", true)
	for p: Vector3 in [Vector3(4.0, 2.0, 0.0), Vector3(-4.0, 2.0, -4.0)]:
		var anchor := Node3D.new()
		anchor.name = "Anchor" + str(anchors3.size())
		anchor.position = p
		volume.add_child(anchor)
		var mesh := SphereMesh.new()
		mesh.radius = 0.17
		mesh.height = 0.34
		_visual3(anchor, mesh, Color(0.95, 0.68, 0.22))
		anchors3.append(anchor)
	for i: int in range(3):
		var body := RigidBody3D.new()
		body.position = Vector3(i * 1.6, 0.0, 2.8 - i)
		body.mass = 40.0 + i * 30.0
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.angular_damp = 0.0
		body.collision_layer = 4
		var shape := BoxShape3D.new()
		shape.size = Vector3.ONE * 0.7
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		var mesh := BoxMesh.new()
		mesh.size = shape.size
		_visual3(body, mesh, Color(0.7, 0.46, 0.23))
		volume.add_child(body)
		cargo3.append(body)
	actor3 = Actor3.new()
	actor3.configure("lab:astronaut-volume", Vector3(0.0, 0.0, 5.0))
	volume.add_child(actor3)
	camera3 = Camera3D.new()
	camera3.fov = 65.0
	volume.add_child(camera3)
	rope_visual = MeshInstance3D.new()
	rope_mesh = ImmediateMesh.new()
	rope_visual.mesh = rope_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.95, 0.7, 0.3)
	rope_visual.material_override = material
	volume.add_child(rope_visual)

func _box3(p: Vector3, size: Vector3, magnetic_surface: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = p
	body.set_meta("es_magnetic", magnetic_surface)
	body.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh := BoxMesh.new()
	mesh.size = size
	_visual3(body, mesh, Color(0.18, 0.3, 0.34))
	volume.add_child(body)
	return body

func _visual3(parent: Node3D, mesh: Mesh, color: Color) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	instance.material_override = material
	parent.add_child(instance)

func _draw_rope() -> void:
	rope_mesh.clear_surfaces()
	var rope: Dictionary = actor3.tether_render_state()
	if not bool(rope.active):
		return
	rope_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	rope_mesh.surface_add_vertex(rope.start_m)
	rope_mesh.surface_add_vertex(rope.anchor_m)
	rope_mesh.surface_end()

func _build_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 20)
	panel.size = Vector2(1100, 180)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.045, 0.06, 0.93)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 18)
	column.add_child(status)
	help = Label.new()
	help.text = "WASD move · Space jump / 3D up · Ctrl compact / 3D down · Arrows + Q/Z or RMB rotate\nB boots · T tether · R/V reel · G grab · F assist · Shift recovery brake · F2 profile · F3 gravity · Tab domain · Backspace reset"
	help.modulate = Color(0.55, 0.76, 0.8)
	help.add_theme_font_size_override("font_size", 14)
	column.add_child(help)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	for entry: Array in [["Switch domain", _toggle_domain], ["Profiles", _profile], ["Reset suit", _reset]]:
		var button := Button.new()
		button.text = str(entry[0])
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(entry[1])
		buttons.add_child(button)
