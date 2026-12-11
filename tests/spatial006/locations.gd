extends SceneTree
const Atlas = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const Guard = preload("res://presentation/spatial_006/layout_guard.gd")
const IDS := ["low_bell_bunks", "inversion_clinic", "white_keel_yard", "brine_conservatory", "cartographers_wake"]
var checks: Array[Dictionary] = []
var traces: Array[Dictionary] = []
func _initialize() -> void:
	call_deferred("run")
func check(name: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name":name,"ok":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ") + name)
func run() -> void:
	var atlas = Atlas.instantiate()
	root.add_child(atlas)
	await process_frame
	for index in IDS.size():
		var id: String = IDS[index]
		var loaded: bool = atlas.load_environment_index(index)
		check(id + ":valid_sidecar", loaded, atlas.last_error)
		if not loaded: continue
		var stage: Node3D = atlas.spatial
		stage.call("set_enabled_input", false)
		var layout: Dictionary = stage.call("get_layout")
		var operated: bool = false
		if id == "low_bell_bunks":
			check(id + ":closed_curtain_blocks_passage", not stage.get_passage_admission("exit").ok)
		for count in 45: await physics_frame
		var start: Dictionary = stage.call("get_actor_pose")
		check(id + ":spawn_has_actual_floor_contact", start.on_floor, start)
		var closest := INF
		var reached: bool = false
		var last_position: Vector3 = stage.call("get_actor_position_art")
		var span: float = float(layout.extent_m[0])
		var duration := ceili(span / float(layout.actor.speed_m_s) * 60.0 * 1.8)
		stage.call("set_fixture_controls", Vector2.RIGHT)
		var samples: Array = []
		for tick in duration:
			await physics_frame
			var current: Dictionary = stage.call("get_actor_pose")
			var near: Dictionary = stage.call("get_nearest_interaction")
			if near.get("id") == "machine_control":
				closest = minf(closest, float(near.distance_m))
				if near.in_reach:
					reached = true
					if not operated:
						var command: Dictionary = stage.request_anchor("machine_control")
						operated = command.ok
						check(id + ":reachable_machine_command_accepted", command.ok and atlas.last_command.get("ok", false), atlas.last_command)
			if tick % 30 == 0:
				samples.append({"tick":tick,"position":current.position_art_m,"floor":current.on_floor})
			last_position = stage.call("get_actor_position_art")
		stage.call("clear_fixture_controls")
		check(id + ":machine_operated_along_actual_route", operated)
		if id == "low_bell_bunks":
			check(id + ":opened_curtain_admits_passage", stage.get_passage_admission("exit").ok)
		var final_px: Vector2 = stage.call("art_to_pixel", last_position)
		var route: Array = layout.surfaces[0].points_px
		var ending_x: float = route[-1][0]
		var pixel_radius: float = float(layout.actor.radius_m) * float(layout.image_size_px[0]) / span
		check(id + ":continuous_collision_route_reaches_exit", final_px.x >= ending_x - pixel_radius - 12.0, {"foot_px":final_px,"route_end_x":ending_x,"radius_px":pixel_radius})
		check(id + ":machinery_anchor_reachable_along_route", reached, {"closest_hand_distance_m":closest})
		var saved: Dictionary = stage.call("get_actor_pose")
		check(id + ":route_pose_restores_without_overlap", stage.call("restore_actor_pose", saved).ok)
		var current_policy := Guard.camera_policy(layout, 16.0/9.0)
		check(id + ":safe1080p_camera", current_policy.ok and current_policy.safe_inset_m.x >= -0.00001 and current_policy.safe_inset_m.y >= -0.00001, current_policy)
		traces.append({"environment_id":layout.environment_id,"samples":samples,"duration_ticks":duration})
		await process_frame
	atlas.queue_free()
	await process_frame
	var failed := 0
	for item in checks:
		if not item.ok: failed += 1
	var receipt := {"suite":"ES006-authored-location-routes","engine":Engine.get_version_info().string,"passed":checks.size()-failed,"failed":failed,"checks":checks,"traces":traces,"claim":"Builtin Godot headless collision routes; estimated camera-plane geometry, not physical reconstruction or native Rapier"}
	DirAccess.make_dir_recursive_absolute("res://out/spatial006")
	var file := FileAccess.open("res://out/spatial006/locations.json",FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(receipt,"\t"))
	print("ES006_LOCATION_RESULT ",checks.size()-failed,"/",checks.size()," passed")
	quit(1 if failed else 0)
