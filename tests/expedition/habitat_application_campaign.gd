extends "res://tests/expedition/habitat_native_campaign.gd"
## The same bounded flight/restoration/return route through the actual product
## scene. The app alone steps habitat and submits presentation/sound state.
## A read-only observer captures the app's queued-operation result after its
## fixed callback and before HUD messages can replace the visible receipt.
var application: Node = null
var receipt_observer: Node = null
var application_started: bool = false
var ending: bool = false
var abort_scheduled: bool = false
var request_serial: int = 0
var operation_receipts: Array = []

class ApplicationReceiptObserver extends Node:
	var application: Node
	var armed: bool = false
	var receipt: Dictionary = {}
	var completed_tick: int = -1
	func _physics_process(_delta: float) -> void:
		if armed and application.pending_actions.is_empty():
			receipt = application.last_receipt.duplicate(true)
			completed_tick = Engine.get_physics_frames()
			armed = false

func _run() -> void:
	suite_name = "habitat_application_campaign"
	started_tick = Engine.get_physics_frames()
	application = load("res://scenes/expedition/anchorage.tscn").instantiate()
	root.add_child(application)
	await process_frame
	application.test_control = true
	var started: Dictionary = application.start_new()
	if not check(started.get("ok", false), "actual product new-game composition succeeds: " + str(started)):
		finish(); return
	physical = application.physical
	bridge = application.habitat
	view = application.presentation
	loaded_view_sha256 = str(view.get_script().source_code).sha256_text()
	findings.loaded_script_sha256 = {"campaign": str(get_script().source_code).sha256_text(),
		"base_route": str(get_script().get_base_script().source_code).sha256_text(),
		"application": str(application.get_script().source_code).sha256_text(),
		"bridge": str(bridge.get_script().source_code).sha256_text(), "physical": str(physical.get_script().source_code).sha256_text(),
		"soundscape": str(application.soundscape.get_script().source_code).sha256_text()}
	findings.execution_mode = "actual anchorage.tscn fixed loop, HUD, soundscape and presentation; bounded scripted physical inputs and ordinary queued operations"
	receipt_observer = ApplicationReceiptObserver.new()
	receipt_observer.application = application
	receipt_observer.process_physics_priority = 200
	root.add_child(receipt_observer)
	application_started = true
	await ticks(14)
	check(bridge.physical == physical, "application habitat refers to its actual single physical owner")
	check(application.presentation == view and application.soundscape != null, "application owns the sole view and live soundscape")
	await _expedition_route()

func _process(delta: float) -> bool:
	var observed: bool = super._process(delta)
	if application_started and not ending and not abort_scheduled:
		var failure: Dictionary = _driver_failure()
		if not failure.is_empty():
			findings.application_stall = failure
			abort_scheduled = true
			call_deferred("_abort_for_application_stall")
	return observed

func _presentation_receipt() -> Dictionary:
	# Observe the production view's own acceptance state. Never submit a second
	# presentation sample or instantiate the standalone route's renderer.
	var state: Dictionary = view.snapshot()
	return {"ok": int(state.get("rejected_snapshots", 0)) == 0,
		"reason": str(state.get("last_error", "")), "actual_application_view": true,
		"accepted_snapshots": state.get("accepted_snapshots", 0), "rejected_snapshots": state.get("rejected_snapshots", 0)}

func _driver_failure() -> Dictionary:
	if not application_started: return {}
	if not application.running or paused or bridge.paused:
		return {"reason": "actual application stopped or paused during the route", "running": application.running,
			"tree_paused": paused, "habitat_paused": bridge.paused, "pending_s": bridge.pending_s,
			"tick": Engine.get_physics_frames(), "stage": stage, "last_receipt": application.last_receipt.duplicate(true),
			"physical_location": physical.location_snapshot(), "presentation": view.snapshot()}
	return {}

func _abort_for_application_stall() -> void:
	if ending: return
	check(false, "actual application watchdog: " + str(findings.get("application_stall", {})))
	finish()

func _request_hatch(connection_id: String, opened: bool) -> Dictionary:
	return await _queued_operation({"action": "hatch", "target": connection_id, "open": opened})

func _perform_field(action: String, target: String, params: Dictionary) -> Dictionary:
	application.field_panel.show()
	var result: Dictionary = await _queued_operation({"action": action, "target": target, "params": params.duplicate(true)})
	application.field_panel.hide()
	return result

func _queued_operation(command: Dictionary) -> Dictionary:
	if not _driver_failure().is_empty(): return {"ok": false, "reason": "Application is suspended before queued operation", "detail": _driver_failure()}
	if not application.pending_actions.is_empty() or receipt_observer.armed:
		return {"ok": false, "reason": "Prior application operation has not completed"}
	request_serial += 1
	receipt_observer.receipt = {}
	receipt_observer.armed = true
	var issued_tick: int = Engine.get_physics_frames()
	application.pending_actions.append(command.duplicate(true))
	for _attempt in range(60):
		await ticks(1)
		if not _driver_failure().is_empty(): return {"ok": false, "reason": "Application suspended while processing operation", "detail": _driver_failure()}
		if not receipt_observer.armed:
			var result: Dictionary = receipt_observer.receipt.duplicate(true)
			operation_receipts.append({"serial": request_serial, "issued_tick": issued_tick, "completed_tick": receipt_observer.completed_tick,
				"command": command.duplicate(true), "application_receipt": result.duplicate(true)})
			return result
	return {"ok": false, "reason": "Actual application did not complete its queued operation within sixty physical ticks", "command": command}

func _restore_checkpoint(path: String) -> Dictionary:
	return application.load_checkpoint(path)

func finish() -> void:
	if ending: return
	ending = true
	if application_started:
		check(_driver_failure().is_empty(), "actual application retains coupled running authorities")
		check(application.pending_actions.is_empty(), "application finishes with no queued intentions")
		findings.application = {"scene": application.scene_file_path, "running": application.running, "paused": paused,
			"last_receipt": application.last_receipt.duplicate(true), "hud_objective": application.objective_label.text,
			"soundscape": application.soundscape.snapshot(), "view": application.presentation.snapshot(),
			"queued_operation_receipts": operation_receipts.duplicate(true)}
	super.finish()
