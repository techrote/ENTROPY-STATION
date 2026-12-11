extends "res://tests/expedition/habitat_native_campaign.gd"
## Optional lower scar route. Uses the same production physical owners and
## bounded command driver as the main campaign. No actor/environment edits.
## An optional --checkpoint=<real saved foothold> replaces the repeated flight
## setup, and its exact file hash is retained in the result.

var checkpoint_source: String = ""
var observe_progress: bool = false
var next_observation_us: int = 0

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--checkpoint="):
			checkpoint_source = arg.trim_prefix("--checkpoint=")
		elif arg == "--observe-progress":
			observe_progress = true
	super._initialize()

func _process(delta: float) -> bool:
	var result: bool = super._process(delta)
	if observe_progress and physical != null and physical.initialized and Time.get_ticks_usec() >= next_observation_us:
		next_observation_us = Time.get_ticks_usec() + 5000000
		print("ES_SCAR_OBSERVATION ", JSON.stringify({"stage": stage, "tick": Engine.get_physics_frames(), "tree_paused": paused,
			"elapsed_s": bridge.elapsed_s, "pending_s": bridge.pending_s, "position_m": arr(physical.actor_position_m()),
			"actor_mode": physical.actor.session.mode, "docked": physical.ship.docked, "driver_failure": driver.failure if driver != null else {}}))
	return result

func _run() -> void:
	started_tick = Engine.get_physics_frames()
	bridge = Bridge.new()
	if not check(bridge.start().ok, "production habitat starts for optional lower route"):
		finish(); return
	physical = Physical.new()
	findings.loaded_script_sha256 = {"scar_route": str(get_script().source_code).sha256_text(),
		"bridge": str(bridge.get_script().source_code).sha256_text(), "physical": str(physical.get_script().source_code).sha256_text()}
	var base_script: Script = load("res://tests/expedition/habitat_native_campaign.gd")
	findings.loaded_script_sha256.base_campaign = base_script.source_code.sha256_text()
	if not check(physical.configure(bridge.world, {"inventory_mass_kg": bridge.gameplay.inventory.mass_kg()}).ok, "scar uses the generated physical topology"):
		finish(); return
	root.add_child(physical)
	await ticks(10)
	if not check(physical.initialized, "selected native physical pair initializes") or not check(bridge.bind_physical(physical).ok, "single physical explorer binds live habitat"):
		finish(); return
	driver = HabitatDriver.new()
	driver.bridge = bridge
	driver.process_physics_priority = 100
	root.add_child(driver)
	if not captures.is_empty():
		view = preload("res://presentation/expedition/expedition_view.gd").new()
		loaded_view_sha256 = str(view.get_script().source_code).sha256_text()
		root.add_child(view)
		findings.presentation_dependencies_sha256 = {}
		for path: String in ["registration.gd", "registered_props.gd", "expedition_actor.gd", "expedition_ship.gd"]:
			var dependency: Script = load("res://presentation/expedition/" + path)
			findings.presentation_dependencies_sha256[path] = dependency.source_code.sha256_text()
		for path: String in ["occluded_silhouette.gdshader", "deck_metal.gdshader"]:
			var dependency: Shader = load("res://presentation/expedition/" + path)
			findings.presentation_dependencies_sha256[path] = dependency.code.sha256_text()
	await ticks(4)
	if not checkpoint_source.is_empty():
		if not check(FileAccess.file_exists(checkpoint_source), "declared real foothold checkpoint exists"):
			finish(); return
		findings.setup = {"mode": "load a real completed campaign foothold", "file": checkpoint_source, "sha256": FileAccess.get_sha256(checkpoint_source)}
		var restored: Dictionary = bridge.load_from(checkpoint_source)
		if not check(restored.ok, "complete physical and habitat save is adopted: " + str(restored)):
			finish(); return
		if view != null: view.reset_session()
		await ticks(12)
		if not check(bridge.current_sector_id() == bridge.world.roles.refuge and physical.actor is RigidBody2D, "loaded setup is the actual established refuge"):
			finish(); return
		await capture("00-actual-loaded-foothold")
		for alias: String in ["machine_vault", "archive", "coolant_gallery"]:
			if not await go(alias): finish(); return
	else:
		findings.setup = {"mode": "fresh expedition and actual flight/EVA/boarding route"}
		progress("actual flight from departure clamp")
		if not check(bool(physical.toggle_dock().get("accepted", false)), "real departure clamp releases"):
			finish(); return
		physical.inject_input({"translation": Vector3.ZERO, "rotation": Vector3.ZERO})
		physical.set_guidance(true)
		var begin: int = Engine.get_physics_frames()
		while not physical.ship.docked and Engine.get_physics_frames() - begin < 2100:
			await ticks(1)
		if not check(physical.ship.docked and physical.ship.global_position.z < -25.0, "actual thrust and docking reaches the orbital"):
			finish(); return
		await ticks(25)
		progress("actual disembarkation and exterior EVA")
		if not check(bool(physical.exit_ship().get("accepted", false)), "actual disembark activates physical astronaut"):
			finish(); return
		if not check(await fly_3d(physical.EXTERIOR_HATCH), "real EVA reaches the airlock"):
			finish(); return
		await ticks(30)
		progress("physical airlock boarding")
		if not check(bool(physical.interact().get("accepted", false)), "physical airlock transfer is admitted"):
			finish(); return
		await ticks(10)
		if not check(physical.actor is RigidBody2D, "one real planar body owns interior traversal"):
			finish(); return
		for alias: String in ["vestibule", "workshop", "switchroom", "coolant_gallery"]:
			if not await go(alias): finish(); return
			if alias == "workshop": await capture("00b-actual-workshop-labels")
	await capture("01-coolant-before-lower-route")
	findings.before = {"location": physical.location_snapshot(), "survival": bridge.gameplay.survival.snapshot(), "environment": bridge.environment()}
	if not await go("scar"):
		findings.refused_scar_exits = bridge.exits()
		findings.actual_hatches = physical.layout_snapshot().hatches
		finish(); return
	check(bridge.current_sector_id() == bridge.world.roles.scar, "actual descent enters the tenth compartment")
	check(physical.coordinator.active_authorities(physical.PLAYER) == 1, "scar traversal retains one physical actor")
	await capture("02-scar-entry")
	var oxygen_before: float = float(bridge.gameplay.survival.state.oxygen_mol)
	await ticks(180)
	check(float(bridge.gameplay.survival.state.oxygen_mol) < oxygen_before, "hazard exposure consumes actual finite suit oxygen")
	check(float(bridge.environment().oxygen_partial_pa) < 16000.0, "scar atmosphere requires the operating suit")
	check(float(bridge.gameplay.survival.state.health) > 0.0, "protected exposure remains recoverable")
	var metal_before: int = int(bridge.gameplay.inventory.count("metal"))
	if not await act("salvage", "anchorage:scar_salvage"):
		finish(); return
	check(bridge.gameplay.inventory.count("metal") == metal_before + 3, "optional salvage pays exactly the real container contents")
	check(physical.source_claims.has("anchorage:scar_salvage"), "scar physical source retires its recovered contents")
	var aperture: Dictionary = physical.layout_snapshot().apertures[0]
	var near_breach: Vector3 = vec(aperture.centre_m) - Vector3(1.3, 0.3, 0.0)
	if not check(await move_2d(near_breach), "physical explorer reaches the registered gas aperture"):
		finish(); return
	await ticks(20)
	findings.exposure = {"location": physical.location_snapshot(), "survival": bridge.gameplay.survival.snapshot(), "environment": bridge.environment(),
		"aperture": aperture, "pressure_receipts": physical.physical_receipts.slice(maxi(0, physical.physical_receipts.size() - 12))}
	await capture("03-registered-breach-and-salvage")
	if not checkpoint("optional-scar", true):
		finish(); return
	await ticks(12)
	check(physical.source_claims.has("anchorage:scar_salvage"), "scar recovery survives real save adoption")
	if not await go("coolant_gallery"):
		finish(); return
	check(bridge.current_sector_id() == bridge.world.roles.coolant_gallery, "real handhold ascent returns to the maintenance route")
	check(float(bridge.gameplay.survival.state.health) > 0.0, "explorer survives the optional branch and returns")
	check(absf(physical.inventory_mass_kg - bridge.gameplay.inventory.mass_kg()) < 0.00001, "physical and finite inventory mass agree after return")
	findings.after = {"location": physical.location_snapshot(), "survival": bridge.gameplay.survival.snapshot(), "environment": bridge.environment()}
	await capture("04-recovered-on-main-deck")
	finish()

func go(alias: String) -> bool:
	var target: String = str(bridge.world.roles[alias])
	var route: Dictionary = {}
	for candidate: Dictionary in bridge.exits():
		if str(candidate.target_id) == target:
			route = candidate
	if route.is_empty() or not str(route.connection_id).ends_with("scar_access"):
		return await super.go(alias)
	progress("traverse physical scar aperture to " + alias)
	var current: Dictionary = bridge.sector_by_id(bridge.current_sector_id())
	var destination: Dictionary = bridge.sector_by_id(target)
	var shaft: Dictionary = {}
	for candidate: Dictionary in physical.interior_layout.shafts:
		if str(candidate.connection_id) == str(route.connection_id):
			shaft = candidate
	if not check(not shaft.is_empty(), "scar uses its registered physical handhold shaft"):
		return false
	if not check(route.get("control_mount_source", "") == "registered_physical_hatch_frame", "scar pressure controls share the actual aperture frame"):
		return false
	var shaft_x: float = float(shaft.x_m) + 0.7
	var boundary_y: float = float(shaft.boundary_y_m)
	var upward: bool = float(destination.origin_m[1]) > float(current.origin_m[1])
	if not check(await move_2d(Vector3(shaft_x, float(current.origin_m[1]) + 1.15, 0)), "reach the scar handhold rail from " + str(current.id)):
		return false
	if upward and not check(await move_2d(Vector3(shaft_x, boundary_y - 1.5, 0), 2600, true), "climb real scar handholds to the pressure frame"):
		return false
	# Keep the ordinary static handhold engaged while operating its hatch.
	# Releasing it during render-coupled waits lets gravity pull the actor back
	# into the aperture; the physical occupied-aperture guard correctly refuses.
	physical.inject_input({"move": Vector3.ZERO, "rotate": Vector3.ZERO, "climb": true, "brake": true})
	var opened: Dictionary = bridge.set_hatch(str(route.connection_id), true)
	if not check(opened.ok, "open scar aperture within original control reach: " + str(opened)):
		return false
	await ticks(20)
	# Cross only far enough for the complete body to clear the physical plate.
	# The real control is on this frame; reseal here before continuing 14 m.
	var far_y: float = boundary_y + (1.5 if upward else -1.5)
	if not check(await move_2d(Vector3(shaft_x, far_y, 0), 2600, true), "cross the actual scar aperture with ordinary physical commands"):
		return false
	physical.inject_input({"move": Vector3.ZERO, "rotate": Vector3.ZERO, "climb": true, "brake": true})
	await ticks(4)
	if not check(bridge.current_sector_id() == target and bridge.gameplay.player.sector_id == target, "actual body membership crosses to " + alias):
		return false
	var closed: Dictionary = bridge.set_hatch(str(route.connection_id), false)
	if not check(closed.ok, "reseal scar aperture before leaving its control reach: " + str(closed)):
		return false
	if not check(await move_2d(Vector3(shaft_x, float(destination.origin_m[1]) + 1.15, 0), 2600, true), "follow real scar handholds to the destination floor"):
		return false
	return driver.failure.is_empty()

func finish() -> void:
	if driver != null:
		check(driver.failure.is_empty(), "coupled optional route driver has no rejected interval: " + str(driver.failure))
	check(view_rejections.is_empty(), "completed-state presentation accepts the optional route")
	findings.stage = stage
	findings.actual_physics_ticks = Engine.get_physics_frames() - started_tick
	findings.loaded_view_sha256 = loaded_view_sha256
	findings.screen_observations = screen_observations.duplicate(true)
	findings.view_rejections = view_rejections.duplicate(true)
	if physical != null and physical.initialized:
		findings.final_physical_location = physical.location_snapshot()
		findings.final_physical_actor = physical.coordinator.snapshot(physical.PLAYER)
	var result: Dictionary = {"suite": "physical_optional_scar_route", "checks": checks, "failures": failures, "findings": findings,
		"captures": capture_index, "hardware_acceptance": false, "rendered": DisplayServer.get_name() != "headless" and not captures.is_empty()}
	if not captures.is_empty():
		DirAccess.make_dir_recursive_absolute(captures)
		var file = FileAccess.open(captures.path_join("scar-route.json"), FileAccess.WRITE)
		if file != null: file.store_string(JSON.stringify(result, "\t"))
	print("ES_EXPEDITION_SCAR_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
