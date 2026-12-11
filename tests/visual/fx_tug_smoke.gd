extends SceneTree
const TUG=preload("res://presentation/exhibition/survey_tug.gd")
var checks: Array[String]=[]
var failures: Array[String]=[]
var tug: Node3D
var out: String=""

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool,label: String) -> void:
	checks.append(label)
	if not value:
		failures.append(label)
		push_error(label)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): out=argument.trim_prefix("--output=")
	tug=TUG.new()
	tug.automatic_presentation=false
	root.add_child(tug)
	await process_frame
	var manifest: Dictionary={"environment_id":"test:orbital","sector_id":"test:exterior"}
	_check(tug.configure_environment(manifest)["accepted"],"fixture environment configures")
	tug.advance_presentation(0.25)
	var stats: Dictionary=tug.get_statistics()
	_check(stats["source_mode"]=="visual_fixture" and stats["fixture_active"],"fixture is explicitly labelled")
	_check(stats["physics_bodies"]==0 and not stats["simulation_authority"],"tug has no simulation authority")
	_check(_no_physics(tug),"model subtree contains no physical bodies or collision shapes")
	_check(stats["model"]["mesh_instances"]>=40 and stats["model"]["mesh_instances"]<=80,"original geometry is detailed and bounded")
	_check(stats["model"]["material_resources"]==8 and stats["model"]["local_lights"]==1,"model materials and work lamp are reused")
	var model_meshes: int=int(stats["model"]["mesh_instances"])
	for profile: String in ["full","balanced","performance"]:
		_check(tug.set_quality(profile),"quality "+profile+" accepted")
		tug.advance_presentation(0.05)
		stats=tug.get_statistics()
		var capacities: Dictionary={"full":192,"balanced":124,"performance":66}
		_check(stats["exhaust"]["particle_capacity"]==capacities[profile],"quality retains bounded nozzle population "+profile)
		_check(stats["exhaust"]["region_count"]==2 and stats["exhaust"]["retained_pool_slots"]==0,"nozzles use two persistent regions "+profile)
		_check(stats["exhaust"]["light_capacity"]==2,"both nozzle lights remain allocated "+profile)
		_check(stats["model"]["mesh_instances"]==model_meshes,"quality preserves complete live hull "+profile)
	var visible_pose: Transform3D=tug.get_presented_transform()
	tug.set_render_enabled(false)
	tug.set_quality("full")
	_check(not tug.get("_model").visible and not tug.get("_fx").fx_enabled,"data view suppresses model and dedicated FX")
	for effect: Node3D in tug.get("_nozzle_nodes").values():
		_check(not effect.visible and not effect.get("_particles").emitting,"suppressed nozzle stops emission")
	_check(not tug.get("_model").get("_lamp").visible,"data view suppresses local lamp")
	tug.set_render_enabled(true)
	_check(tug.get("_model").visible and tug.get("_fx").fx_enabled,"Lit restoration restores effective visibility")
	_check(tug.get_presented_transform().is_equal_approx(visible_pose),"quality and visibility do not move hull")
	_check(tug.get_statistics()["nozzle_throttles"]["main"]>0,"visibility preserves requested throttle")
	tug.set_effects_enabled(false)
	_check(tug.get("_model").visible and not tug.get("_fx").fx_enabled,"global FX off preserves the visible hull")
	_check(not tug.get("_model").get("_lamp").visible and not tug.get("_model").get("_main_core").visible,"global FX off suppresses work lamp and nozzle glow")
	_check(tug.get("_model").get("_lamp_glass").material_override==tug.get("_model").get("_lamp_off_material"),"global FX off switches lamp glass to its existing unlit material")
	tug.set_render_enabled(false)
	tug.set_quality("performance")
	tug.set_render_enabled(true)
	_check(tug.get("_model").visible and not tug.get("_fx").fx_enabled,"data-view round trip preserves requested FX-off state")
	tug.set_effects_enabled(true)
	_check(tug.get("_fx").fx_enabled and tug.get("_model").get("_main_core").visible,"FX re-enable restores retained throttle without new events")
	_check(tug.get("_model").get("_lamp_glass").material_override==tug.get("_model").get("_lamp_on_material"),"FX re-enable restores the existing luminous glass material")
	var bad: Dictionary=_record("physical:ship",2,Vector3(3,1,-2))
	bad["state"]={"pose_frame":"physical_principal_axes"}
	_check(not tug.submit_completed_snapshot(bad,120,1)["accepted"],"principal-axis persistent record is rejected")
	bad=_record("physical:ship",2,Vector3(3,1,-2))
	bad["sector_id"]="wrong:sector"
	_check(not tug.submit_completed_snapshot(bad,120,1)["accepted"],"wrong-sector pose is rejected")
	bad=_record("physical:ship",2,Vector3(3,1,-2))
	bad["orientation"]=Quaternion(0,0,0,2)
	_check(not tug.submit_completed_snapshot(bad,120,1)["accepted"],"nonunit hull quaternion is rejected")
	bad=_record("physical:ship",2,Vector3(3,1,-2))
	bad["thrusters"]["actuations"][0]["fraction"]=2.0
	_check(not tug.submit_completed_snapshot(bad,120,1)["accepted"],"invalid actual throttle is rejected atomically")
	_check(tug.get_statistics()["fixture_active"] and tug.get_statistics()["fixture_handoffs"]==0,"invalid input leaves fixture ownership intact")
	var record: Dictionary=_record("physical:ship",2,Vector3(3,1,-2))
	var original: Dictionary=record.duplicate(true)
	var handoff: Dictionary=tug.submit_completed_snapshot(record,120,1)
	_check(handoff["accepted"] and handoff["fixture_retired"],"valid completed hull retires fixture")
	_check(record==original,"source snapshot and actuator records remain immutable")
	var fixture_tick: int=int(tug.get_statistics()["fixture_tick"])
	tug.advance_presentation(10.0)
	_check(not tug.get_statistics()["fixture_active"] and tug.get_statistics()["fixture_tick"]==fixture_tick,"fixture clock stops after handoff")
	_check(tug.get_presented_transform().origin.is_equal_approx(Vector3(3,1,-2)),"completed pose holds without extrapolation")
	_check(not tug.submit_completed_snapshot(record,120,1)["accepted"],"duplicate completed snapshot is fenced")
	_check(not tug.submit_completed_snapshot(record,120,2)["accepted"],"same completed tick with new sequence is fenced")
	var stale: Dictionary=record.duplicate(true)
	stale["generation"]=1
	_check(not tug.submit_completed_snapshot(stale,121,3)["accepted"],"retired generation is fenced")
	record["generation"]=3
	record["position_m"]=Vector3(4,1,-2)
	_check(tug.submit_completed_snapshot(record,0,0)["accepted"],"new generation resets transport counters")
	record["position_m"]=Vector3(5,1,-2)
	_check(tug.submit_completed_snapshot(record,1,1)["accepted"],"next completed snapshot accepts")
	tug.advance_presentation(0.005)
	var interpolated: float=tug.get_presented_transform().origin.x
	_check(interpolated>4.0 and interpolated<5.0,"completed hull moves continuously through arrival interpolation")
	tug.advance_presentation(0.25)
	_check(tug.get_presented_transform().origin.is_equal_approx(Vector3(5,1,-2)),"arrival interpolation reaches completed pose")
	tug.advance_presentation(4.0)
	_check(tug.get_presented_transform().origin.is_equal_approx(Vector3(5,1,-2)),"latest completed pose remains fixed after arrival")
	var main_node: Node3D=tug.get("_nozzle_nodes")["main_exhaust"]
	var expected_mount: Vector3=tug.get_presented_transform()*Vector3(-2.22,0.07,0)
	_check(main_node.position.is_equal_approx(expected_mount),"exhaust shares visible hull interpolation and actual mount")
	record["thrusters"]={"actuations":[]}
	_check(tug.submit_completed_snapshot(record,2,2)["accepted"],"absent actual actuations explicitly shut down both nozzles")
	tug.advance_presentation(1.0)
	for effect: Node3D in tug.get("_nozzle_nodes").values():
		_check(effect.intensity==0.0 and not effect.get("_particles").emitting,"zero throttle stops new emission")
		_check(effect.get("_light").light_energy==0.0,"zero throttle extinguishes transient illumination")
	_check(not tug.get("_model").get("_main_core").visible and not tug.get("_model").get("_trim_core").visible,"zero throttle darkens both nozzle throats")
	tug.set_quality("balanced")
	_check(tug.get("_nozzle_nodes")["main_exhaust"].position.is_equal_approx(expected_mount),"quality rebuild retains completed nozzle pose")
	_check(tug.get_statistics()["nozzle_throttles"]=={"main":0.0,"trim":0.0},"quality rebuild retains shutdown")
	var weak_model: WeakRef=weakref(tug.get("_model"))
	var first_mesh: MeshInstance3D=_first_mesh(tug.get("_model"))
	var weak_mesh: WeakRef=weakref(first_mesh.mesh)
	var weak_material: WeakRef=weakref(first_mesh.material_override)
	first_mesh=null
	tug.retire_environment()
	await process_frame
	_check(weak_model.get_ref()==null and weak_mesh.get_ref()==null and weak_material.get_ref()==null,"retirement releases owned model, mesh and material references")
	stats=tug.get_statistics()
	_check(not stats["active"] and stats["model"].is_empty() and stats["pose"].is_empty(),"retired presentation retains no live model or pose buffer")
	_check(stats["exhaust"]["region_count"]==0 and stats["exhaust"]["particle_capacity"]==0 and stats["exhaust"]["node_count"]==1,"retirement releases all dedicated GPU effect nodes")
	_check(stats["cached_nozzle_poses"]==0 and stats["tracked_external_sources"]==1,"retirement retains only bounded source fences")
	_check(not tug.submit_completed_snapshot(record,3,3)["accepted"],"inactive environment refuses completed input")
	_check(tug.configure_environment(manifest)["accepted"],"exterior re-entry rebuilds a fresh fixture")
	_check(not tug.submit_completed_snapshot(record,2,2)["accepted"],"scene unload cannot replay previous external sample")
	_check(tug.get_statistics()["fixture_active"],"stale replay does not retire fresh fixture")
	record["generation"]=4
	_check(tug.submit_completed_snapshot(record,0,0)["accepted"],"new generation hands off after scene retirement")
	# Exercise the actual finite source boundary through complete configure/retire cycles.
	var stable_counts: bool=true
	for index: int in 63:
		tug.retire_environment()
		tug.configure_environment(manifest,Transform3D.IDENTITY,false)
		var item: Dictionary=_record("physical:capacity_"+str(index),0,Vector3.ZERO)
		var accepted: bool=tug.submit_completed_snapshot(item,0,0)["accepted"]
		var item_stats: Dictionary=tug.get_statistics()
		stable_counts=stable_counts and accepted and item_stats["model"]["mesh_instances"]==model_meshes and item_stats["exhaust"]["region_count"]==2 and item_stats["exhaust"]["retained_pool_slots"]==0
	_check(stable_counts,"63 additional source handoffs preserve fixed live resource counts")
	tug.retire_environment()
	tug.configure_environment(manifest,Transform3D.IDENTITY,false)
	_check(not tug.submit_completed_snapshot(_record("physical:overflow",0,Vector3.ZERO),0,0)["accepted"],"65th external source fails closed at the explicit capacity")
	stats=tug.get_statistics()
	_check(stats["tracked_external_sources"]==64 and stats["exhaust"]["tracked_event_sources"]<=130,"source fencing stays bounded across lifecycle turnover")
	tug.retire_environment()
	tug.position=Vector3.ONE
	_check(not tug.configure_environment(manifest)["accepted"],"nonidentity host cannot silently double-transform sector coordinates")
	tug.position=Vector3.ZERO
	var calibration:=Transform3D(Basis(Vector3.BACK,0.2),Vector3(7,-2,1))
	_check(tug.configure_environment(manifest,calibration)["accepted"],"explicit rigid artwork calibration is supported")
	var local_fixture: Vector3=Vector3(2.0,-1.6,-0.45)
	_check(tug.get_presented_transform().origin.is_equal_approx(calibration*local_fixture),"fixture receives exactly one artwork-to-sector transform")
	tug.retire_environment()
	var alias_tug: Node3D=TUG.new()
	alias_tug.automatic_presentation=false
	root.add_child(alias_tug)
	var aliases: Dictionary={"main":"thruster:0","trim":"thruster:12"}
	_check(alias_tug.configure_environment(manifest,Transform3D.IDENTITY,true,"physical:alias",aliases)["accepted"],"two explicit physical actuator aliases configure")
	aliases["main"]="mutated_caller"
	_check(alias_tug.get_statistics()["actuator_aliases"]["main"]=="thruster:0","caller alias map is copied without retaining mutation")
	_check(alias_tug.get_statistics()["fixture_active"] and alias_tug.get_statistics()["nozzle_throttles"]["main"]>0,"external aliases preserve the live main/trim fixture")
	_check(alias_tug.get("_nozzle_nodes")["main_exhaust"].source_entity_id==TUG.ADAPTER.nozzle_source_id(TUG.FIXTURE_ID,"main"),"fixture nozzle identities stay stable across external aliases")
	var fixture_generation: int=int(alias_tug.get_statistics()["fixture_generation"])
	_check(not alias_tug.configure_environment(manifest,Transform3D.IDENTITY,true,"",{"main":"same","trim":"same"})["accepted"],"duplicate actuator aliases reject before mutation")
	_check(not alias_tug.configure_environment(manifest,Transform3D.IDENTITY,true,"",{"main":"a","trim":"b","extra":"c"})["accepted"],"additional actuator slots reject")
	_check(not alias_tug.configure_environment(manifest,Transform3D.IDENTITY,true,"",{"main":"","trim":"b"})["accepted"],"empty actuator alias rejects")
	_check(alias_tug.get_statistics()["fixture_generation"]==fixture_generation and alias_tug.get_statistics()["fixture_active"],"invalid alias configuration does not retire active fixture")
	var aliased_record: Dictionary=_record("physical:alias",0,Vector3(1,2,-1))
	aliased_record["thrusters"]["actuations"][0]["id"]="thruster:0"
	aliased_record["thrusters"]["actuations"][1]["id"]="thruster:12"
	var aliased_original: Dictionary=aliased_record.duplicate(true)
	_check(alias_tug.submit_completed_snapshot(aliased_record,0,0)["accepted"],"explicit physical actuator IDs drive completed handoff")
	_check(aliased_record==aliased_original,"aliased source snapshot stays immutable")
	_check(alias_tug.get_statistics()["nozzle_throttles"]=={"main":0.8,"trim":0.2},"actual source fractions map to fixed visual slots")
	alias_tug.set_quality("full")
	alias_tug.advance_presentation(0.1)
	_check(alias_tug.get("_nozzle_nodes")["main_exhaust"].source_entity_id==TUG.ADAPTER.nozzle_source_id("physical:alias","thruster:0"),"quality rebuild preserves aliased external nozzle identity")
	_check(alias_tug.get_statistics()["nozzle_throttles"]["main"]==0.8,"quality rebuild looks up visual slot rather than source ID")
	var aliases_bounded: bool=true
	for index: int in 63:
		var next_aliases: Dictionary={"main":"source-main:"+str(index),"trim":"source-trim:"+str(index)}
		alias_tug.configure_environment(manifest,Transform3D.IDENTITY,false,"physical:alias",next_aliases)
		aliased_record=_record("physical:alias",index+1,Vector3.ZERO)
		aliased_record["thrusters"]["actuations"][0]["id"]=next_aliases["main"]
		aliased_record["thrusters"]["actuations"][1]["id"]=next_aliases["trim"]
		aliases_bounded=aliases_bounded and alias_tug.submit_completed_snapshot(aliased_record,0,0)["accepted"]
	_check(aliases_bounded and alias_tug.get_statistics()["tracked_external_nozzle_sources"]==128,"actual alias turnover reaches the bounded128 nozzle identities")
	alias_tug.configure_environment(manifest,Transform3D.IDENTITY,true,"physical:alias",{"main":"over-main","trim":"over-trim"})
	aliased_record=_record("physical:alias",100,Vector3.ZERO)
	aliased_record["thrusters"]["actuations"][0]["id"]="over-main"
	aliased_record["thrusters"]["actuations"][1]["id"]="over-trim"
	_check(not alias_tug.submit_completed_snapshot(aliased_record,0,0)["accepted"],"excess nozzle identities reject before physical handoff")
	_check(alias_tug.get_statistics()["fixture_active"] and alias_tug.get_statistics()["exhaust"]["tracked_event_sources"]==130,"alias capacity rejection preserves fixture and bounded FX fences")
	alias_tug.retire_environment()
	alias_tug.free()
	var receipt: Dictionary={"schema_version":1,"status":"PASS" if failures.is_empty() else "FAIL",
		"scope":"headless_presentation_contract_and_resource_lifecycle",
		"checks":checks,"check_count":checks.size(),"failures":failures,
		"final_statistics":tug.get_statistics(),"observed_physical_source":TUG.ADAPTER.OBSERVED_PHYSICAL_COMMIT,
		"hardware_performance_acceptance":"NOT_CLAIMED"}
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
		var file:=FileAccess.open(out.path_join("tug_smoke.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify(receipt,"\t")+"\n")
	print("ES_SURVEY_TUG_SMOKE="+JSON.stringify({"status":receipt["status"],"check_count":checks.size(),"failures":failures}))
	tug.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _record(id: String,generation: int,at: Vector3) -> Dictionary:
	return {"entity_id":id,"sector_id":"test:exterior","generation":generation,"physics_domain":"3d",
		"position_m":at,"orientation":Quaternion(Vector3.BACK,0.4)*Quaternion(Vector3.UP,0.25),
		"thrusters":{"actuations":[
			{"id":"main","fraction":0.8,"force_n":Vector3.RIGHT*120.0,"position_m":Vector3(-2.22,0.07,0)},
			{"id":"trim","fraction":0.2,"force_n":Vector3.UP*8.0,"position_m":Vector3(0.65,-1.10,0.22)}
		]}}

func _no_physics(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionObject2D or node is CollisionShape3D:
		return false
	for child: Node in node.get_children():
		if not _no_physics(child): return false
	return true

func _first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D: return node
	for child: Node in node.get_children():
		var result: MeshInstance3D=_first_mesh(child)
		if result!=null: return result
	return null
