extends SceneTree
const Actor2 = preload("res://gameplay/actors/astronaut_2d.gd")
const InputBridge = preload("res://gameplay/actors/actor_input.gd")
var checks: int = 0
var failures: int = 0
var retained_failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		retained_failures.append(message)
		push_error(message)

func _step(frames: int) -> void:
	var start: int = Engine.get_physics_frames()
	while Engine.get_physics_frames() - start < frames:
		await physics_frame
		await process_frame

func _run() -> void:
	var scene = load("res://scenes/laboratories/physical/actors_lab.tscn").instantiate()
	root.add_child(scene)
	await _step(8)
	var backend2: String = PhysicsServer2D.get_class()
	var backend3: String = PhysicsServer3D.get_class()
	_check(backend2 == "RapierPhysicsServer2D" and backend3 == "RapierPhysicsServer3D", "Actual Rapier backends required")
	_check(scene.actor2.authority_active and not scene.actor3.authority_active, "Initial planar laboratory is active")
	_check(scene.actor2.entity_id != scene.actor3.entity_id, "Supplementary laboratory actors have independent identities")
	_check(InputMap.has_action("es_actor_left") and InputMap.has_action("es_actor_tether"), "Runtime bindings installed")
	var roll := InputEventJoypadButton.new()
	roll.device = 0
	roll.button_index = JOY_BUTTON_DPAD_LEFT
	roll.pressed = true
	Input.parse_input_event(roll)
	Input.flush_buffered_events()
	var left_command: Dictionary = InputBridge.sample("3d", Engine.get_physics_frames(), scene.actor3.generation)
	_check(float(left_command.rotate.z) > 0.5, "Controller left D-pad produces positive roll authority")
	roll.pressed = false
	Input.parse_input_event(roll)
	Input.flush_buffered_events()
	roll = InputEventJoypadButton.new()
	roll.device = 0
	roll.button_index = JOY_BUTTON_DPAD_RIGHT
	roll.pressed = true
	Input.parse_input_event(roll)
	Input.flush_buffered_events()
	var right_command: Dictionary = InputBridge.sample("3d", Engine.get_physics_frames(), scene.actor3.generation)
	_check(float(right_command.rotate.z) < -0.5, "Controller right D-pad produces negative roll authority")
	roll.pressed = false
	Input.parse_input_event(roll)
	Input.flush_buffered_events()
	scene._tether()
	await _step(3)
	_check(scene.actor2.tether_render_state().active, "Planar laboratory anchors reachable")
	scene._tether()
	scene._switch("3d")
	await _step(4)
	_check(scene.actor3.authority_active and not scene.actor2.authority_active, "Volumetric laboratory owns its independent actor")
	scene._tether()
	await _step(3)
	_check(scene.actor3.tether_render_state().active and scene.rope_mesh.get_surface_count() == 1, "Volumetric cable presentation follows physical anchor")
	scene._grab()
	_check(scene._grabbed3, "Nearby volumetric cargo can be handled")
	var previous: String = scene.actor3.session.profile.id
	scene._profile()
	_check(scene.actor3.session.profile.id != previous, "Control profile remains accessible")
	scene._reset()
	await _step(3)
	_check(not scene.actor3.has_active_constraints(), "Laboratory reset releases active equipment")
	_check(scene.actor3.global_position.is_finite(), "Laboratory actor remains finite")
	scene.gravity_mode = 2
	await _step(3)
	var before2: Vector3 = Actor2.canonical(scene.cargo2[2].linear_velocity)
	var before3: Vector3 = scene.cargo3[2].linear_velocity
	var gravity_start: int = Engine.get_physics_frames()
	await _step(16)
	var actual_seconds: float = float(Engine.get_physics_frames() - gravity_start) / float(Engine.physics_ticks_per_second)
	var delta2: Vector3 = Actor2.canonical(scene.cargo2[2].linear_velocity) - before2
	var delta3: Vector3 = scene.cargo3[2].linear_velocity - before3
	_check(absf(delta2.x + 4.0 * actual_seconds) < 0.03, "Planar cargo follows selected sideways field at actual fixed ticks")
	_check(absf(delta3.y + 2.0 * actual_seconds) < 0.03, "Volumetric cargo follows selected local field at actual fixed ticks")
	scene.queue_free()
	await process_frame
	print("ES_PHYSICAL_RESULT " + JSON.stringify({"suite": "actors_lab", "checks": checks,
		"failures": failures, "retained_failures": retained_failures,
		"backend_2d": backend2, "backend_3d": backend3,
		"evidence_class": "headless_functional_no_visual_or_hardware_acceptance"}))
	quit(0 if failures == 0 else 1)
