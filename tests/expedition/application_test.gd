extends SceneTree
var checks: int = 0
var failures: Array = []
var app = null

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame

func run() -> void:
	app = load("res://scenes/expedition/anchorage.tscn").instantiate()
	root.add_child(app)
	await process_frame
	check(app.menu.visible and not app.running, "Title precedes gameplay")
	check(app.help_panel != null and app.diagnostics != null and app.chart_panel != null, "Ordinary controls, diagnostics and chart exist")
	var result: Dictionary = app.start_new()
	check(result.get("ok", false), "Actual cumulative new-game composition succeeds")
	if not result.get("ok", false): finish(); return
	app.test_control = true
	await frames(36)
	check(app.physical.initialized, "Actual physical owner initialized")
	check(app.physical.snapshot_state().active_actor_authorities == 1, "Exactly one physical explorer")
	check(app.habitat.gameplay.player.entity_id == app.physical.PLAYER, "Habitat and physics share player identity")
	check(absf(app.physical.inventory_mass_kg - app.habitat.gameplay.inventory.mass_kg()) < 0.0001, "Initial finite inventory has matching physical mass")
	check(app.physical.ship.occupant_id == "player:explorer", "Expedition begins aboard through physical crew receipt")
	var view: Dictionary = app.presentation.snapshot()
	check(view.get("ready", false) and int(view.get("accepted_snapshots", 0)) > 5, "Layered view accepts actual completed snapshots")
	check(not view.get("fixture_motion", true), "Integrated world has no autonomous exhibition fixture")
	check(str(view.get("environment_id", "")).contains("approach"), "Exterior starts in selected original orbital artwork")
	app.set_paused(true)
	var before: Dictionary = app.physical.capture_state()
	var habitat_clock: float = app.habitat.elapsed_s
	for i in range(8): await process_frame
	check(app.habitat.elapsed_s == habitat_clock, "Pause stops habitat time")
	check(app.physical.capture_state().actor.pose_m == before.actor.pose_m, "Pause stops physical actor")
	app.set_paused(false)
	await frames(12)
	app.presentation.set_quality("performance")
	check(app.presentation.snapshot().quality == "performance", "Ordinary graphics quality changes without replacing authorities")
	app.presentation.set_quality("balanced")
	var save_path: String = "user://expedition-004-tests/application.json"
	result = app.habitat.save_to(save_path)
	check(result.get("ok", false), "Real boarded physical+habitat state saves to disk: " + str(result))
	if result.get("ok", false):
		await frames(18)
		app.pending_actions.append({"action": "inspect", "target": ""})
		result = app.load_checkpoint(save_path)
		check(result.get("ok", false), "Boarded save restores actual bodies: " + str(result))
		check(app.pending_actions.is_empty(), "Loading a checkpoint discards intentions queued in the previous live state")
		await frames(12)
		check(app.physical.snapshot_state().active_actor_authorities == 1, "Load retains exactly one astronaut authority")
		check(app.physical.ship.occupant_id == "player:explorer", "Load restores crew occupancy")
		check(absf(app.physical.inventory_mass_kg - app.habitat.gameplay.inventory.mass_kg()) < 0.0001, "Load retains inventory mass agreement")
	app.chart.update_chart(app.habitat.world, app.physical.location_snapshot())
	check(app.chart.world.sectors.size() == 10, "Chart retains full persistent topology")
	app.start_new()
	app.test_control = true
	await frames(12)
	check(app.physical.snapshot_state().active_actor_authorities == 1, "New expedition retires old authorities")
	check(app.habitat.gameplay.knowledge.is_empty(), "New game starts its own finite progression")
	check(float(app.soundscape.snapshot().targets.thrust) == 0.0, "A secured physical vessel produces no phantom thrust sound")
	app.physical.toggle_dock()
	app.physical.inject_input({"translation": Vector3(0.0, 0.0, -0.4), "rotation": Vector3.ZERO})
	await frames(18)
	check(app.physical.ship.linear_velocity.length() > 0.01, "Audio comparison exercises actual native thrust")
	check(float(app.soundscape.snapshot().targets.thrust) > 0.0, "Occupied hull sound observes actual force allocations")
	finish()

func finish() -> void:
	print("ES_EXPEDITION_APPLICATION_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "hardware_acceptance": false}))
	if is_instance_valid(app): app.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
