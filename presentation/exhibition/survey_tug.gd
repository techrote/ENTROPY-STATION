extends Node3D
## Bounded, presentation-only SILT-9 survey/salvage tug.
## Canonical sector metres; +X nose, +Y up, +Z camera-facing flank.
## Fixture snapshots are explicitly non-authoritative. Completed physical input
## uses the inspected hull-basis spacecraft.snapshot() contract; no solver import.

const PRESENTER = preload("res://presentation/layered/hybrid_actor_presenter.gd")
const MODEL = preload("res://presentation/exhibition/survey_tug_model.gd")
const FX = preload("res://presentation/fx/spatial_fx.gd")
const ADAPTER = preload("res://presentation/fx/sibling_event_adapter.gd")
const FIXTURE_ID: String = "visual-fixture:survey-tug"
const MAX_EXTERNAL_SOURCES: int = 64
const MAX_EXTERNAL_NOZZLE_SOURCES: int = 128
const FIXTURE_HZ: float = 60.0
const MAX_NOZZLE_PARTICLES: int = 192

var automatic_presentation: bool = true
var _active: bool = false
var _fixture_active: bool = false
var _fixture_generation: int = 0
var _fixture_clock: float = 0.0
var _fixture_tick: int = -1
var _environment_id: String = ""
var _sector_id: String = ""
var _bound_source: String = ""
var _expected_external: String = ""
var _quality: String = "balanced"
var _render_enabled: bool = true
var _effects_enabled: bool = true
var _art_frame := Transform3D.IDENTITY
var _presenter: Node3D
var _model: Node3D
var _fx: Node3D
var _bindings: Array[Dictionary] = []
var _fixture_bindings: Array[Dictionary] = []
var _actuator_aliases: Dictionary = {"main":"main","trim":"trim"}
var _seen_external_nozzles: Dictionary = {}
var _nozzle_nodes: Dictionary = {}
var _nozzle_local_poses: Dictionary = {}
var _last_nozzle_snapshots: Array[Dictionary] = []
var _throttles: Dictionary = {"main":0.0,"trim":0.0}
var _external_fences: Dictionary = {}
var _accepted_external: int = 0
var _rejected_external: int = 0
var _fixture_handoffs: int = 0
var _retirements: int = 0
var _last_rejection: String = ""

func _process(delta: float) -> void:
	if automatic_presentation:
		advance_presentation(delta)

func configure_environment(manifest: Dictionary, art_to_sector: Transform3D=Transform3D.IDENTITY,
		use_fixture: bool=true, expected_external_entity: String="", actuator_aliases: Dictionary={}) -> Dictionary:
	var id: Variant=manifest.get("environment_id","")
	var sector: Variant=manifest.get("sector_id","visual:"+str(id))
	if not id is String or str(id).is_empty() or str(id).length()>256 or not sector is String or str(sector).is_empty() or str(sector).length()>256:
		return {"accepted":false,"reason":"Stable environment and sector identities are required."}
	if is_inside_tree() and not global_transform.is_equal_approx(Transform3D.IDENTITY):
		return {"accepted":false,"reason":"Attach the tug under an identity sector-space host; pass artwork calibration explicitly."}
	if not _rigid_frame(art_to_sector):
		return {"accepted":false,"reason":"Art frame must be a finite, proper rigid transform in metres."}
	if expected_external_entity==FIXTURE_ID or expected_external_entity.length()>256:
		return {"accepted":false,"reason":"External identity cannot use the reserved fixture source."}
	var aliases: Dictionary={"main":"main","trim":"trim"} if actuator_aliases.is_empty() else actuator_aliases.duplicate(true)
	var alias_error: String=_validate_aliases(aliases)
	if not alias_error.is_empty():
		return {"accepted":false,"reason":alias_error}
	retire_environment()
	_actuator_aliases={"main":str(aliases["main"]),"trim":str(aliases["trim"])}
	_environment_id=str(id)
	_sector_id=str(sector)
	_art_frame=art_to_sector
	_expected_external=expected_external_entity
	_fixture_generation+=1
	_fixture_clock=0.0
	_fixture_tick=-1
	_fixture_active=use_fixture
	_active=true
	_ensure_controller()
	_presenter=PRESENTER.new()
	_presenter.name="CompletedHullPose"
	_presenter.set_process(false)
	_presenter.set_interpolation_period(1.0/FIXTURE_HZ)
	add_child(_presenter)
	_model=MODEL.new()
	_model.build()
	var adoption: Dictionary=_presenter.adopt_live_model(_model)
	if not adoption.get("ok",false):
		retire_environment()
		return {"accepted":false,"reason":"Live model adoption failed."}
	_bindings=get_nozzle_bindings()
	_fixture_bindings=_make_nozzle_bindings({"main":"main","trim":"trim"})
	if use_fixture:
		_submit_fixture()
	_apply_visibility()
	return {"accepted":true,"environment_id":_environment_id,"sector_id":_sector_id,
		"source_mode":"visual_fixture" if use_fixture else "awaiting_completed_snapshot",
		"simulation_authority":false}

func set_quality(value: String) -> bool:
	if not value in ["full","balanced","performance"]:
		return false
	_quality=value
	if is_instance_valid(_fx):
		_fx.set_quality(value)
		_restore_nozzle_state()
	_apply_visibility()
	return true

func set_render_enabled(value: bool) -> void:
	# This is effective visibility. Parent retains its requested user toggle and
	# combines it with Lit/data-view policy; no nozzle descriptor is rewritten.
	_render_enabled=value
	_apply_visibility()

func set_effects_enabled(value: bool) -> void:
	_effects_enabled=value
	_apply_visibility()

func set_snapshot_period(seconds: float) -> bool:
	if not is_instance_valid(_presenter): return false
	return _presenter.set_interpolation_period(seconds)

func submit_completed_snapshot(record: Dictionary, completed_tick: int, sequence: int) -> Dictionary:
	if not _active:
		return _reject("No active exterior presentation.")
	if is_inside_tree() and not global_transform.is_equal_approx(Transform3D.IDENTITY):
		return _reject("Sector-space presentation host changed transform.")
	var normalized: Dictionary=ADAPTER.physical_snapshot(record,completed_tick,sequence)
	if not normalized.get("accepted",false):
		return _reject(str(normalized.get("reason","Invalid hull snapshot.")))
	var snapshot: Dictionary=normalized["snapshot"]
	var source: String=str(snapshot["entity_id"])
	if source==FIXTURE_ID:
		return _reject("Reserved fixture identity cannot enter the physical handoff.")
	if not _expected_external.is_empty() and source!=_expected_external:
		return _reject("Snapshot does not match the explicitly bound vessel.")
	if str(snapshot.get("sector_id",""))!=_sector_id or snapshot.get("physics_domain")!="3d":
		return _reject("Completed hull snapshot must use this sector and the 3d domain.")
	if not _bound_source.is_empty() and _bound_source!=FIXTURE_ID and source!=_bound_source:
		return _reject("Vessel identity changed without an explicit environment retirement.")
	var fence_error: String=_check_external_fence(snapshot)
	if not fence_error.is_empty():
		return _reject(fence_error)
	var exhaust: Dictionary=ADAPTER.spacecraft_exhaust(record,_bindings,completed_tick,sequence)
	if not exhaust.get("accepted",false):
		return _reject(str(exhaust.get("reason","Invalid completed exhaust.")))
	var new_nozzle_sources: int=0
	for nozzle: Dictionary in exhaust["snapshots"]:
		if not _seen_external_nozzles.has(str(nozzle["entity_id"])): new_nozzle_sources+=1
	if _seen_external_nozzles.size()+new_nozzle_sources>MAX_EXTERNAL_NOZZLE_SOURCES:
		return _reject("External nozzle identity capacity reached; start a new presentation session explicitly.")
	# All input and bindings validate before retiring the active fixture.
	var handoff: bool=_fixture_active
	var receipt: Dictionary=_apply_snapshot(snapshot,exhaust)
	if not receipt.get("accepted",false):
		return _reject(str(receipt.get("reason","Presentation handoff failed.")))
	_fixture_active=false
	_external_fences[source]={"generation":snapshot["generation"],"tick":completed_tick,
		"sequence":sequence,"sector_id":snapshot["sector_id"],"physics_domain":"3d"}
	for nozzle: Dictionary in exhaust["snapshots"]:
		_seen_external_nozzles[str(nozzle["entity_id"])]=true
	_accepted_external+=1
	if handoff: _fixture_handoffs+=1
	_apply_visibility()
	return {"accepted":true,"entity_id":source,"generation":snapshot["generation"],
		"tick":completed_tick,"sequence":sequence,"fixture_retired":handoff,
		"source_mode":"completed_snapshot_input","simulation_authority":false,
		"pose_policy":"One-shot arrival interpolation, then hold latest completed hull pose."}

func advance_presentation(delta: float) -> void:
	if not _active or not is_finite(delta) or delta<0.0:
		return
	if _fixture_active:
		_fixture_clock+=delta
		_submit_fixture()
	if is_instance_valid(_presenter):
		_presenter.advance_presentation(delta)
	if is_instance_valid(_fx):
		_fx.advance_presentation(delta)
	_sync_nozzles()

func retire_environment() -> void:
	if _active: _retirements+=1
	_active=false
	_fixture_active=false
	_bound_source=""
	_bindings.clear()
	_fixture_bindings.clear()
	_nozzle_nodes.clear()
	_nozzle_local_poses.clear()
	_last_nozzle_snapshots.clear()
	_throttles={"main":0.0,"trim":0.0}
	if is_instance_valid(_fx):
		_fx.clear_effects(true)
		_fx.set_enabled(false)
	if is_instance_valid(_presenter):
		remove_child(_presenter)
		_presenter.free()
	_presenter=null
	_model=null
	_environment_id=""
	_sector_id=""
	# External and FX replay fences deliberately survive scene unload.

func get_presented_transform() -> Transform3D:
	return _presenter.transform if is_instance_valid(_presenter) else Transform3D.IDENTITY

func get_nozzle_bindings() -> Array[Dictionary]:
	return _make_nozzle_bindings(_actuator_aliases)

func _make_nozzle_bindings(aliases: Dictionary) -> Array[Dictionary]:
	return [
		{"thruster_id":str(aliases["main"]),"visual_slot":"main","region_id":"main_exhaust","local_position_m":[-2.22,0.07,0.0],
			"local_exhaust_direction":[-1,0,0],"environment_id":_environment_id},
		{"thruster_id":str(aliases["trim"]),"visual_slot":"trim","region_id":"trim_exhaust","local_position_m":[0.65,-1.10,0.22],
			"local_exhaust_direction":[0,-1,0],"environment_id":_environment_id}
	]

func get_statistics() -> Dictionary:
	return {"active":_active,"environment_id":_environment_id,"sector_id":_sector_id,
		"source_mode":"retired" if not _active else ("visual_fixture" if _fixture_active else ("completed_snapshot_input" if not _bound_source.is_empty() else "awaiting_completed_snapshot")),
		"bound_entity_id":_bound_source,"fixture_active":_fixture_active,
		"fixture_generation":_fixture_generation,"fixture_tick":_fixture_tick,
		"fixture_handoffs":_fixture_handoffs,"accepted_external":_accepted_external,
		"rejected_external":_rejected_external,"last_rejection":_last_rejection,
		"tracked_external_sources":_external_fences.size(),"external_source_capacity":MAX_EXTERNAL_SOURCES,
		"actuator_aliases":_actuator_aliases.duplicate(),"tracked_external_nozzle_sources":_seen_external_nozzles.size(),
		"external_nozzle_source_capacity":MAX_EXTERNAL_NOZZLE_SOURCES,
		"scene_retirements":_retirements,"render_enabled":_render_enabled,"effects_enabled":_effects_enabled,"quality":_quality,
		"model":_model.get_statistics() if is_instance_valid(_model) else {},
		"pose":_presenter.get_statistics() if is_instance_valid(_presenter) else {},
		"exhaust":_fx.get_statistics() if is_instance_valid(_fx) else {},
		"nozzle_throttles":_throttles.duplicate(),"cached_nozzle_poses":_last_nozzle_snapshots.size(),
		"maximum_nozzle_particles":MAX_NOZZLE_PARTICLES,"maximum_local_lights":3,
		"resource_accounting":"Dedicated tug model/exhaust; add to, do not replace, environment counters.",
		"simulation_authority":false,"physics_bodies":0,"extrapolation":false,
		"observed_physical_source":ADAPTER.OBSERVED_PHYSICAL_COMMIT}

func _submit_fixture() -> void:
	var tick: int=floori(_fixture_clock*FIXTURE_HZ)+1
	if tick<=_fixture_tick: return
	var record: Dictionary=_fixture_record(_fixture_clock)
	var normalized: Dictionary=ADAPTER.physical_snapshot(record,tick,tick)
	var exhaust: Dictionary=ADAPTER.spacecraft_exhaust(record,_fixture_bindings,tick,tick)
	if not normalized.get("accepted",false) or not exhaust.get("accepted",false):
		return
	var result: Dictionary=_apply_snapshot(normalized["snapshot"],exhaust)
	if result.get("accepted",false): _fixture_tick=tick

func _fixture_record(seconds: float) -> Dictionary:
	var local_position:=Vector3(2.0+sin(seconds*0.17)*5.2,-1.6+sin(seconds*0.21)*0.55,-0.45+sin(seconds*0.13)*0.22)
	var local_rotation:=Quaternion(Vector3.UP,0.22+sin(seconds*0.11)*0.10)*Quaternion(Vector3.BACK,sin(seconds*0.23)*0.055)
	var pose: Transform3D=_art_frame*Transform3D(Basis(local_rotation),local_position)
	var main_level: float=0.48+0.18*sin(seconds*0.43)
	var trim_level: float=0.17+0.13*maxf(0.0,sin(seconds*0.61))
	return {"entity_id":FIXTURE_ID,"sector_id":_sector_id,"generation":_fixture_generation,
		"physics_domain":"3d","position_m":pose.origin,"orientation":pose.basis.get_rotation_quaternion(),
		"authority":false,"fixture_label":"Authored visual survey route; force vectors indicate nozzle direction only.",
		"vessel_id":"visual:silt_9","thrusters":{"actuations":[
			{"id":"main","fraction":main_level,"force_n":Vector3.RIGHT,"position_m":Vector3(-2.22,0.07,0)},
			{"id":"trim","fraction":trim_level,"force_n":Vector3.UP,"position_m":Vector3(0.65,-1.10,0.22)}
		]}}

func _apply_snapshot(snapshot: Dictionary, exhaust: Dictionary) -> Dictionary:
	var source: String=str(snapshot["entity_id"])
	var rebinding: bool=source!=_bound_source
	if rebinding:
		var bound: Dictionary=_bind_nozzles(source)
		if not bound.get("accepted",false): return bound
		_presenter.reset_entity(source)
	var pose_receipt: Dictionary=_presenter.submit_snapshot(snapshot,null,null,rebinding)
	if not pose_receipt.get("ok",false):
		return {"accepted":false,"reason":pose_receipt.get("reason","Pose rejected.")}
	_bound_source=source
	var p: Array=snapshot["pose_m"]["position_xyz"]
	var q: Array=snapshot["pose_m"]["quaternion_xyzw"]
	var hull:=Transform3D(Basis(Quaternion(q[0],q[1],q[2],q[3])),Vector3(p[0],p[1],p[2]))
	_last_nozzle_snapshots.clear()
	for index: int in exhaust["snapshots"].size():
		var nozzle: Dictionary=exhaust["snapshots"][index]
		var event: Dictionary=exhaust["events"][index]
		var pose_result: Dictionary=_fx.update_snapshot(nozzle)
		var event_result: Dictionary=_fx.apply_event(event)
		if not pose_result.get("accepted",false) or not event_result.get("accepted",false):
			return {"accepted":false,"reason":"Bound exhaust rejected an already validated completed sample."}
		var region_id: String=str(event["payload"]["region_id"])
		var np: Array=nozzle["pose_m"]["position_xyz"]
		var nq: Array=nozzle["pose_m"]["quaternion_xyzw"]
		var nozzle_pose:=Transform3D(Basis(Quaternion(nq[0],nq[1],nq[2],nq[3])),Vector3(np[0],np[1],np[2]))
		_nozzle_local_poses[region_id]=hull.affine_inverse()*nozzle_pose
		_last_nozzle_snapshots.append(nozzle.duplicate(true))
		_throttles["main" if region_id=="main_exhaust" else "trim"]=float(event["payload"]["throttle"])
	_apply_model_emission()
	_sync_nozzles()
	return {"accepted":true}

func _ensure_controller() -> void:
	if not is_instance_valid(_fx):
		_fx=FX.new()
		_fx.name="TugDedicatedExhaust"
		_fx.set_process(false)
		add_child(_fx)
	_fx.set_quality(_quality)

func _bind_nozzles(source: String) -> Dictionary:
	var regions: Array[Dictionary]=[]
	var bindings: Array[Dictionary]=_fixture_bindings if source==FIXTURE_ID else _bindings
	for binding: Dictionary in bindings:
		var main: bool=binding["visual_slot"]=="main"
		regions.append({"id":binding["region_id"],"kind":"thruster","position_m":[0,0,0],
			"extent_m":[0.18,0.18,0.18],"direction_xyz":[0,1,0],
			"colour":[0.72,0.55,0.32] if main else [0.32,0.57,0.70],
			"intensity":0.0,"source_entity_id":ADAPTER.nozzle_source_id(source,binding["thruster_id"]),
			"light_energy":0.8 if main else 0.35,"light_range_m":2.7 if main else 1.4})
	var result: Dictionary=_fx.set_environment({"environment_id":_environment_id,"fx_regions":regions})
	if result.get("accepted",false):
		_nozzle_nodes=_fx.get_region_nodes()
		_nozzle_local_poses.clear()
		_last_nozzle_snapshots.clear()
	return result

func _restore_nozzle_state() -> void:
	_nozzle_nodes=_fx.get_region_nodes()
	for index: int in _last_nozzle_snapshots.size():
		var region_id: String=str(_bindings[index]["region_id"])
		if _nozzle_nodes.has(region_id):
			_nozzle_nodes[region_id].update_pose(_last_nozzle_snapshots[index])
			_fx.set_region_intensity(region_id,float(_throttles[str(_bindings[index]["visual_slot"])]))
	_sync_nozzles()

func _sync_nozzles() -> void:
	# Presentation interpolation is shared with the visible hull. The accepted
	# completed nozzle mount/orientation is rigidly composed with that visible
	# hull pose, so 60/120-Hz transport cannot make the exhaust detach.
	if not is_instance_valid(_presenter): return
	for id: String in _nozzle_local_poses:
		if _nozzle_nodes.has(id) and is_instance_valid(_nozzle_nodes[id]):
			_nozzle_nodes[id].transform=_presenter.transform*_nozzle_local_poses[id]

func _apply_visibility() -> void:
	var effective: bool=_active and _render_enabled and not _bound_source.is_empty()
	if is_instance_valid(_model):
		_model.set_render_enabled(effective)
		_model.set_lamp_enabled(_effects_enabled)
		_apply_model_emission()
	if is_instance_valid(_fx): _fx.set_enabled(effective and _effects_enabled)

func _apply_model_emission() -> void:
	if is_instance_valid(_model):
		_model.set_thruster_levels(float(_throttles["main"]) if _effects_enabled else 0.0,
			float(_throttles["trim"]) if _effects_enabled else 0.0)

func _check_external_fence(snapshot: Dictionary) -> String:
	var source: String=str(snapshot["entity_id"])
	if not _external_fences.has(source):
		return "" if _external_fences.size()<MAX_EXTERNAL_SOURCES else "External source capacity reached; start a new presentation session explicitly."
	var previous: Dictionary=_external_fences[source]
	var generation: int=int(snapshot["generation"])
	if generation<int(previous["generation"]): return "Stale external generation."
	if generation==int(previous["generation"]):
		if int(snapshot["tick"])<=int(previous["tick"]) or int(snapshot["sequence"])<=int(previous["sequence"]):
			return "Duplicate or stale completed tick/sequence."
		if snapshot["sector_id"]!=previous["sector_id"] or snapshot["physics_domain"]!=previous["physics_domain"]:
			return "Sector/domain handoff requires a new generation."
	return ""

func _reject(reason: String) -> Dictionary:
	_rejected_external+=1
	_last_rejection=reason
	return {"accepted":false,"reason":reason,"simulation_authority":false}

static func _validate_aliases(aliases: Dictionary) -> String:
	if aliases.size()!=2 or not aliases.has("main") or not aliases.has("trim"):
		return "Actuator aliases require exactly the main and trim slots."
	for slot: String in ["main","trim"]:
		var id: Variant=aliases[slot]
		if not id is String or str(id).is_empty() or str(id).length()>96:
			return "Each actuator alias must contain 1..96 characters."
	if aliases["main"]==aliases["trim"]:
		return "Main and trim must bind distinct source actuator identities."
	return ""

static func _rigid_frame(value: Transform3D) -> bool:
	return value.origin.is_finite() and value.origin.length()<999000.0 and value.basis.x.is_finite() and value.basis.y.is_finite() and value.basis.z.is_finite() and value.basis.determinant()>0.999 and value.basis.determinant()<1.001 and value.basis.is_equal_approx(value.basis.orthonormalized())
