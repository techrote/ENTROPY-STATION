extends SceneTree
## Read-only contract intake, generation fences and 120 Hz presentation from 60 Hz poses.

const Interpolator = preload("res://presentation/layered/snapshot_interpolator.gd")
const HybridActor = preload("res://presentation/layered/hybrid_actor_presenter.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("SNAPSHOT PRESENTATION: " + message)

func _pose(tick: int, x: float = 0.0, generation: int = 0) -> Dictionary:
	return {
		"schema_version": 1, "entity_id": "fixture:astronaut", "sector_id": "fixture:maintenance",
		"kind": "astronaut", "physics_domain": "2d", "generation": generation,
		"tick": tick, "sequence": tick,
		"pose_m": {"position_xyz": [x, 2, 0], "quaternion_xyzw": [0, 0, 0, 1]},
		"linear_velocity_m_s": [60, 0, 0], "angular_velocity_rad_s": [0, 0, 0],
		"mass_kg": 100, "state": {"inventory": ["identity:retained-by-authority"]}
	}

func _run() -> void:
	var poses := Interpolator.new()
	_check(not poses.has_snapshot(), "empty adapter has no presentation pose")
	_check(poses.sample_fraction(0.5).is_empty(), "empty adapter does not invent entity state")
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/entity.json"))
	_check(not poses.submit_snapshot(fixture).ok, "bare shared entity record requires completed transport timing")
	var original := fixture.duplicate(true)
	_check(poses.submit_snapshot(fixture, 40, 90).ok, "actual JSON shared entity record accepts external timing")
	_check(fixture == original, "snapshot ingestion does not mutate caller record")
	fixture.pose_m.position_xyz[0] = 900.0
	fixture.state.inventory.append("late caller mutation")
	_check(poses.sample_transform(1.0).origin.x == 1.0, "caller mutations do not alter buffered pose")
	var copied: Dictionary = poses.sample_fraction(0.5)
	copied.pose_m.position_xyz[0] = 700.0
	_check(poses.sample_transform(1.0).origin.x == 1.0, "presentation samples are independent values")
	_check(copied.presentation_only and not copied.has("state") and not copied.has("mass_kg"), "presentation never presents inventory or solver authority as interpolated state")
	_check(not poses.submit_snapshot(original, 40, 91).ok, "duplicate completed tick rejected")
	_check(not poses.submit_snapshot(original, 41, 90).ok, "stale completed sequence rejected")
	var different := original.duplicate(true)
	different.entity_id = "another:entity"
	_check(not poses.submit_snapshot(different, 41, 91).ok, "entity rebinding requires explicit reset")
	different = original.duplicate(true)
	different.sector_id = "other:sector"
	_check(not poses.submit_snapshot(different, 41, 91).ok, "sector change fenced by generation")
	different = original.duplicate(true)
	different.physics_domain = "3d"
	_check(not poses.submit_snapshot(different, 41, 91).ok, "domain transfer fenced by generation")
	different.generation = 1.0
	different.sector_id = "other:sector"
	different.pose_m.position_xyz = [30, 4, 2]
	_check(poses.submit_snapshot(different, 41.0, 91.0).ok, "generation-advanced handoff accepts integral JSON timing")
	_check(poses.get_statistics().buffered_snapshots == 1, "handoff discards incompatible previous pose")
	_check(poses.sample_transform(0.0).origin == Vector3(30, 4, 2), "handoff never interpolates across sectors")
	_check(not poses.submit_snapshot(original, 42, 92).ok, "older generation cannot overwrite handoff")
	poses.reset()
	_check(poses.submit_snapshot(_pose(0, 0)).ok, "initial completed pose accepted")
	var next := _pose(1, 2)
	var rotation := Quaternion(Vector3.FORWARD, PI * 0.5)
	next.pose_m.quaternion_xyzw = [rotation.x, rotation.y, rotation.z, rotation.w]
	_check(poses.submit_snapshot(next).ok, "second completed pose accepted")
	_check(poses.sample_transform(0.5).origin.is_equal_approx(Vector3(1, 2, 0)), "position interpolates continuously between completed poses")
	_check(absf(poses.sample_transform(0.5).basis.get_rotation_quaternion().angle_to(Quaternion(Vector3.FORWARD, PI * 0.25))) < 0.001, "orientation uses normalized shortest-path spherical interpolation")
	_check(poses.sample_transform(-10).origin.x == 0 and poses.sample_transform(10).origin.x == 2, "sampling clamps without extrapolation")
	_check(poses.sample_at_tick(0.5).pose_m.position_xyz[0] == 1.0, "render tick converts to completed pose fraction")
	_check(poses.sample_fraction(NAN).is_empty() and poses.sample_at_tick(INF).is_empty(), "nonfinite render time rejected")
	_check(poses.sample_transform(NAN).origin.x == 2, "nonfinite transform sample safely holds completed pose")
	for broken in ["schema_version", "generation", "tick", "sequence"]:
		var invalid := _pose(2, 3)
		invalid[broken] = 1.25
		_check(not poses.submit_snapshot(invalid).ok, "fractional counter rejected: " + broken)
	var invalid_rotation := _pose(2, 3)
	invalid_rotation.pose_m.quaternion_xyzw = [0, 0, 0, 0]
	_check(not poses.submit_snapshot(invalid_rotation).ok, "zero quaternion rejected")
	var invalid_position := _pose(2, 3)
	invalid_position.pose_m.position_xyz = [INF, 0, 0]
	_check(not poses.submit_snapshot(invalid_position).ok, "nonfinite world position rejected")
	_check(poses.submit_snapshot(_pose(2, 50), null, null, true).ok, "explicit teleport cut accepted at a new completed tick")
	_check(poses.sample_transform(0.0).origin.x == 50, "explicit cut never sweeps through intervening geometry")
	for tick in range(3, 203):
		_check(poses.submit_snapshot(_pose(tick, float(tick))).ok, "long stream accepts completed tick %d" % tick)
	_check(poses.get_statistics().buffered_snapshots == 2, "long stream retains exactly two lightweight poses")
	_check(poses.sample_fraction(0.5).pose_m.position_xyz[0] == 201.5, "old pose eviction preserves latest interpolation pair")
	_check(not poses.get_statistics().extrapolation, "adapter explicitly reports no authority or prediction")

	var presenter := HybridActor.new()
	root.add_child(presenter)
	presenter.set_process(false)
	_check(presenter.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "presentation avoids applying engine physics interpolation twice")
	_check(not presenter.apply_interpolation(0.5), "presenter does not move before a source snapshot")
	_check(not presenter.set_interpolation_period(NAN) and not presenter.set_interpolation_period(0.0), "invalid presentation periods rejected")
	_check(presenter.set_interpolation_period(1.0 / 60.0), "60 Hz completed source period configured")
	_check(presenter.submit_snapshot(_pose(0, 0)).ok, "presenter receives first completed entity record")
	_check(presenter.submit_snapshot(_pose(1, 1)).ok, "presenter receives next completed entity record")
	presenter.advance_presentation(1.0 / 120.0)
	_check(absf(presenter.position.x - 0.5) < 0.00001, "120 Hz presentation displays half-step between 60 Hz arrivals")
	presenter.advance_presentation(1.0 / 120.0)
	_check(absf(presenter.position.x - 1.0) < 0.00001, "120 Hz presentation reaches latest completed pose")
	for frame in 30:
		presenter.advance_presentation(1.0 / 120.0)
	_check(presenter.position.x == 1.0, "missing source updates hold position without rewind or extrapolation")
	presenter.submit_snapshot(_pose(2, 2))
	presenter.advance_presentation(1.0 / 240.0)
	var before_rejection: Transform3D = presenter.transform
	_check(not presenter.submit_snapshot(_pose(2, 900)).ok, "duplicate source cannot restart an arrival blend")
	presenter.advance_presentation(1.0 / 240.0)
	_check(presenter.position.x > before_rejection.origin.x and absf(presenter.position.x - 1.5) < 0.00001, "rejected update leaves monotonic presentation motion intact")
	var before_invalid_time: Transform3D = presenter.transform
	presenter.advance_presentation(NAN)
	presenter.advance_presentation(-1.0)
	_check(presenter.transform == before_invalid_time, "invalid frame duration does not contaminate transforms")
	presenter.automatic_interpolation = false
	_check(presenter.apply_interpolation(0.25), "manual completed-snapshot interpolation available")
	_check(absf(presenter.position.x - 1.25) < 0.00001, "manual fraction uses source poses, independent of arrival blend")
	presenter.interpolation_enabled = false
	presenter.apply_interpolation(0.25)
	_check(presenter.position.x == 2.0, "diagnostic interpolation toggle displays latest exact snapshot")
	presenter.interpolation_enabled = true
	presenter.automatic_interpolation = true
	var cut := _pose(3, 100, 1)
	cut.sector_id = "new:sector"
	presenter.submit_snapshot(cut)
	_check(presenter.position.x == 100.0, "new generation snaps to canonical destination")

	_check(not presenter.set_representation("sprite"), "missing sprite is not a valid active representation")
	var authority := Node3D.new()
	var body := RigidBody3D.new()
	authority.add_child(body)
	_check(not presenter.adopt_live_model(authority).ok, "live model subtree cannot include physical authority")
	_check(authority.get_parent() == null, "rejected authority subtree retains caller ownership")
	authority.free()
	var area_authority := Node3D.new()
	area_authority.add_child(Area2D.new())
	_check(not presenter.adopt_live_model(area_authority).ok, "2D interaction authority is also excluded from a visual model")
	area_authority.free()
	var model := MeshInstance3D.new()
	model.mesh = CapsuleMesh.new()
	_check(presenter.adopt_live_model(model).ok and model.get_parent() == presenter, "purely visual live model adopted explicitly")
	var sprite := {"albedo": "res://tests/visual/compositor-blue.svg", "dimensions_px": [64, 64], "lit": false}
	_check(presenter.load_sprite(sprite, Vector2(0.6, 1.8)).ok, "lit depth-tested RGBA actor card loads using environment texture contract")
	_check(presenter.get_statistics().sprite_texture_count == 1, "sprite owns exactly its unique texture set")
	_check(presenter.set_representation("sprite") and not model.visible, "sprite representation hides live model")
	_check(presenter.get_node("LitActorSprite").position.is_equal_approx(Vector3(0, 0.9, 0)), "sprite origin preserves canonical actor foot position")
	_check(presenter.set_representation("hybrid") and model.visible and presenter.get_node("LitActorSprite").visible, "hybrid representation combines live model and card")
	var invalid_sprite := sprite.duplicate(true)
	invalid_sprite.albedo = "res://presentation/layered/layered_environment.gd"
	_check(not presenter.load_sprite(invalid_sprite, Vector2.ONE).ok, "sprite importer rejects executable paths")
	_check(presenter.get_statistics().sprite_available, "failed sprite replacement retains existing representation")
	invalid_sprite = sprite.duplicate(true)
	invalid_sprite.maps = {"depth": "res://tests/visual/compositor-depth.svg"}
	invalid_sprite.depth_encoding = {"mode": "linear_offset", "min_m": -1, "max_m": 1, "reference": "authored_geometry"}
	_check(not presenter.load_sprite(invalid_sprite, Vector2.ONE).ok, "actor card does not silently pretend to reconstruct geometric depth")
	presenter.reset_entity("replacement:entity")
	_check(presenter.get_statistics().buffered_snapshots == 0, "explicit rebind discards old pose buffer")
	presenter.queue_free()
	await process_frame
	print(JSON.stringify({"suite": "compositor-snapshots", "checks": checks, "failures": failures, "render_evidence": false, "authority": "read_only_presentation"}))
	quit(0 if failures == 0 else 1)
