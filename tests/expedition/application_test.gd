extends SceneTree
const SaveStore = preload("res://core/persistence/habitat_save_store.gd")
var checks: int = 0
var failures: Array = []
var app = null
var test_directory: String = "user://expedition-004-tests/application-" + Crypto.new().generate_random_bytes(8).hex_encode()

class PresentationProbe extends RefCounted:
	# A read-only UI projection probe, not an alternative gameplay authority.
	var original: RefCounted
	var distance_delta: float = 0.0
	func status() -> Dictionary:
		return original.status()
	func available_actions() -> Array:
		var rows: Array = original.available_actions()
		for row: Dictionary in rows:
			row.distance_m = float(row.get("distance_m", 0.0)) + distance_delta
		return rows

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
	var save_path: String = test_directory.path_join("application.json")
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
	await review_fault_recovery_and_ui()
	# Exercise the ordinary application's fixed-tick InputMap sampler. These
	# are synthetic action presses, not a direct command/body-state fixture.
	app.test_control = false
	app.field_panel.show()
	Input.action_press("es_dock")
	await frames(2)
	Input.action_release("es_dock")
	check(app.physical.ship.docked, "Field equipment blocks a docking input while the panel is open")
	app.field_panel.hide()
	await frames(2)
	Input.action_press("es_dock")
	await frames(2)
	Input.action_release("es_dock")
	check(not app.physical.ship.docked, "Ordinary fixed-tick docking input releases the real clamp")
	Input.action_press("es_forward")
	await frames(18)
	Input.action_release("es_forward")
	check(app.physical.ship.linear_velocity.length() > 0.01, "Audio comparison exercises actual native thrust")
	check(float(app.soundscape.snapshot().targets.thrust) > 0.0, "Occupied hull sound observes actual force allocations")
	app.test_control = true
	app._toggle_combined_capture()
	await frames(18)
	app._toggle_combined_capture()
	check(FileAccess.file_exists(app.last_combined_capture_path), "Ordinary F6 path publishes a combined physical and visual capture")
	var capture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(app.last_combined_capture_path))
	check(capture.get("mission") == "ES-EXPEDITION-CONVERGENCE-004" and capture.get("context", {}).get("control_source") == "scripted_test", "Capture preserves cumulative mission and actual scripted control classification")
	check(not capture.get("physical", {}).get("raw_frame_intervals_us", []).is_empty() and not capture.get("visual", {}).get("raw_samples", []).is_empty(), "Capture includes both existing samplers' actual raw observations")
	check(capture.visual.summary.measurement_notes.size() >= 8 and capture.visual.raw_samples[0].gpu_ms == null, "Headless capture preserves missing GPU timestamps and measurement limitations")
	finish()

func review_fault_recovery_and_ui() -> void:
	var actual_habitat: RefCounted = app.habitat
	var projection = PresentationProbe.new()
	projection.original = actual_habitat
	app.habitat = projection
	app.field_panel.show()
	app._refresh_hud()
	var first: Button = app.action_list.get_child(0)
	var button_identity: int = first.get_instance_id()
	first.grab_focus()
	projection.distance_delta = 0.0001
	app._refresh_hud()
	check(app.action_list.get_child(0).get_instance_id() == button_identity, "Read-only distance updates retain the user's action button")
	check(root.gui_get_focus_owner() == first, "Read-only instrument updates preserve keyboard action focus")
	app.habitat = actual_habitat
	app.field_panel.hide()
	# Exercise the declared fault latch, without moving or replacing any body.
	app.habitat.paused = true
	app.set_paused(true)
	app.set_paused(false)
	check(paused, "Resume refuses a fault-latched habitat instead of moving physics with frozen infrastructure")
	check(not app.save_game().get("ok", false), "Fault-latched state cannot replace the player's committed save")
	app.habitat.paused = false
	app.set_paused(false)
	var autosave_before: float = app._autosave_clock
	app._physics_process(-0.1)
	check(paused and app._autosave_clock == autosave_before, "A rejected coupled interval returns before advancing automatic checkpoint scheduling")
	app.set_paused(false)
	var path: String = test_directory.path_join("recovery.json")
	var corrupt: String = test_directory.path_join("corrupt.json")
	var incoherent: String = test_directory.path_join("incoherent.json")
	for slot: String in [path, corrupt, incoherent]:
		for suffix: String in ["", ".previous", ".pending", ".previous.pending"]:
			if FileAccess.file_exists(slot + suffix): DirAccess.remove_absolute(slot + suffix)
	check(app.habitat.save_to(path).get("ok", false), "Review saves an actual boarded native checkpoint")
	await frames(12)
	check(app.habitat.save_to(path).get("ok", false), "Review retains a second committed native revision")
	DirAccess.remove_absolute(path)
	check(SaveStore.load_save(path).get("recovered", false), "SaveStore can recover a missing primary from its committed predecessor")
	check(app.load_checkpoint(path).get("ok", false), "Application allows SaveStore recovery when the primary file is missing")
	var payload: Dictionary = app.habitat.snapshot()
	payload.convergence.physical.actor.mass_kg = float(payload.convergence.physical.actor.mass_kg) + 1.0
	check(SaveStore.save(incoherent, payload, 0).get("ok", false), "Malformed native-mass fixture still has a verified outer envelope")
	var file = FileAccess.open(corrupt, FileAccess.WRITE)
	file.store_string("{broken checkpoint")
	file.close()
	var selected: Dictionary = app._select_continue_checkpoint([corrupt, path])
	check(selected.get("ok", false) and selected.get("path") == path and selected.get("source_path") == path + ".previous", "Continue selects a verified recovered checkpoint instead of a newer corrupt slot")
	app._stop_session()
	app.menu.show(); app.menu_backdrop.show(); app.hud.hide()
	check(not app.load_checkpoint(corrupt).get("ok", false), "Corrupt checkpoint is refused")
	check(not app.running and app.menu.visible, "Failed Continue from title cannot start an unintended autosaving expedition")
	if app.running: app._stop_session()
	app.menu.show(); app.menu_backdrop.show(); app.hud.hide()
	check(not app.load_checkpoint(incoherent).get("ok", false), "Verified envelope with inconsistent native mass is refused")
	check(not app.running and app.menu.visible, "Deep restore refusal also preserves title and leaves no active fresh world")
	check(app.start_new().get("ok", false), "A deliberate new expedition still starts after refused checkpoints")
	app.test_control = true
	await frames(12)
	var healthy_path: String = test_directory.path_join("healthy-before-declared-injury.json")
	check(app.habitat.save_to(healthy_path).get("ok", false), "Actual healthy checkpoint exists before incapacitation boundary probe")
	# Explicit terminal-injury fixture exercises menu/recovery policy only; it
	# is not campaign progress or a claim about physical attack qualification.
	app.habitat.gameplay.survival.apply_damage(100.0)
	var before_clock: float = app._autosave_clock
	app._physics_process(1.0 / 60.0)
	check(paused and app._autosave_clock == before_clock, "Terminal injury pauses before automatic checkpoint scheduling")
	check(not app.set_paused(false).get("ok", false) and paused, "Resume cannot move an incapacitated explorer")
	check(not app.save_game().get("ok", false), "Incapacitation cannot replace the committed manual checkpoint")
	check(app.load_checkpoint(healthy_path).get("ok", false) and not paused, "Actual healthy checkpoint restores coherent play after terminal injury")
	await frames(12)

func finish() -> void:
	print("ES_EXPEDITION_APPLICATION_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "test_checkpoint_directory": test_directory, "hardware_acceptance": false}))
	if is_instance_valid(app): app.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
