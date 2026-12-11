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
	check(view.set_quality("performance"), "Ordinary performance quality accessible")
	check(view.compositor.get_layer_records().size() == 5, "Performance quality retains every plate")
	check(view.set_quality("full"), "Full lighting quality accessible")
	check(view.set_debug_view("normal"), "Ordinary normal inspection accessible")
	check(not view.actor.visible, "Data inspection hides live actor contamination")
	check(view.set_debug_view("lit"), "Lit presentation restored")
	check(view.actor.visible, "Completed actor returns after inspection")
	check(not view.set_quality("invalid"), "Unknown quality rejected without mutation")
	check(view.quality == "full", "Rejected quality retains previous selection")
	print(JSON.stringify({"suite": "ES-004-presentation-boundary", "checks": checks, "failures": failures,
		"actual_native_initialization": true, "room_iteration": "explicit contract fixtures, not player traversal",
		"headless": DisplayServer.get_name() == "headless", "hardware_performance_accepted": false}))
	view.queue_free()
	physical.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
