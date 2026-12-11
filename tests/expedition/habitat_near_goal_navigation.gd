extends "res://tests/expedition/habitat_native_campaign.gd"
## Declared real-physics controller fixture, not a reconstruction of CI7's
## unidentified blocker. Both trials use the production astronaut/motor and
## identical static geometry; only the test driver's recovery gate differs.
## No body transform or velocity is written after each accepted initial setup.
const ACTOR_2D = preload("res://gameplay/actors/astronaut_2d.gd")
const GENERATOR = preload("res://core/world/orbital_generator.gd")
const GEOMETRY = preload("res://physics/expedition/anchorage_geometry.gd")
const START_M := Vector3(5.0, 1.2, 0.0)
const GOAL_M := Vector3(5.79, 1.1, 0.0)
const BLOCK_CENTRE_M := Vector3(5.42, 0.35, 0.0)
const BLOCK_SIZE_M := Vector2(0.08, 0.70)
const ATTEMPT_BUDGET: int = 1800
var legacy_recovery_gate: bool = true
var probe: Node
var trials: Array = []

class NativeProbe extends Node:
	var owner_physics: Node
	var target_m: Vector3
	var active: bool = false
	var observations: int = 0
	var min_dx: float = INF
	var max_dx: float = 0.0
	var max_height_m: float = 0.0
	var jump_plans: Array = []
	var first_blocker: Dictionary = {}
	var last_sample: Dictionary = {}
	func _physics_process(_delta: float) -> void:
		if not active or not is_instance_valid(owner_physics): return
		var actor: Node = owner_physics.actor
		var p: Vector3 = owner_physics.actor_position_m()
		var dx: float = absf(target_m.x - p.x)
		observations += 1
		min_dx = minf(min_dx, dx)
		max_dx = maxf(max_dx, dx)
		max_height_m = maxf(max_height_m, p.y)
		var velocity: Vector2 = actor.linear_velocity / 64.0
		last_sample = {"tick": Engine.get_physics_frames(), "position_m": [p.x, p.y, p.z],
			"horizontal_error_m": dx, "grounded": actor.grounded, "speed_m_s": velocity.length(),
			"mode": actor.session.mode}
		if bool(actor.last_plan.get("jumped", false)) and jump_plans.size() < 32:
			jump_plans.append(last_sample.duplicate(true))
		if first_blocker.is_empty():
			var feet: Vector3 = p - Vector3(0, 0.55, 0)
			var hit: Dictionary = actor._ray(feet, feet + Vector3(signf(target_m.x - p.x) * 1.2, 0, 0))
			if not hit.is_empty():
				first_blocker = {"entity_id": str(hit.collider.get_meta("entity_id", "")),
					"hit_m": [hit.position.x, hit.position.y, hit.position.z], "sample": last_sample.duplicate(true)}
	func snapshot() -> Dictionary:
		return {"observations": observations, "min_horizontal_error_m": min_dx, "max_horizontal_error_m": max_dx,
			"max_height_m": max_height_m, "accepted_native_jump_plans": jump_plans.duplicate(true),
			"first_ray_blocker": first_blocker.duplicate(true), "last_sample": last_sample.duplicate(true)}

func _run() -> void:
	suite_name = "habitat_near_goal_navigation"
	started_tick = Engine.get_physics_frames()
	for use_legacy: bool in [true, false]:
		legacy_recovery_gate = use_legacy
		stage = "legacy recovery gate" if use_legacy else "corrected recovery gate"
		if not await _install_declared_fixture(): finish(); return
		var initial: Dictionary = physical.actor.snapshot()
		probe = NativeProbe.new()
		probe.owner_physics = physical
		probe.target_m = GOAL_M
		probe.process_physics_priority = 200
		root.add_child(probe)
		probe.active = true
		var reached: bool = await move_2d(GOAL_M, ATTEMPT_BUDGET)
		probe.active = false
		var observation: Dictionary = probe.snapshot()
		var trial: Dictionary = {"legacy_gate": use_legacy, "reached_existing_arrival_predicate": reached,
			"initial_actor": initial, "final_actor": physical.actor.snapshot(), "observations": observation,
			"navigation_failure": findings.get("navigation_failure", {}).duplicate(true)}
		if use_legacy:
			check(not reached, "legacy gate cannot reach declared near-goal obstacle within unchanged 1800-attempt budget")
			check(float(observation.min_horizontal_error_m) > 0.22 and float(observation.max_horizontal_error_m) <= 0.8,
				"legacy trial remains in the unhandled (0.22, 0.8] metre band")
			check(observation.accepted_native_jump_plans.is_empty(), "legacy gate never produces an actual jump in the blind zone")
		else:
			check(reached, "corrected ordinary-input controller reaches the unchanged arrival predicate")
			check(not observation.accepted_native_jump_plans.is_empty(), "corrected recovery produces an actual native jump plan")
			var reached_position: Vector3 = physical.actor_position_m()
			var reached_velocity: Vector2 = physical.actor.linear_velocity / 64.0
			check(absf(reached_position.x - GOAL_M.x) < 0.22 and (absf(reached_position.y - GOAL_M.y) < 0.32 or GOAL_M.y < reached_position.y + 0.4) and reached_velocity.length() < 0.55,
				"measured native endpoint independently satisfies the original grounded arrival contract")
			physical.inject_input({"move": Vector3.ZERO, "brake": true})
			await ticks(30)
			var settled: Vector3 = physical.actor_position_m()
			trial["settled_position_m"] = arr(settled)
			trial["post_braking_horizontal_error_m"] = absf(settled.x - GOAL_M.x)
			# The original arrival contract permits speed below 0.55 m/s; it does
			# not promise zero subsequent braking distance. Preserve that measured
			# drift and clearance as observations after the accepted arrival.
			var radius: float = float(physical.actor.session.profile.radius_m)
			var half_segment: float = float(physical.actor.session.profile.height_m) * 0.5 - radius
			var capsule_left: float = settled.x - radius - half_segment * absf(sin(physical.actor.rotation))
			trial["post_braking_capsule_left_m"] = capsule_left
			trial["post_braking_grounded"] = physical.actor.grounded
			trial["post_braking_horizontal_clearance_m"] = capsule_left - BLOCK_CENTRE_M.x - BLOCK_SIZE_M.x * 0.5
			trial["post_braking_observation_is_acceptance_gate"] = false
		check(observation.first_ray_blocker.get("entity_id", "") == "fixture:near_goal_block", "native feet ray identifies the explicitly declared obstacle")
		check(physical.coordinator.active_authorities(physical.PLAYER) == 1, "fixture retains one actual astronaut authority")
		trials.append(trial)
		findings.erase("navigation_failure")
		probe.queue_free()
		physical.queue_free()
		await ticks(3)
		physical = null
	check(trials.size() == 2, "both unchanged-fixture trials completed")
	finish()

func _install_declared_fixture() -> bool:
	physical = Physical.new()
	var configured: Dictionary = physical.configure(GENERATOR.generate(31003), {"start_aboard": false})
	if not check(configured.get("ok", false), "production physical world configures for declared fixture"): return false
	root.add_child(physical)
	await ticks(8)
	if not check(physical.initialized, "both selected Rapier domains initialize"): return false
	var checkpoint: Dictionary = physical.capture_state()
	var initial = ACTOR_2D.new()
	initial.configure(physical.PLAYER, START_M)
	initial.sector_id = physical.INTERIOR
	checkpoint.actor = initial.snapshot()
	initial.free()
	checkpoint.location.sector_id = physical.world.roles.dock
	checkpoint.location.is_interior = true
	checkpoint.location.physics_domain = "2d"
	var installed: Dictionary = physical.restore_state(checkpoint, physical.world)
	if not check(installed.get("ok", false), "declared standing initial owner is admitted: " + str(installed)): return false
	GEOMETRY.wall(physical.interior, "fixture:near_goal_block", BLOCK_CENTRE_M, BLOCK_SIZE_M)
	physical.inject_input({"move": Vector3.ZERO, "brake": true})
	await ticks(60)
	return check(physical.actor.grounded and absf(physical.actor_position_m().x - START_M.x) < 0.01,
		"native astronaut settles on the flat floor without advancing the route")

func _navigation_recovery_active(error: Vector3) -> bool:
	return absf(error.x) > 0.8 if legacy_recovery_gate else super._navigation_recovery_active(error)

func finish() -> void:
	print("ES_EXPEDITION_NEAR_GOAL_RESULT ", JSON.stringify({"suite": suite_name, "checks": checks, "failures": failures,
		"evidence_class": "declared_initial_state_real_physics_controller_regression",
		"ci7_blocker_identity": "unknown; this fixture does not infer that identity",
		"fixture": {"initial_m": arr(START_M), "goal_m": arr(GOAL_M), "block_centre_m": arr(BLOCK_CENTRE_M),
			"block_size_m": [BLOCK_SIZE_M.x, BLOCK_SIZE_M.y], "attempt_budget": ATTEMPT_BUDGET,
			"arrival_horizontal_m": 0.22, "arrival_vertical_m": 0.32, "arrival_speed_m_s": 0.55},
		"trials": trials, "loaded_test_sha256": str(get_script().source_code).sha256_text(),
		"loaded_controller_sha256": str(get_script().get_base_script().source_code).sha256_text(),
		"backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
		"actual_ticks": Engine.get_physics_frames() - started_tick,
		"wall_elapsed_s": float(Time.get_ticks_usec() - run_started_usec) / 1000000.0, "hardware_acceptance": false}))
	quit(0 if failures.is_empty() else 1)
