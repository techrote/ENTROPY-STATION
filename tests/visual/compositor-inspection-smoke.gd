extends SceneTree
## Exercises the actual exhibition controls and environment lifecycle headlessly.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error("INSPECTION LIFECYCLE: " + message)

func _neutral(exhibition: Node, label: String) -> void:
	var env: Environment = exhibition.world_environment.environment
	check(env.tonemap_mode == Environment.TONE_MAPPER_LINEAR, label + ": linear tone mapping")
	check(is_equal_approx(env.tonemap_exposure, 1.0), label + ": unit display exposure")
	check(not env.glow_enabled and not env.fog_enabled and not env.volumetric_fog_enabled, label + ": no global glow or fog")
	check(not env.adjustment_enabled, label + ": colour adjustment suppressed")
	check(env.background_mode == Environment.BG_COLOR and env.background_color == Color.BLACK, label + ": neutral exposed background")
	check(not exhibition.actor.visible and not exhibition.spatial_fx.fx_enabled, label + ": actor, particles, local fog and refraction suppressed")
	check(exhibition.get_inspection_state().active, label + ": inspection scope active")

func _run() -> void:
	var exhibition = Scene.instantiate()
	root.add_child(exhibition)
	await process_frame
	check(exhibition.ready_ok, "real authored exhibition initialized")
	if not exhibition.ready_ok:
		_finish(exhibition)
		return
	exhibition.paused = true
	exhibition.set_quality("full")
	var env: Environment = exhibition.world_environment.environment
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.4
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_density = 0.07
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.8
	var original_background := Color(0.02,0.03,0.04)
	env.background_color = original_background
	exhibition.actor.visible = false
	exhibition.set_effects_enabled(true)
	# Exercise the actual selector signal, not just its public implementation.
	exhibition._debug_selector.item_selected.emit(exhibition.DEBUG_NAMES.find("normal"))
	check(exhibition.get_inspection_state().view == "normal", "selector enters normal inspection")
	_neutral(exhibition, "normal")
	check(exhibition.telemetry.context.get("surface_view") == "normal" and exhibition.telemetry.context.get("inspection_active") == true, "diagnostic workload is identified in telemetry")
	check(exhibition.set_exposure(1.8), "presentation exposure can be changed during inspection")
	check(exhibition.set_quality("performance"), "quality can be changed during inspection")
	exhibition.set_effects_enabled(false)
	check(exhibition.set_debug_view("depth"), "switch directly between diagnostic maps")
	_neutral(exhibition, "depth after pending edits")
	check(is_equal_approx(float(exhibition.get_inspection_state().requested.tonemap_exposure), 1.8), "pending exposure retained separately")
	check(not exhibition.get_inspection_state().effects_requested, "disabled FX preference retained")
	check(not exhibition.set_debug_view("unknown"), "invalid view rejected without changing scope")
	check(not exhibition.set_exposure(NAN) and not exhibition.set_exposure(-1.0), "invalid exposures rejected")
	check(exhibition.get_inspection_state().view == "depth", "rejected controls retain current view")
	check(exhibition.load_environment_index(mini(1, exhibition.catalogue.size()-1)), "environment change works during inspection")
	_neutral(exhibition, "after environment change")
	check(exhibition.compositor.get_statistics().debug_view == "depth", "new layer materials retain selected diagnostic")
	check(exhibition.set_debug_view("lit"), "return to ordinary presentation")
	check(env.tonemap_mode == Environment.TONE_MAPPER_ACES, "authored presentation tone mapper restored")
	check(is_equal_approx(env.tonemap_exposure, 1.8), "latest requested exposure restored")
	check(env.glow_enabled and env.fog_enabled, "presentation glow and ordinary fog restored")
	check(not env.volumetric_fog_enabled, "latest performance quality controls volumetric fog")
	check(env.adjustment_enabled and is_equal_approx(env.adjustment_brightness,0.8), "colour adjustment settings restored")
	check(env.background_color == original_background, "presentation background restored")
	check(not exhibition.actor.visible, "actor previously hidden stays hidden")
	check(not exhibition.spatial_fx.fx_enabled, "user-disabled effects stay disabled")
	check(exhibition.set_exposure(1.2) and is_equal_approx(env.tonemap_exposure,1.2), "exposure is immediate outside inspection")

	exhibition.actor.visible = true
	exhibition.set_effects_enabled(true)
	check(exhibition.set_debug_view("roughness"), "enter a second independent inspection scope")
	check(exhibition.set_quality("full"), "request full quality while inspecting")
	check(exhibition.set_exposure(0.7), "request a new exposure while inspecting")
	exhibition.set_effects_enabled(false)
	exhibition.set_effects_enabled(true)
	for mode: String in ["normal","depth","alpha","roughness","ao","material","albedo","emissive"]:
		check(exhibition.set_debug_view(mode), "supported inspection: " + mode)
		_neutral(exhibition, mode)
	check(exhibition.get_inspection_state().effects_requested, "latest FX preference remains enabled while suppressed")
	check("clip" in exhibition._inspection_note.text, "emission inspection labels display clipping")
	check(exhibition.set_debug_view("lit"), "finish second scope")
	check(is_equal_approx(env.tonemap_exposure,0.7) and env.tonemap_mode == Environment.TONE_MAPPER_ACES, "no neutral state leaks into later Lit")
	check(env.volumetric_fog_enabled and exhibition.quality == "full", "latest full quality restored")
	check(exhibition.actor.visible and exhibition.spatial_fx.fx_enabled, "previous actor visibility and latest FX preference restored")
	check(exhibition._debug_selector.selected == 0, "programmatic view and selector stay synchronized")
	check(not exhibition.get_inspection_state().active, "scope retired after Lit")
	check(exhibition.telemetry.context.get("surface_view") == "lit" and exhibition.telemetry.context.get("inspection_active") == false, "restored Lit workload is identified separately")
	await exhibition.streamer.cancel_and_drain()
	_finish(exhibition)

func _finish(exhibition: Node) -> void:
	var report := {"suite":"compositor-inspection-smoke","checks":checks,"failures":failures,
		"evidence_kind":"Functional headless lifecycle; no pixel qualification."}
	var directory := OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
		var handle := FileAccess.open(directory.path_join("compositor-inspection-smoke.json"),FileAccess.WRITE)
		if handle != null:
			handle.store_string(JSON.stringify(report,"\t"))
	exhibition.queue_free()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
