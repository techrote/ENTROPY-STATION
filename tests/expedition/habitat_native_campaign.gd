extends SceneTree
## Cumulative campaign uses production physical bodies and habitat authority.
## Controllers submit ordinary bounded input. No pose, velocity, inventory,
## knowledge, gas, machine or resource state is injected to advance the route.
const Physical = preload("res://physics/expedition/expedition_physics.gd")
const Bridge = preload("res://gameplay/expedition/expedition_bridge.gd")
const Values = preload("res://gameplay/habitat/habitat_values.gd")
var physical: Node
var bridge: RefCounted
var driver: Node
var checks: int = 0
var failures: Array = []
var findings: Dictionary = {}
var stage: String = "initialization"
var started_tick: int = 0
var captures: String = ""
var view: Node = null
var frame_intervals: Array = []
var previous_frame_us: int = 0
var checkpoint_directory: String = "user://es-expedition-004-native/run-" + Crypto.new().generate_random_bytes(8).hex_encode()
var view_rejections: Array = []
var capture_index: Array = []
var loaded_view_sha256: String = ""
var screen_observations: Dictionary = {"sampled_frames": 0, "outside_frames": 0, "consecutive_outside": 0, "max_consecutive_outside": 0, "prolonged_samples": []}
var suite_name: String = "habitat_native_campaign"
var run_started_usec: int = Time.get_ticks_usec()

class HabitatDriver extends Node:
	var bridge: RefCounted
	var failure: Dictionary = {}
	func _physics_process(delta: float) -> void:
		if bridge == null or not failure.is_empty():
			return
		var result: Dictionary = bridge.advance_fixed(delta)
		if not result.ok:
			failure = result.duplicate(true)
			printerr("ES_NATIVE_HABITAT_DRIVER_FAILURE ", JSON.stringify(failure))

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-directory="):
			captures = arg.trim_prefix("--capture-directory=")
		elif arg.begins_with("--output="):
			captures = arg.trim_prefix("--output=")
	call_deferred("_run")

func _process(_delta: float) -> bool:
	if view != null and bridge != null and bridge.ready and is_instance_valid(physical):
		var submitted: Dictionary = _presentation_receipt()
		if not submitted.get("ok", false) and view_rejections.size() < 32:
			view_rejections.append({"tick": Engine.get_physics_frames(), "stage": stage, "receipt": submitted.duplicate(true)})
		elif submitted.get("ok", false) and view.actor.is_visible_in_tree():
			var projected: Vector2 = view.camera.unproject_position(view.actor.global_position)
			var inside: bool = root.get_visible_rect().has_point(projected) and not view.camera.is_position_behind(view.actor.global_position)
			screen_observations.sampled_frames += 1
			screen_observations.consecutive_outside = 0 if inside else int(screen_observations.consecutive_outside) + 1
			if not inside:
				screen_observations.outside_frames += 1
				screen_observations.max_consecutive_outside = maxi(int(screen_observations.max_consecutive_outside), int(screen_observations.consecutive_outside))
				if int(screen_observations.consecutive_outside) in [30, 120, 300] and screen_observations.prolonged_samples.size() < 32:
					screen_observations.prolonged_samples.append({"stage": stage, "tick": Engine.get_physics_frames(),
						"projected_px": [projected.x, projected.y], "physical_location": physical.location_snapshot(), "view": view.snapshot()})
		var now: int = Time.get_ticks_usec()
		if previous_frame_us > 0:
			frame_intervals.append(float(now - previous_frame_us) / 1000.0)
		previous_frame_us = now
	return false

func _presentation_receipt() -> Dictionary:
	return view.submit_state(physical.presentation_state(Engine.get_physics_interpolation_fraction()), bridge.presentation_state())

func _run() -> void:
	started_tick = Engine.get_physics_frames()
	bridge = Bridge.new()
	if not check(bridge.start().ok, "production habitat composes from exact selected donor"):
		finish(); return
	physical = Physical.new()
	findings.loaded_script_sha256 = {"campaign": str(get_script().source_code).sha256_text(),
		"bridge": str(bridge.get_script().source_code).sha256_text(), "physical": str(physical.get_script().source_code).sha256_text()}
	if not check(physical.configure(bridge.world, {"inventory_mass_kg": bridge.gameplay.inventory.mass_kg()}).ok, "geometry uses actual generated habitat world"):
		finish(); return
	root.add_child(physical)
	await ticks(10)
	if not check(physical.initialized, "selected Rapier pair initializes cumulative physical world"):
		finish(); return
	var bound: Dictionary = bridge.bind_physical(physical)
	if not check(bound.ok, "single physical explorer binds habitat: " + str(bound)):
		finish(); return
	driver = HabitatDriver.new()
	driver.bridge = bridge
	driver.process_physics_priority = 100
	root.add_child(driver)
	if not captures.is_empty():
		view = preload("res://presentation/expedition/expedition_view.gd").new()
		loaded_view_sha256 = str(view.get_script().source_code).sha256_text()
		root.add_child(view)
	await ticks(4)
	await _expedition_route()

func _expedition_route() -> void:
	check(physical.ship.occupant_id == "player:explorer", "starts aboard through actual crew payload")
	check(physical.ship.docked, "departure berth uses physical constraint")
	check(physical.coordinator.active_authorities(physical.PLAYER) == 1, "single actor authority before departure")
	if not checkpoint("approach", not OS.get_cmdline_user_args().has("--diagnostic-skip-approach-reload")):
		finish(); return
	await ticks(6)
	progress("flight")
	check(bool(physical.toggle_dock().get("accepted", false)), "departure clamp release accepted")
	physical.inject_input({"translation": Vector3.ZERO, "rotation": Vector3.ZERO})
	physical.set_guidance(true)
	var begin: int = Engine.get_physics_frames()
	while not physical.ship.docked and Engine.get_physics_frames() - begin < 2100:
		await ticks(1)
	if not check(physical.ship.docked and physical.ship.global_position.z < -25.0, "bounded thrust guidance produces actual 27 m flight and docking"):
		finish(); return
	findings.flight_end_m = arr(physical.ship.global_position)
	await ticks(25)
	await capture("01-docked-at-anchorage")
	progress("exterior EVA")
	if not check(bool(physical.exit_ship().get("accepted", false)), "physical disembark restores active astronaut"):
		finish(); return
	check(bool(physical.toggle_tether().get("accepted", false)), "tether attaches to registered exterior anchor")
	check(physical.actor.session.tether.active, "tether state is physically active")
	await ticks(12)
	physical.actor.release_tether()
	if not check(await fly_3d(physical.EXTERIOR_HATCH), "EVA thrusters reach the registered airlock"):
		finish(); return
	await ticks(30)
	if not checkpoint("eva", false):
		finish(); return
	await capture("02-exterior-airlock")
	var previous: Node = physical.actor
	var transfer: Dictionary = physical.interact()
	check(bool(transfer.get("accepted", false)), "airlock queues a generation-fenced transfer")
	await ticks(10)
	if not check(physical.actor is RigidBody2D, "actual volumetric-to-planar body transfer completes"):
		findings.transfer_events = physical.events
		finish(); return
	check(not is_instance_valid(previous), "exterior body retires after committed transfer")
	check(physical.coordinator.active_authorities(physical.PLAYER) == 1, "one body authority after airlock")
	if not await go("vestibule") or not await go("workshop"):
		finish(); return
	progress("workshop archaeology")
	if not await act("observe", "anchorage:coolant_observation") or not await act("decipher", "anchorage:coolant_observation") or not await act("salvage", "anchorage:workshop_salvage"):
		finish(); return
	check(bridge.gameplay.knowledge.has("coolant_route"), "local evidence produces actual operating knowledge")
	check(physical.source_claims.has("anchorage:workshop_salvage"), "workshop contents retire from physical source")
	check(physical.source_contents["anchorage:workshop_salvage"].is_empty(), "source container does not duplicate carried contents")
	if not checkpoint("workshop", false):
		finish(); return
	await capture("03-workshop-evidence")
	progress("older service way")
	if not await go("service_bypass") or not await act("salvage", "anchorage:bypass_salvage"):
		finish(); return
	check(bridge.gameplay.inventory.count("coolant_patch") == 1, "finite service supplies physically recovered")
	await capture("04-older-service-way")
	if not await go("workshop") or not await go("switchroom") or not await go("coolant_gallery"):
		finish(); return
	progress("coolant repair")
	if not await act("repair_coolant", "anchorage:coolant_return"):
		finish(); return
	if float(bridge.simulation.snapshot().reservoirs["anchorage:coolant_reservoir"].mass_kg) < 20.0:
		if not await act("refill_coolant", "anchorage:coolant_reservoir"):
			finish(); return
	check(not bridge.simulation.snapshot().pipes["anchorage:coolant_return"].damaged, "physical coolant leak sealed with paid sleeve")
	await capture("04b-restored-coolant-gallery")
	if not await go("switchroom"):
		finish(); return
	progress("restoring service power")
	for operation: Array in [["diagnose", "anchorage:generator"], ["replace_fuse", "anchorage:generator"], ["reset_breaker", "anchorage:service_bus"], ["restore_ventilation", "anchorage:ventilator"]]:
		if not await act(str(operation[0]), str(operation[1])):
			finish(); return
	await ticks(300)
	check(float(bridge.simulation.snapshot().machines["anchorage:generator"].output_w) > 0.0, "restored generator supplies measured output")
	if not checkpoint("restored-power", false):
		finish(); return
	if not await go("coolant_gallery") or not await go("archive"):
		finish(); return
	progress("service palimpsest")
	if not await act("observe", "anchorage:service_record") or not await act("decipher", "anchorage:service_record"):
		finish(); return
	check(bridge.gameplay.knowledge.has("vault_protocol"), "ancient operating sequence unlocks real vault admission")
	await capture("04c-archive-palimpsest")
	if not await go("machine_vault") or not await act("authenticate_security", "") or not await act("salvage", "anchorage:vault_salvage"):
		finish(); return
	check(bridge.gameplay.inventory.count("ancient_coupler") == 1, "ancient coupler recovered through single physical mass ledger")
	await capture("05-ancient-installation")
	if not await go("refuge"):
		finish(); return
	progress("establishing refuge")
	physical.inject_input({"move": Vector3.ZERO, "brake": true})
	var settled: int = Engine.get_physics_frames()
	while float(bridge.gameplay.safe_dwell_s.get("anchorage:refuge", 0.0)) < 30.0 and Engine.get_physics_frames() - settled < 15000:
		await ticks(30)
	if not check(float(bridge.gameplay.safe_dwell_s.get("anchorage:refuge", 0.0)) >= 30.0, "refuge atmosphere really remains safe for thirty seconds"):
		findings.refuge = bridge.environment()
		finish(); return
	if not await act("establish_refuge", "anchorage:refuge_slot"):
		finish(); return
	check(physical.placed_bodies.has("construction:anchorage:refuge_slot"), "paid shelter has a real attached body")
	check(bridge.completion_state().expedition_complete, "completion derives from recovered equipment and safe persistent foothold")
	findings.refuge = bridge.environment()
	findings.inventory = bridge.gameplay.inventory.snapshot()
	if not checkpoint("foothold", true):
		finish(); return
	await ticks(10)
	check(physical.placed_bodies.size() == bridge.gameplay.construction.placements.size(), "load has one physical owner per constructed installation")
	check(bridge.gameplay.knowledge.has("vault_protocol"), "persistent discoveries survive actual physical reload")
	check(physical.coordinator.active_authorities(physical.PLAYER) == 1, "actual save adoption retains exactly one astronaut")
	await capture("06-restored-foothold")
	progress("return to spacecraft")
	for alias: String in ["machine_vault", "archive", "coolant_gallery", "switchroom", "workshop", "vestibule", "dock"]:
		if not await go(alias):
			finish(); return
	if not check(await move_2d(Vector3(2.0, 1.1, 0.0)), "physical return reaches entrance airlock"):
		finish(); return
	physical.inject_input({"move": Vector3.ZERO, "brake": true})
	await ticks(35)
	check(bool(physical.interact().get("accepted", false)), "return airlock admits the real explorer")
	await ticks(12)
	if not check(physical.actor is RigidBody3D, "second actual domain transfer returns to EVA"):
		finish(); return
	var boarding: Vector3 = physical.ship.hull_point_to_world(physical.ship.model.definition.boarding_point_m)
	if not check(await fly_3d(boarding), "EVA returns recovered equipment to ship hatch"):
		finish(); return
	check(bool(physical.board_ship().get("accepted", false)), "boarding physically installs recovered crew and cargo mass")
	await ticks(10)
	check(bridge.completion_state().returned_to_ship, "returned expedition has an actual occupied spacecraft")
	checkpoint("returned", false)
	await capture("07-returned-with-knowledge")
	finish()

func ticks(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame

func fly_3d(target: Vector3, limit: int = 2100) -> bool:
	for i in range(limit):
		var error: Vector3 = target - physical.actor_position_m()
		var velocity: Vector3 = physical.actor.linear_velocity
		if error.length() < 0.18 and velocity.length() < 0.35:
			physical.inject_input({"move": Vector3.ZERO, "brake": true})
			return true
		var desired: Vector3 = error.limit_length(1.6)
		var local: Vector3 = physical.actor.global_basis.transposed() * desired / float(physical.actor.session.profile.eva_speed_m_s)
		physical.inject_input({"move": local, "rotate": Vector3.ZERO})
		await ticks(1)
	return false

func move_2d(target: Vector3, limit: int = 1800, climb: bool = false, interaction_id: String = "") -> bool:
	var stalled_ticks: int = 0
	for i in range(limit):
		if not _driver_failure().is_empty():
			return false
		if not interaction_id.is_empty():
			var source: Dictionary = physical.resource_location(interaction_id)
			if not source.is_empty():
				target = vec(source.world_position_m)
		var p: Vector3 = physical.actor_position_m()
		var error: Vector3 = target - p
		var velocity: Vector3 = Vector3(physical.actor.linear_velocity.x / 64.0, -physical.actor.linear_velocity.y / 64.0, 0.0)
		var floating: bool = physical.actor.gravity_m_s2.length_squared() < 0.01
		# Interaction goals use actual declared reach, not a fixed side of a
		# movable cache. A fixed standoff can lie behind a body or closed hatch.
		# Stop through ordinary input at 75% of gameplay reach; the action itself
		# independently validates current room, live source pose and full reach.
		if not interaction_id.is_empty() and error.length() <= Bridge.REACH_M * 0.75:
			physical.inject_input({"move": Vector3.ZERO, "brake": true})
			if velocity.length() < 0.55:
				return true
			await ticks(1)
			continue
		if absf(error.x) < 0.22 and (absf(error.y) < 0.32 or not floating and not climb and target.y < p.y + 0.4) and velocity.length() < 0.55:
			physical.inject_input({"move": Vector3.ZERO, "brake": true})
			return true
		var move: Vector3
		if floating:
			var desired: Vector3 = error.limit_length(1.55)
			var basis := Basis(Vector3.BACK, -physical.actor.rotation)
			move = basis.transposed() * desired / float(physical.actor.session.profile.eva_speed_m_s)
		else:
			move = Vector3(clampf(error.x * 0.8, -0.65, 0.65), clampf(error.y * 0.8, -1.0, 1.0) if climb else 0.0, 0)
		# A low obstacle can block the last fraction of a metre. Keep ordinary
		# recovery active until horizontal arrival, without jumping while only
		# the existing vertical/speed conditions are still settling.
		var recovery_active: bool = _navigation_recovery_active(error)
		if recovery_active and absf(velocity.x) < 0.12 and physical.actor.grounded:
			stalled_ticks += 1
		else:
			stalled_ticks = 0
		# A visible physical crate is an actual obstacle. Use the ordinary jump
		# command when blocked; never alter a body transform or velocity.
		var low_obstacle: bool = false
		if recovery_active:
			var feet_ray: Vector3 = p - Vector3(0, 0.55, 0)
			low_obstacle = not physical.actor._ray(feet_ray, feet_ray + Vector3(signf(error.x) * 1.2, 0, 0)).is_empty()
		var jump: bool = physical.actor.grounded and ((climb and error.y > 1.0 and i % 45 < 2) or (low_obstacle or stalled_ticks > 25) and i % 45 < 2)
		physical.inject_input({"move": move, "rotate": Vector3.ZERO, "jump": jump, "climb": climb})
		await ticks(1)
	findings["navigation_failure"] = {"stage": stage, "target_m": arr(target), "position_m": arr(physical.actor_position_m()), "mode": physical.actor.session.mode, "propellant_ns": physical.actor.session.propellant_ns, "location": physical.location_snapshot(), "velocity_px": str(physical.actor.linear_velocity), "last_plan": str(physical.actor.last_plan)}
	return false

func _navigation_recovery_active(error: Vector3) -> bool:
	# Preserve the original horizontal arrival boundary. The focused native
	# regression overrides this hook to reproduce the old >0.8 m gate.
	return absf(error.x) >= 0.22

func go(alias: String) -> bool:
	var target: String = str(bridge.world.roles[alias])
	progress("traverse " + alias)
	var route: Dictionary = {}
	for candidate: Dictionary in bridge.exits():
		if str(candidate.target_id) == target:
			route = candidate
	if not check(not route.is_empty(), "registered physical route to " + alias):
		return false
	var current: Dictionary = bridge.sector_by_id(bridge.current_sector_id())
	var destination: Dictionary = bridge.sector_by_id(target)
	var origin: Vector3 = vec(current.origin_m)
	var target_origin: Vector3 = vec(destination.origin_m)
	var branch: Dictionary = {}
	for shaft: Dictionary in physical.interior_layout.shafts:
		if str(shaft.connection_id) == str(route.connection_id):
			branch = shaft
	if branch.is_empty():
		var door: Dictionary = physical._doors[str(route.connection_id)]
		var sign_x: float = 1.0 if float(destination.origin_m[0]) > float(current.origin_m[0]) else -1.0
		var approach: Vector3 = vec(door.centre_m) - Vector3(sign_x * 1.5, 0.3, 0)
		if not check(await move_2d(approach), "walk to registered hatch " + alias):
			return false
		var opened: Dictionary = await _request_hatch(str(route.connection_id), true)
		if not check(opened.ok, "open live hatch " + alias + ": " + str(opened)):
			return false
		await ticks(20)
		var beyond: Vector3 = vec(door.centre_m) + Vector3(sign_x * 1.5, -0.3, 0)
		if not check(await move_2d(beyond), "cross continuous physical passage " + alias):
			return false
	else:
		# Real handhold rail is 1.35 m from shaft centre; the body climbs while
		# within its qualified 0.77 m support probe, not from empty centre space.
		var shaft_x: float = float(branch.x_m) + 0.7
		var from_y: float = float(current.origin_m[1])
		var to_y: float = float(destination.origin_m[1])
		var upwards: bool = to_y > from_y
		if not check(await move_2d(Vector3(shaft_x, from_y + 1.15, 0)), "reach real shaft base " + alias):
			return false
		if upwards:
			if not check(await move_2d(Vector3(shaft_x, float(branch.boundary_y_m) - 1.5, 0), 2200, true), "climb or thrust to shaft pressure door " + alias):
				return false
		var opened: Dictionary = await _request_hatch(str(route.connection_id), true)
		if not check(opened.ok, "open actual branch aperture " + alias + ": " + str(opened)):
			return false
		var landing_y: float = to_y + 1.15
		if target == str(branch.main_sector_id) and from_y > 0.0:
			landing_y = float(branch.boundary_y_m) - 1.5
		var landing: Vector3 = Vector3(shaft_x, landing_y, 0)
		if not check(await move_2d(landing, 2400, true), "physical vertical traversal " + alias):
			return false
	await ticks(4)
	if not check(bridge.current_sector_id() == target and bridge.gameplay.player.sector_id == target, "observed body membership agrees after " + alias):
		return false
	var closed: Dictionary = await _request_hatch(str(route.connection_id), false)
	# Branch controls exist at both authored landing anchors. If the real body
	# is not at that panel yet, approach it physically before operating it.
	if not closed.ok and not branch.is_empty():
		var anchor: Array = route.a_anchor_m if str(route.a) == target else route.b_anchor_m
		if await move_2d(target_origin + vec(anchor), 2200, true):
			closed = await _request_hatch(str(route.connection_id), false)
	if not check(closed.ok, "reseal actual route " + alias + ": " + str(closed)):
		return false
	if not branch.is_empty() and target == str(branch.main_sector_id):
		if not check(await move_2d(Vector3(float(branch.x_m) + 0.7, target_origin.y + 1.15, 0), 2400, true), "descend physical handholds to main deck " + alias):
			return false
	return _driver_failure().is_empty()

func act(action: String, target: String, params: Dictionary = {}) -> bool:
	var point: Dictionary = {}
	for row: Dictionary in bridge.interaction_points():
		if str(row.id) == target:
			point = row
	if point.is_empty():
		for row: Dictionary in bridge.interaction_points():
			if str(row.kind) == "service":
				point = row
	if not check(not point.is_empty(), "interaction anchor exists for " + action):
		return false
	var target_position: Vector3 = vec(point.world_position_m)
	if not check(await move_2d(target_position, 1800, false, str(point.id)), "physical approach within declared reach to " + action):
		return false
	var issued_tick: int = Engine.get_physics_frames()
	var receipt: Dictionary = await _perform_field(action, target, params)
	if not receipt.get("ok", false):
		_capture_field_refusal(action, target, target_position, issued_tick, receipt)
	if not check(receipt.ok, "confirmed operation " + action + ": " + str(receipt)):
		return false
	check(absf(physical.inventory_mass_kg - bridge.gameplay.inventory.mass_kg()) < 0.00001, "single inventory mass after " + action)
	return true

func _capture_field_refusal(action: String, target: String, target_m: Vector3, issued_tick: int, receipt: Dictionary) -> void:
	# This witness preserves the failed assertion and never retries the action.
	# Its query is a later read-only observation, not the original contact.
	var witness: Dictionary = {"action": action, "target": target, "stage": stage,
		"command_issued_tick": issued_tick, "receipt_observed_tick": Engine.get_physics_frames(),
		"receipt": receipt.duplicate(true), "navigation_target_m": arr(target_m),
		"physical_snapshot": physical.capture_state(), "location": physical.location_snapshot(),
		"inventory": bridge.gameplay.inventory.snapshot(), "construction": bridge.gameplay.construction.snapshot()}
	if action in ["construct", "establish_refuge"] and physical.actor is RigidBody2D:
		var query := PhysicsShapeQueryParameters2D.new()
		var box := RectangleShape2D.new()
		box.size = Vector2(0.55, 0.55) * 64.0
		query.shape = box
		query.transform = Transform2D(0, Vector2(target_m.x, -target_m.y) * 64.0)
		query.collision_mask = 7
		var observed_tick: int = Engine.get_physics_frames()
		var hits: Array = physical.interior.get_world_2d().direct_space_state.intersect_shape(query, 8)
		var observed: Array = []
		for hit: Dictionary in hits:
			var collider: Object = hit.get("collider")
			var row: Dictionary = {"instance_id": hit.get("collider_id", 0), "shape_index": hit.get("shape", -1)}
			if is_instance_valid(collider) and collider is Node:
				row["node_path"] = str(collider.get_path())
				row["entity_id"] = physical.PLAYER if collider == physical.actor else str(collider.get_meta("entity_id", ""))
				if collider is Node2D:
					row["world_position_m"] = [collider.global_position.x / 64.0, -collider.global_position.y / 64.0, 0.0]
					row["rotation_rad"] = collider.global_rotation
				if collider is CollisionObject2D:
					row["collision_layer"] = collider.collision_layer
					row["collision_mask"] = collider.collision_mask
			observed.append(row)
		witness["placement_query_observation"] = {"tick": observed_tick,
			"timing": "read-only repeat after the refusal; not the original exact contact",
			"centre_m": arr(target_m), "size_m": [0.55, 0.55], "collision_mask": 7,
			"max_results": 8, "hits": observed}
	if not findings.has("field_refusals"): findings["field_refusals"] = []
	if findings.field_refusals.size() < 4: findings.field_refusals.append(witness)

func _driver_failure() -> Dictionary:
	return driver.failure if driver != null else {}

func _request_hatch(connection_id: String, opened: bool) -> Dictionary:
	return bridge.set_hatch(connection_id, opened)

func _perform_field(action: String, target: String, params: Dictionary) -> Dictionary:
	return bridge.perform(action, target, params)

func _restore_checkpoint(path: String) -> Dictionary:
	var restored: Dictionary = bridge.load_from(path)
	if restored.get("ok", false) and view != null: view.reset_session()
	return restored

func checkpoint(label: String, reload: bool) -> bool:
	var path: String = checkpoint_directory.path_join(label + ".json")
	findings.checkpoint_directory = checkpoint_directory
	if not findings.has("checkpoints"): findings.checkpoints = {}
	findings.checkpoints[label] = path
	for suffix: String in ["", ".previous", ".pending", ".previous.pending"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	var saved: Dictionary = bridge.save_to(path)
	if not check(saved.ok, "actual disk save " + label + ": " + str(saved)):
		return false
	if reload:
		var identity: String = str(physical.actor.entity_id)
		var generation: int = physical.actor.generation
		var restored: Dictionary = _restore_checkpoint(path)
		if not check(restored.ok, "actual physical reload " + label + ": " + str(restored)):
			return false
		check(physical.actor.entity_id == identity and physical.actor.generation > generation, "reload preserves identity and fences retired generation " + label)
	return true

func capture(label: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(captures)
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(captures.path_join(label + ".png")) == OK, "actual rendered capture " + label)
	capture_index.append({"label": label, "file": label + ".png", "tick": Engine.get_physics_frames(), "stage": stage,
		"physical_location": physical.location_snapshot(), "canonical_actor": physical.coordinator.snapshot(physical.PLAYER),
		"view": view.snapshot(), "loaded_view_sha256": loaded_view_sha256, "screen_observations": screen_observations.duplicate(true)})
	var index_file = FileAccess.open(captures.path_join("campaign-captures.json"), FileAccess.WRITE)
	if index_file != null:
		index_file.store_string(JSON.stringify({"schema_version": 1, "scope": "Actual production native route and submitted presentation snapshots", "captures": capture_index, "view_rejections": view_rejections, "hardware_acceptance": false}, "\t"))
		index_file.close()

func progress(label: String) -> void:
	stage = label
	print("ES_NATIVE_HABITAT_PROGRESS ", label, " tick=", Engine.get_physics_frames(), " elapsed_s=", bridge.elapsed_s)

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
		printerr("ES_NATIVE_HABITAT_FAIL ", label)
	return value

func finish() -> void:
	if view != null:
		check(view_rejections.is_empty(), "every rendered campaign snapshot accepted by production view: " + str(view_rejections))
		findings.view_rejections = view_rejections.duplicate(true)
		findings.loaded_view_sha256 = loaded_view_sha256
		findings.screen_observations = screen_observations.duplicate(true)
	if driver != null:
		check(_driver_failure().is_empty(), "coupled driver has no rejected crossing or interval: " + str(_driver_failure()))
	if physical != null:
		findings.physical_ledger = physical.ledger.duplicate(true)
		findings.physical_receipts = physical.physical_receipts.slice(maxi(0, physical.physical_receipts.size() - 12)).duplicate(true)
		findings.compartment_receipts = physical.compartment_receipts.duplicate(true)
		findings.final_position_m = arr(physical.actor_position_m())
	if bridge != null and bridge.ready:
		findings.completion = bridge.completion_state()
		findings.elapsed_s = bridge.elapsed_s
		findings.conservation = bridge.simulation.balance()
		findings.last_events = bridge.events.slice(maxi(0, bridge.events.size() - 8)).duplicate(true)
	findings.stage = stage
	findings.diagnostic_skipped_approach_reload = OS.get_cmdline_user_args().has("--diagnostic-skip-approach-reload")
	findings.actual_physics_ticks = Engine.get_physics_frames() - started_tick
	findings.wall_elapsed_s = float(Time.get_ticks_usec() - run_started_usec) / 1000000.0
	if not frame_intervals.is_empty():
		frame_intervals.sort()
		findings.presentation = {"frames": frame_intervals.size(), "p50_ms": frame_intervals[int((frame_intervals.size() - 1) * 0.5)],
			"p95_ms": frame_intervals[int((frame_intervals.size() - 1) * 0.95)], "p99_ms": frame_intervals[int((frame_intervals.size() - 1) * 0.99)],
			"adapter": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method()}
	print("ES_EXPEDITION_HABITAT_NATIVE_RESULT ", JSON.stringify({"suite": suite_name, "checks": checks, "failures": failures,
		"backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(), "findings": findings,
		"hardware_owner_acceptance": false, "evidence_scope": "actual production physical body plus habitat route; headless" if captures.is_empty() else "actual production route and rendered viewport; uncontrolled host"}))
	quit(0 if failures.is_empty() else 1)

static func arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
