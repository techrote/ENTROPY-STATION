extends SceneTree
## Read-only boundary fixtures plus a real native physical/habitat initialization.
## Authored-sector fixture iteration is not a claimed player traversal.
const Registration = preload("res://presentation/expedition/registration.gd")
const View = preload("res://presentation/expedition/expedition_view.gd")
const Physics = preload("res://physics/expedition/expedition_physics.gd")
const Bridge = preload("res://gameplay/expedition/expedition_bridge.gd")
const Generator = preload("res://core/world/orbital_generator.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func _run() -> void:
	var bridge = Bridge.new()
	check(bool(bridge.start().ok), "Actual habitat starts")
	var physical = Physics.new()
	check(bool(physical.configure(bridge.world, {"start_aboard": true, "inventory_mass_kg": bridge.gameplay.inventory.mass_kg()}).ok), "Physical configuration validates real world")
	root.add_child(physical)
	for index in range(5):
		await physics_frame
	check(physical.initialized, "Actual Rapier pair owns physical expedition")
	check(bool(bridge.bind_physical(physical).ok), "One physical actor binds habitat")
	var view = View.new()
	root.add_child(view)
	var actual: Dictionary = physical.presentation_state(1.0)
	actual.sequence = actual.tick
	actual.layout = physical.layout_snapshot()
	var before: Dictionary = physical.capture_state()
	var receipt: Dictionary = view.submit_state(actual, bridge.presentation_state())
	check(bool(receipt.ok), "Actual cumulative snapshot presents")
	check(view.snapshot().environment_id == "es:orbital_approach", "Actual departure uses selected exterior artwork")
	check(view.snapshot().ship.bound_actuators == 24, "Every actual physical actuator has a nozzle binding")
	check(not view.snapshot().fixture_motion, "No autonomous exhibition motion")
	check(not view.snapshot().physical_authority, "View owns no simulation authority")
	check(view.compositor.get_layer_records().size() == 5, "All five original selected layers retained")
	var after: Dictionary = physical.capture_state()
	check(before == after, "Presentation read does not mutate physical owner")
	var p: Vector3 = Registration.position_of(actual.ship)
	var display_frame: Transform3D = Registration.resolve(actual, bridge.presentation_state()).frame
	var mapped: Dictionary = Registration.map_record(actual.ship, display_frame)
	check((display_frame.affine_inverse() * Registration.position_of(mapped)).distance_to(p) < 0.00001, "Rigid ship frame round-trips canonical metres")
	check(Registration.position_of(actual.ship).distance_to(p) < 0.000001, "Mapping leaves caller record immutable")
	var position_before: Vector3 = view.ship.position
	view.ship.advance_presentation(0.4)
	var held: Vector3 = view.ship.position
	view.ship.advance_presentation(0.4)
	check(view.ship.position.distance_to(held) < 0.000001, "Missing snapshots hold completed ship pose")
	var stale: Dictionary = actual.duplicate(true)
	stale.tick = maxi(0, int(actual.tick) - 1)
	stale.sequence = maxi(0, int(actual.sequence) - 1)
	check(not bool(view.submit_state(stale, bridge.presentation_state()).ok), "Stale cumulative physical packet rejected")
	var invalid: Dictionary = actual.duplicate(true)
	invalid.tick = int(actual.tick) + 1
	invalid.sequence = int(actual.sequence) + 1
	invalid.actor_record.pose_m.quaternion_xyzw = [0.0, 0.0, 0.0, 2.0]
	check(not bool(view.submit_state(invalid, bridge.presentation_state()).ok), "Invalid physical rotation rejected before view mapping can normalize it")
	check(int(view.snapshot().tick) == int(actual.tick), "Rejected pose leaves last completed frame fence intact")
	invalid.actor_record = {}
	check(not bool(view.submit_state(invalid, bridge.presentation_state()).ok), "Missing real explorer is a critical presentation rejection")
	var recovered: Dictionary = actual.duplicate(true)
	recovered.tick = int(actual.tick) + 2
	recovered.sequence = int(actual.sequence) + 2
	check(bool(view.submit_state(recovered, bridge.presentation_state()).ok), "Valid completed state recovers after rejected malformed record")
	check(str(view.snapshot().last_error).is_empty(), "Recovered presentation clears its current error")
	check(view.snapshot().physical_cargo == 1, "Exterior only presents cargo in the actual 3D domain")
	# Explicit contract fixture: completed positions stand in each authored room.
	# It never submits a command to the native actor or counts as traversal proof.
	var world: Dictionary = bridge.world
	var synthetic_tick: int = int(actual.tick) + 20
	var expected: Dictionary = {}
	for room: Dictionary in world.sectors:
		var origin: Vector3 = Registration.vector3(room.origin_m)
		var pos: Vector3 = origin + Vector3(float(room.extent_m[0]) * 0.5, 0.9, 0.0)
		var record: Dictionary = {"schema_version": 1, "entity_id": "contract-fixture:explorer", "sector_id": "contract-fixture:interior", "generation": synthetic_tick,
			"physics_domain": "2d", "pose_m": {"position_xyz": Registration.array3(pos), "quaternion_xyzw": [0, 0, 0, 1]},
			"linear_velocity_m_s": [0, 0, 0], "state": {"grounded": true}}
		var fixture: Dictionary = {"tick": synthetic_tick, "sequence": synthetic_tick, "actor_record": record, "control_mode": "interior",
			"location": {"sector_id": room.id}, "layout": actual.layout, "hatches": actual.hatches}
		var habitat: Dictionary = bridge.presentation_state()
		habitat.current_sector_id = room.id
		habitat.interaction_points = []
		var registered: Dictionary = Registration.resolve(fixture, habitat)
		check(bool(registered.ok), "Physical room has explicit art registration: " + str(room.alias))
		check(absf((registered.frame * pos).y - (Registration.FLOOR_Y + 0.9)) < 0.00001, "Physical foot/floor alignment: " + str(room.alias))
		view.reset_session()
		check(actual.has("layout") and habitat.has("simulation"), "Presentation reset retains caller snapshot ownership: " + str(room.alias))
		check(bool(view.submit_state(fixture, habitat).ok), "Selected room plate and completed pose load: " + str(room.alias))
		check(view.compositor.get_layer_records().size() == 5, "Source layer count retained: " + str(room.alias))
		expected[view.snapshot().environment_id] = true
		synthetic_tick += 1
	check(expected.size() == 5, "All five original visual environments mapped to real world roles")
	# A real lower-shaft membership cut occurs near the main floor, fourteen
	# metres above the scar floor. Check the FIRST view, before easing can hide
	# an incorrect baseline camera. This remains an explicit boundary fixture.
	var scar_hatch: Dictionary = {}
	for hatch: Dictionary in actual.hatches:
		if str(hatch.id).ends_with("scar_access"):
			scar_hatch = hatch
	var shaft_position: Vector3 = Registration.vector3(scar_hatch.centre_m) + Vector3(0.7, -0.4, 0.0)
	var shaft_record: Dictionary = actual.actor_record.duplicate(true)
	shaft_record.physics_domain = "2d"
	shaft_record.generation = synthetic_tick
	shaft_record.pose_m = {"position_xyz": Registration.array3(shaft_position), "quaternion_xyzw": [0, 0, 0, 1]}
	var shaft_frame: Dictionary = {"tick": synthetic_tick, "sequence": synthetic_tick, "actor_record": shaft_record, "control_mode": "interior",
		"location": {"sector_id": world.roles.scar}, "layout": actual.layout, "hatches": actual.hatches}
	var shaft_habitat: Dictionary = bridge.presentation_state()
	shaft_habitat.current_sector_id = world.roles.scar
	shaft_habitat.interaction_points = []
	view.reset_session()
	check(bool(view.submit_state(shaft_frame, shaft_habitat).ok), "Completed lower-shaft cut is accepted before the first display frame")
	var display_position: Vector3 = Registration.resolve(shaft_frame, shaft_habitat).frame * shaft_position
	var screen_point: Vector2 = view.camera.unproject_position(display_position)
	check(root.get_visible_rect().has_point(screen_point) and not view.camera.is_position_behind(display_position), "First lower-shaft frame keeps the actual explorer inside the viewport")
	check(view.set_quality("performance"), "Ordinary performance quality accessible")
	check(view.compositor.get_layer_records().size() == 5, "Performance quality retains every plate")
	check(view.set_quality("full"), "Full lighting quality accessible")
	check(view.set_debug_view("normal"), "Ordinary normal inspection accessible")
	check(not view.actor.visible, "Data inspection hides live actor contamination")
	check(view.set_debug_view("lit"), "Lit presentation restored")
	check(view.actor.visible, "Completed actor returns after inspection")
	check(not view.set_quality("invalid"), "Unknown quality rejected without mutation")
	check(view.quality == "full", "Rejected quality retains previous selection")
	# Causal regression for the donor's actual fire schema: stored fuel must
	# never be relabelled as smoke by a presentation default for a missing key.
	var haze_room: String = str(view.snapshot().sector_id)
	var unlit: Dictionary = {"simulation": {"tick": 9001, "compartments": {haze_room: {"pressure_pa": 50000.0, "gas_mol": {"O2": 20.0, "N2": 80.0}}},
		"fires": {"contract-fire": {"compartment_id": haze_room, "fuel_kg": 10.0, "ignited": false, "last_heat_w": 0.0}}}}
	view._refresh_habitat(unlit, true)
	check(float(view.snapshot().habitat.smoke_display_fraction) == 0.0, "Unlit stored fuel produces no invented smoke")
	var burning: Dictionary = unlit.duplicate(true)
	burning.simulation.tick = 9002
	burning.simulation.fires["contract-fire"].ignited = true
	burning.simulation.fires["contract-fire"].last_heat_w = 3000.0
	view._refresh_habitat(burning, true)
	check(float(view.snapshot().habitat.smoke_display_fraction) > 0.0, "Completed combustion heat drives visible haze")
	print(JSON.stringify({"suite": "ES-004-presentation-boundary", "checks": checks, "failures": failures,
		"actual_native_initialization": true, "room_iteration": "explicit contract fixtures, not player traversal",
		"headless": DisplayServer.get_name() == "headless", "hardware_performance_accepted": false}))
	view.queue_free()
	physical.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
