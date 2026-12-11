extends SceneTree
## Actual exhibition boundary/lifecycle, without pixel or hardware performance claims.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
var checks: int = 0
var failures: Array[String] = []
var observations: Dictionary = {}
var output: String

func _initialize() -> void:
	output = OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("TUG EXHIBITION: " + message)

func exterior_index(scene: Node) -> int:
	for index in scene.catalogue.size():
		if str(scene.catalogue[index].get("manifest","")).ends_with("/orbital_approach/environment.json"):
			return index
	return -1

func record(tick_generation: int = 1) -> Dictionary:
	return {"entity_id":"physical:integration-tug","sector_id":"test:integration-exterior",
		"generation":tick_generation,"physics_domain":"3d",
		"position_m":Vector3(3,4,-1),"orientation":Quaternion(Vector3.UP,0.3),
		"thrusters":{"actuations":[
			{"id":"thruster:0","fraction":0.7,"force_n":Vector3.RIGHT*120,"position_m":Vector3(-2.22,0.07,0)},
			{"id":"thruster:1","fraction":0.2,"force_n":Vector3.UP*8,"position_m":Vector3(0.65,-1.10,0.22)}]}}

func _run() -> void:
	var scene = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	check(scene.ready_ok,"actual exhibition starts with authored environment")
	if not scene.ready_ok:
		finish(scene)
		return
	check(not scene.get_survey_tug_statistics().active,"interior starts with retired tug")
	check(scene.get_survey_tug_statistics().model.is_empty(),"interior allocates no tug hull")
	check(scene.get_survey_tug_statistics().source_mode == "retired","retired source is explicit")
	var exterior: int = exterior_index(scene)
	check(exterior >= 0,"selected exterior exists in catalogue")
	if exterior < 0:
		finish(scene)
		return
	check(scene.load_environment_index(exterior),"selected exterior configures tug")
	check(not scene.survey_tug.automatic_presentation,"tug has no second automatic update")
	var stats: Dictionary = scene.get_survey_tug_statistics()
	check(stats.active and stats.fixture_active and stats.source_mode == "visual_fixture","exterior labels visual fixture")
	check(stats.physics_bodies == 0 and not stats.simulation_authority,"presentation has no physics authority")
	check(stats.model.mesh_instances >= 40 and stats.model.mesh_instances <= 80,"complete original hull is bounded")
	var meshes: int = int(stats.model.mesh_instances)
	check(stats.exhaust.region_count == 2,"two dedicated nozzle regions configured")
	check(scene.telemetry.context.survey_tug_source_mode == "visual_fixture","telemetry separates tug fixture source")
	scene.mock.enabled = false
	scene.paused = false
	var first_tick: int = int(stats.fixture_tick)
	scene._process(0.1)
	var one_tick: int = int(scene.get_survey_tug_statistics().fixture_tick)
	check(one_tick-first_tick == 6,"mock-disabled benchmark path advances exactly six fixture ticks per0.1s")
	var one_pose: Transform3D = scene.survey_tug.get_presented_transform()
	await process_frame
	check(int(scene.get_survey_tug_statistics().fixture_tick) == one_tick,"child process does not advance tug again")
	scene.paused = true
	scene._process(0.5)
	check(int(scene.get_survey_tug_statistics().fixture_tick) == one_tick,"pause stops fixture clock")
	check(scene.survey_tug.get_presented_transform().is_equal_approx(one_pose),"pause holds visible hull transform")
	scene.paused = false
	scene._process(0.1)
	check(int(scene.get_survey_tug_statistics().fixture_tick)-one_tick == 6,"unpause resumes single presentation update")

	for quality: String in ["performance","balanced","full"]:
		check(scene.set_quality(quality),"quality accepted: "+quality)
		stats = scene.get_survey_tug_statistics()
		check(stats.quality == quality and stats.model.mesh_instances == meshes,"quality preserves original model: "+quality)
		check(stats.exhaust.particle_capacity == {"performance":66,"balanced":124,"full":192}[quality],"quality forwards nozzle budget: "+quality)
	scene.set_effects_enabled(false)
	check(scene.survey_tug.get("_model").visible,"Effects-off retains hull")
	check(not scene.survey_tug.get("_fx").fx_enabled,"Effects-off suppresses dedicated exhaust")
	check(not scene.survey_tug.get("_model").get("_lamp").visible and not scene.survey_tug.get("_model").get("_main_core").visible,"Effects-off suppresses lamp and core")
	check(scene.survey_tug.get("_model").get("_lamp_glass").material_override == scene.survey_tug.get("_model").get("_lamp_off_material"),"Effects-off retains nonluminous lamp glass")
	check(scene.set_debug_view("normal"),"data inspection enters through real scene API")
	check(not scene.survey_tug.get("_model").visible and not scene.survey_tug.get("_fx").fx_enabled,"inspection hides entire craft")
	scene.set_quality("performance")
	scene.set_effects_enabled(true)
	check(not scene.survey_tug.get("_model").visible and not scene.survey_tug.get("_fx").fx_enabled,"pending controls do not expose craft in data view")
	check(scene.set_debug_view("depth") and scene.set_debug_view("lit"),"raw-to-raw and Lit round trip")
	stats = scene.get_survey_tug_statistics()
	check(stats.quality == "performance" and stats.effects_enabled and stats.render_enabled,"pending quality/effects restore independently")
	check(scene.survey_tug.get("_model").visible and scene.survey_tug.get("_fx").fx_enabled,"Lit restores complete presentation")

	var generation: int = int(stats.fixture_generation)
	var scene_id: String = str(scene.current_manifest.environment_id)
	var invalid_manifest: bool = await scene._request_manifest("res://missing-tug-integration.json")
	check(not invalid_manifest,"invalid manifest rejected")
	check(scene.current_manifest.environment_id == scene_id and int(scene.get_survey_tug_statistics().fixture_generation) == generation,"invalid manifest retains current scene and tug")
	# A nonidentity camera frame tests the real coordinator mapping without
	# claiming this diagnostic transform is a new authored artwork calibration.
	var transformed: Dictionary = scene.current_manifest.duplicate(true)
	transformed.camera.position_m = [7.5,3,32]
	transformed.camera.target_m = [1,-2,1.25]
	check(scene.compositor.load_manifest(transformed).ok and scene._finish_loaded_manifest(),"diagnostic nonidentity art frame configures")
	var expected_fixture: Vector3 = scene.compositor.art_to_sector(Vector3(2,-1.6,-0.45))
	check(scene.survey_tug.get_presented_transform().origin.is_equal_approx(expected_fixture),"authored fixture uses exact compositor art-to-sector transform")
	var aliases := {"main":"thruster:0","trim":"thruster:1"}
	check(scene.configure_survey_tug_source("test:integration-exterior","physical:integration-tug",aliases).accepted,"external sector/entity/actuator IDs bind explicitly")
	check(scene.get_survey_tug_statistics().fixture_active,"explicit binding retains fixture until valid completed input")
	var before_bad: Dictionary = scene.get_survey_tug_statistics()
	check(not scene.configure_survey_tug_source("","physical:integration-tug",aliases).accepted,"empty explicit sector rejected")
	check(not scene.configure_survey_tug_source("test:integration-exterior","physical:integration-tug",{"main":"same","trim":"same"}).accepted,"invalid aliases rejected before replacement")
	check(scene.get_survey_tug_statistics().fixture_generation == before_bad.fixture_generation,"invalid binding leaves current fixture untouched")
	var bad: Dictionary = record()
	bad["state"] = {"pose_frame":"physical_principal_axes"}
	check(not scene.submit_survey_tug_snapshot(bad,100,1).accepted,"principal-axis record rejected at hull boundary")
	bad = record()
	bad["sector_id"] = "wrong:sector"
	check(not scene.submit_survey_tug_snapshot(bad,100,1).accepted,"wrong sector rejected")
	bad = record()
	bad["thrusters"]["actuations"][0]["fraction"] = 2.0
	check(not scene.submit_survey_tug_snapshot(bad,100,1).accepted,"invalid completed actuation rejected")
	check(scene.get_survey_tug_statistics().fixture_active and scene.get_survey_tug_statistics().fixture_handoffs == 0,"invalid packets never hand off fixture")
	var completed: Dictionary = record()
	var untouched: Dictionary = completed.duplicate(true)
	check(scene.submit_survey_tug_snapshot(completed,100,1).accepted,"valid completed hull snapshot accepted")
	check(completed == untouched,"source snapshot remains immutable")
	check(scene.get_survey_tug_statistics().source_mode == "completed_snapshot_input" and not scene.get_survey_tug_statistics().fixture_active,"completed input retires fixture once")
	check(scene.telemetry.context.survey_tug_source_mode == "completed_snapshot_input","telemetry identifies actual completed transport")
	scene.mock.enabled = false
	scene.paused = false
	scene._process(1.0)
	check(scene.survey_tug.get_presented_transform().origin.is_equal_approx(Vector3(3,4,-1)),"external canonical pose is not transformed by artwork basis again")
	check(not scene.submit_survey_tug_snapshot(completed,100,1).accepted,"duplicate completed snapshot fenced")
	var held: Transform3D = scene.survey_tug.get_presented_transform()
	scene._process(4.0)
	check(scene.survey_tug.get_presented_transform().is_equal_approx(held),"missing snapshots hold without extrapolation")
	observations["active_external"] = scene.get_survey_tug_statistics()

	for cycle in 3:
		check(scene.load_environment_index(0),"interior retirement cycle%d"%cycle)
		await process_frame
		stats = scene.get_survey_tug_statistics()
		check(not stats.active and stats.model.is_empty() and stats.pose.is_empty(),"retired hull/presenter released cycle%d"%cycle)
		check(stats.exhaust.region_count == 0 and stats.exhaust.particle_capacity == 0 and stats.cached_nozzle_poses == 0,"retired exhaust resources cleared cycle%d"%cycle)
		check(scene.survey_tug.get_child_count() <= 1,"only empty bounded FX controller remains cycle%d"%cycle)
		check(scene.telemetry.context.survey_tug_source_mode == "retired","retirement is identified in telemetry cycle%d"%cycle)
		check(scene.load_environment_index(exterior),"exterior reentry cycle%d"%cycle)
		check(scene.get_survey_tug_statistics().model.mesh_instances == meshes,"reentry does not accumulate hulls cycle%d"%cycle)
	check(scene.configure_survey_tug_source("test:integration-exterior","physical:integration-tug",aliases).accepted,"explicit external binding restored after reentry")
	check(not scene.submit_survey_tug_snapshot(completed,100,1).accepted,"transport fence survives scene retirement")
	check(scene.get_survey_tug_statistics().fixture_active,"stale packet after reentry cannot hand off fixture")
	check(scene.submit_survey_tug_snapshot(completed,101,2).accepted,"new completed sample may hand off after reentry")
	check(scene.load_environment_index(0),"final scene returns to ordinary interior")
	check(not scene.configure_survey_tug_source("test:integration-exterior","physical:integration-tug",aliases).accepted,"interior refuses exterior source configuration")
	check(not scene.submit_survey_tug_snapshot(completed,102,3).accepted,"interior refuses completed tug input")
	observations["retired"] = scene.get_survey_tug_statistics()
	await scene.streamer.cancel_and_drain()
	finish(scene)

func finish(scene: Node) -> void:
	var report := {"suite":"exhibition-tug-smoke","checks":checks,"failures":failures,
		"observations":observations,"evidence_kind":"Actual headless scene integration; no pixel or GPU throughput claim."}
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		var handle := FileAccess.open(output.path_join("exhibition-tug-smoke.json"),FileAccess.WRITE)
		if handle != null: handle.store_string(JSON.stringify(report,"\t"))
	scene.queue_free()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
