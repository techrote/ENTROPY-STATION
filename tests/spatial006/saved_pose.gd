extends SceneTree
const Stage=preload("res://presentation/spatial_006/spatial_stage.gd")
var checks: Array[Dictionary]=[]
var matrix: Array[Dictionary]=[]
func _initialize() -> void:call_deferred("run")
func check(name: String,ok: bool,detail: Variant=null) -> void:
	checks.append({"name":name,"ok":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name)
func layout() -> Dictionary:
	return {"schema_version":1,"environment_id":"es006:restore_test","environment_manifest":"res://tests/visual/compositor-valid.json","image_size_px":[1000,750],"extent_m":[10.0,7.5],"calibration":{"truth":"estimated_art_plane"},"actor":{"height_m":1.65,"crouch_height_m":1.0,"radius_m":.2,"speed_m_s":2,"spawn_px":[180,645],"z_m":.04},"surfaces":[{"id":"floor","points_px":[[50,650],[950,650]],"thickness_m":.2},{"id":"ramp","points_px":[[50,520],[250,430]],"thickness_m":.15}],"obstacles":[{"id":"ceiling","points_px":[[350,510],[500,510]],"solid_side":"above","thickness_m":.15},{"id":"gate","points_px":[[700,650],[700,400]],"thickness_m":.1,"machinery_id":"gate_machine"}],"anchors":[{"id":"entry","kind":"entry","position_px":[180,560],"reach_m":1.2}],"lanes":[{"id":"default","z_m":.04},{"id":"front","z_m":.6},{"id":"far","z_m":.9}],"ladders":[],"volumes":[],"navigation":[],"connections":[]}
func run() -> void:
	var stage: Node3D=Stage.new()
	root.add_child(stage)
	stage.call("set_enabled_input",false)
	var source:=layout()
	check("validation_fixture_loaded",stage.call("load_layout",source).ok)
	for tick in 4:await physics_frame
	var actor:=stage.get_node("RegisteredSpatialFrame/BuiltinCollisionFixture")
	var mismatches:=0
	for passable in [false,true]:
		stage.call("apply_gate_state","gate_machine",passable)
		await physics_frame
		for crouch in [false,true]:
			for z in [.04,.6,.9]:
				for x in [-4.4,-3.8,-2.4,-1.7,-1.5,-.8,-.2,.2,1.4,1.7,2.0,2.3,3.7,4.6]:
					for y in [-2.75,-2.5,-2.0,-1.25]:
						var position:=Vector3(x,y,z)
						var saved: Dictionary={"schema_version":1,"environment_id":source.environment_id,"position_art_m":[x,y,z],"facing":1.0,"crouching":crouch}
						var analytic: Dictionary=Stage.inspect_saved_pose(source,saved,{"gate_machine":passable})
						var native: bool=actor.call("can_place_at",position,crouch)
						if bool(analytic.ok)!=native:
							mismatches+=1
							matrix.append({"position":[x,y,z],"crouching":crouch,"passable":passable,"analytic":analytic,"godot_query":native})
	check("672_dormant_capsule_probes_match_actual_godot",mismatches==0,{"probe_count":672,"mismatches":matrix})
	var in_gate: Dictionary={"schema_version":1,"environment_id":source.environment_id,"position_art_m":[2.0,-2.75,.04],"facing":1.0,"crouching":false}
	check("closed_gate_dormant_pose_rejected",not Stage.inspect_saved_pose(source,in_gate,{"gate_machine":false}).ok)
	check("accepted_open_gate_allows_same_dormant_pose",Stage.inspect_saved_pose(source,in_gate,{"gate_machine":true}).ok)
	var bad: Dictionary=in_gate.duplicate(true)
	bad.position_art_m=[1.0,-2.75,999.0]
	check("dormant_unbound_depth_rejected",not Stage.inspect_saved_pose(source,bad,{}).ok)
	bad=in_gate.duplicate(true);bad.environment_id="other"
	check("dormant_identity_mismatch_rejected",not Stage.inspect_saved_pose(source,bad,{}).ok)
	bad=in_gate.duplicate(true);bad.position_art_m=[1.0,NAN,.04]
	check("dormant_nonfinite_rejected",not Stage.inspect_saved_pose(source,bad,{}).ok)
	bad=in_gate.duplicate(true);bad.lane="front"
	check("dormant_lane_label_mismatch_rejected",not Stage.inspect_saved_pose(source,bad,{"gate_machine":true}).ok)
	check("gate_passability_requires_accepted_boolean_values",not Stage.inspect_saved_pose(source,in_gate,{"gate_machine":"true"}).ok)
	var failed:=0
	for item in checks:
		if not item.ok:failed+=1
	var report: Dictionary={"suite":"ES006-dormant-pose-admission","engine":Engine.get_version_info().string,"passed":checks.size()-failed,"failed":failed,"checks":checks,"probe_count":672,"claim":"Pure capsule/proxy overlap guard cross-checked against actual Godot space queries. This does not prove historical gameplay reachability."}
	DirAccess.make_dir_recursive_absolute("res://out/spatial006")
	var file:=FileAccess.open("res://out/spatial006/saved_pose.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("ES006_SAVED_POSE_RESULT ",checks.size()-failed,"/",checks.size()," passed")
	quit(1 if failed else 0)
