extends SceneTree
## Airlock interaction fixtures; initial actor placement is not a traversal witness.
const EXPEDITION=preload("res://scenes/laboratories/physical/expedition.gd")
var checks: int=0
var failures: int=0
var retained_failures: Array[String]=[]
var cases: Array[Dictionary]=[]
func _initialize() -> void: call_deferred("_run")
func check(value: bool,label: String) -> bool:
    checks+=1
    if not value:
        failures+=1
        retained_failures.append(label)
        push_error("EXPEDITION_VARIANT: "+label)
    return value
func exact_integer_sequence(expected: Array, observed: Variant) -> bool:
    if not observed is Array or expected.size()!=observed.size(): return false
    for index in range(expected.size()):
        var value: Variant = observed[index]
        if not (value is int or value is float): return false
        var number: float = float(value)
        if not is_finite(number) or number!=floor(number) or number<0.0 or number>9007199254740991.0: return false
        if number!=float(expected[index]): return false
    return true

func ticks(count: int) -> void:
    var begin: int=Engine.get_physics_frames()
    while Engine.get_physics_frames()-begin<count:
        await physics_frame
        await process_frame
func _run() -> void:
    for index in range(5):
        var lab=EXPEDITION.new()
        lab.external_control=true
        root.add_child(lab)
        await ticks(4)
        var vessel_id: String=lab.VESSELS[index]
        var prefix: String=vessel_id+":"
        var capture_readback: Dictionary = {}
        check(lab.initialized,prefix+"initialized")
        var retired: Node=lab.ship
        check(lab.select_vessel(index),prefix+"selection_admitted")
        await ticks(4)
        check(not is_instance_valid(retired),prefix+"previous_body_retired")
        check(lab.coordinator.active_authorities(lab.SHIP_ID)==1,prefix+"one_vehicle_authority")
        check(lab.ship.docked,prefix+"replacement_secured")
        var docking: Dictionary = lab.mechanics.docks[lab.ship.get_instance_id()]
        var port: Vector3 = lab.ship.model.definition.docking_port_m
        check(docking.joint.global_position.distance_to(lab.ship.hull_point_to_world(port)) < 0.001,
            prefix+"real_dock_joint_uses_catalog_bow_port")

        for gravity_step in range(index % 4): lab.cycle_gravity()
        var restored_actor=lab._actor_factory_2d(lab.actor.snapshot())
        check(restored_actor.import_physical_state(lab.actor.export_physical_state()) and restored_actor.gravity_m_s2.is_equal_approx(lab.interior_gravity_m_s2()),prefix+"destination_factory_preserves_selected_interior_field")
        restored_actor.free()
        var empty_mass: float=lab.ship.mass
        lab.actor.position=Vector2(19.2,-1.1)*64.0
        lab.actor.linear_velocity=Vector2.ZERO
        lab.actor.angular_velocity=0.0
        await ticks(2)
        check(bool(lab.interact().get("accepted",false)),prefix+"airlock_transaction_queued")
        var duplicate: Dictionary=lab.interact()
        check(not bool(duplicate.get("accepted",false)) and str(duplicate.get("reason",""))=="airlock_handoff_pending",prefix+"duplicate_interaction_preserves_pending_handoff")
        check(not lab.select_vessel((index+1)%5),prefix+"selection_blocked_during_handoff")
        await ticks(8)
        if not check(lab.actor is RigidBody3D and lab.ship.occupant_id==lab.PLAYER,prefix+"secured_airlock_boards_actual_vessel"):
            lab.queue_free()
            await ticks(3)
            continue
        check(lab.actor.freeze and not lab.actor.visible and lab.actor.collision_layer==0,prefix+"passenger_participation_removed")
        check(absf(lab.ship.mass-empty_mass-100)<0.01,prefix+"crew_mass_carried")
        var coordinated_actor: Dictionary = lab.coordinator.snapshot(lab.PLAYER)
        var live_actor: Dictionary = lab.actor.snapshot()
        check(coordinated_actor.state.physical_inertia_kg_m2==live_actor.state.physical_inertia_kg_m2 and float(coordinated_actor.state.physical_inertia_kg_m2[0])>0.0 and float(coordinated_actor.state.physical_inertia_kg_m2[1])>0.0,prefix+"coordinator_exposes_live_volumetric_actor_inertia")
        check(coordinated_actor.state.physical_geometry==live_actor.state.physical_geometry,prefix+"coordinator_and_direct_actor_geometry_agree")
        var preview: Dictionary=lab.ship.preview_disembark(lab.PLAYER,lab.ship.generation)
        check(bool(preview.accepted),prefix+"departure_preview_available")
        var obstacle:=StaticBody3D.new()
        var shape:=CollisionShape3D.new()
        var box:=BoxShape3D.new()
        box.size=Vector3(0.4,2.0,0.4)
        var hull_clearance: float = float(lab.ship.model.definition.boarding_point_m.x) - box.size.x*0.5 - float(lab.ship.model.definition.size_m.x)*0.5
        check(hull_clearance>0.1,prefix+"hatch_blocker_clears_vessel_hull")
        shape.shape=box
        obstacle.add_child(shape)
        lab.exterior.add_child(obstacle)
        obstacle.global_position=preview.position_m
        await ticks(3)
        var blocked_departure: Dictionary = lab.exit_ship()
        check(not bool(blocked_departure.get("accepted",false)) and str(blocked_departure.get("reason",""))=="departure_volume_blocked",prefix+"blocked_hatch_refused")
        check(lab.ship.occupant_id==lab.PLAYER and lab.actor.session.vehicle_id==lab.SHIP_ID,prefix+"blocked_exit_preserves_both_occupancy_records")
        check(absf(lab.ship.mass-empty_mass-100)<0.01 and lab.actor.freeze,prefix+"blocked_exit_preserves_crew_mass_and_exclusion")
        obstacle.queue_free()
        await ticks(3)
        var departure: Dictionary=lab.exit_ship()
        if check(bool(departure.get("accepted",false)),prefix+"clear_hatch_disembarks"):
            check(absf(lab.ship.mass-empty_mass)<0.01,prefix+"crew_mass_removed_once")
            check(not lab.actor.freeze and lab.actor.visible and lab.actor.collision_layer!=0,prefix+"departed_actor_reactivated")
            check(not bool(lab.board_ship(true).get("accepted",false)),prefix+"secured_airlock_access_cannot_be_reused")
            if index == 0:
                lab.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO,"crouch":true})
                await ticks(5)
                var compact_board: Dictionary = lab.board_ship()
                check(not bool(compact_board.get("accepted",false)) and str(compact_board.get("reason",""))=="compact_geometry_not_represented",prefix+"compact_actor_boarding_refused_before_capture")
                check(lab.ship.occupant_id.is_empty() and lab.actor.session.vehicle_id.is_empty() and absf(lab.ship.mass-empty_mass)<0.01 and not lab.actor.freeze,prefix+"compact_board_refusal_preserves_mass_and_both_authorities")
                lab.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO,"crouch":false})
                await ticks(8)
                check(lab.actor.physical_geometry_state().status=="standing_settled",prefix+"actor_stands_and_native_geometry_settles")
            check(bool(lab.board_ship().get("accepted",false)),prefix+"ordinary_exterior_hatch_reboards")
            lab.actor.global_position=Vector3(100,100,100)
            lab.actor.linear_velocity=Vector3(7,8,9)
            lab.actor.angular_velocity=Vector3.ONE
            await ticks(3)
            check(lab.actor.global_position.distance_to(lab.ship.hull_transform().origin)<0.01,prefix+"seat_snapshot_position_follows_hull")
            check(lab.actor.global_basis.get_rotation_quaternion().angle_to(lab.ship.hull_basis().get_rotation_quaternion())<0.01,prefix+"seat_snapshot_orientation_follows_hull")
            check(lab.actor.linear_velocity.distance_to(lab.ship.velocity_at_hull_point(Vector3.ZERO))<0.01 and lab.actor.angular_velocity.distance_to(lab.ship.angular_velocity)<0.01,prefix+"seat_snapshot_velocity_and_spin_follow_hull")
        if lab.ship.occupant_id == lab.PLAYER:
            var tow_point: Vector3 = lab.ship.model.definition.tow_point_m
            var cargo: RigidBody3D = lab.exterior_layout.cargo
            # Declared attachment fixture, not a completed salvage-traversal witness.
            cargo.global_position = lab.ship.hull_point_to_world(tow_point) + Vector3(0,0,7.0)
            cargo.linear_velocity = Vector3.ZERO
            cargo.angular_velocity = Vector3.ZERO
            await ticks(2)
            var attached: Dictionary = lab.toggle_tether()
            if check(bool(attached.get("accepted",false)),prefix+"tow_reach_measured_from_authored_anchor"):
                var tow_id: String = attached.tow_id
                var tow: Dictionary = lab.mechanics.tows[tow_id]
                check((tow.ship_anchor as Vector3).is_equal_approx(tow_point),prefix+"tow_retains_catalog_attachment_point")
                var initial_length: float = tow.length_m
                lab.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO,"reel":1.0})
                await ticks(3)
                lab.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO})
                check(float(tow.length_m) < initial_length and float(tow.work_j) > 0.0,prefix+"pilot_reel_moves_real_winch_and_records_work")
                check(bool(lab.toggle_tether().get("accepted",false)) and not lab.mechanics.tows.has(tow_id),prefix+"tow_release_removes_physical_link")
        if index == 0:
            # Exercise a flying vessel; docked vessels correctly reject pilot commands.
            check(bool(lab.toggle_dock().get("accepted",false)) and not lab.ship.docked,prefix+"ui_fixture_releases_physical_dock")
            lab.inject_input({"translation":Vector3(0.1,0.0,-0.2),"rotation":Vector3(0.1,0.0,0.0)})
            await ticks(3)
            check(lab.ship.model.command.translation.length()>0.05 and lab.ship.model.command.rotation.length()>0.05,prefix+"ui_fixture_establishes_nonzero_pilot_command")
            # Exercise actual focused-widget ownership against the polled input path.
            lab.external_control = false
            lab._capture_button.grab_focus()
            lab._mouse_delta = Vector2(120.0,80.0)
            var before_ui_sequence: int = lab.ship.model.last_sequence
            Input.action_press("es_up")
            Input.action_press("es_yaw_left")
            await ticks(4)
            check(lab.get_viewport().gui_get_focus_owner()==lab._capture_button and lab.ship.model.command.translation==Vector3.ZERO and lab.ship.model.command.rotation==Vector3.ZERO,prefix+"focused_widget_blocks_global_thrust_and_look")
            check(lab.ship.model.last_sequence>before_ui_sequence and lab._mouse_delta==Vector2.ZERO,prefix+"focused_widget_publishes_fresh_neutral_and_discards_mouse")
            Input.action_release("es_up")
            Input.action_release("es_yaw_left")
            Input.action_press("ui_cancel")
            Input.action_press("es_dock") # Controller B is also a gameplay docking action.
            await ticks(1)
            Input.action_release("ui_cancel")
            Input.action_release("es_dock")
            check(lab.get_viewport().gui_get_focus_owner()==null and lab.ship.model.command.translation==Vector3.ZERO and not lab.ship.docked,prefix+"cancel_returns_focus_without_latched_thrust_or_docking")
            lab.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO})
            var export_identity: Dictionary = lab.PERFORMANCE_CAPTURE.declared_build_identity({"source":{"commit":"fixture"},"dependency_receipt":{"native":"fixture-native"},"experimental_native_override":{"algorithm":"fixture"},"native_library_layout":[{"sha256":"fixture-sha"}]},"PROVENANCE.json")
            check(export_identity.declared_dependencies.native=="fixture-native" and export_identity.experimental_native_override.algorithm=="fixture" and export_identity.native_library_layout[0].sha256=="fixture-sha",prefix+"capture_retains_export_dependencies_and_native_override")
            check(export_identity.runtime_binary_hashes_verified==false and lab.PERFORMANCE_CAPTURE.declared_build_identity(null,"missing").status=="missing_or_invalid_provenance",prefix+"capture_does_not_claim_runtime_rehash")
            check(bool(lab.begin_performance_capture(0.25).accepted),prefix+"explicit_wall_clock_capture_begins")
            check(not bool(lab.begin_performance_capture(0.25).accepted),prefix+"duplicate_capture_start_preserves_recording")
            var deadline: int = Time.get_ticks_msec() + 3000
            while lab.performance_capture.active and Time.get_ticks_msec() < deadline:
                await process_frame
            await ticks(2)
            var capture: Dictionary = lab.last_performance_capture
            check(not lab.performance_capture.active and bool(capture.get("accepted",false)),prefix+"capture_finishes_by_wall_clock")
            check(int(capture.get("frame_interval_ms",{}).get("count",0)) > 0 and float(capture.get("average_sampled_fps",0)) > 0.0,
                prefix+"capture_contains_actual_frame_intervals")
            check(int(capture.get("actual_physics_ticks",0)) > 0 and int(capture.get("parent_control_callback_us",{}).get("count",0)) > 0,
                prefix+"capture_contains_real_fixed_tick_activity")
            check(capture.get("owner_hardware_acceptance",true) == false and capture.get("headless",false) == (DisplayServer.get_name()=="headless"),
                prefix+"capture_does_not_promote_host_to_owner_acceptance")
            check(str(capture.get("source",{}).get("commit","")).length() == 40,prefix+"capture_records_exact_staged_source")
            check(capture.get("logical_viewport_size",[]).size()==2 and capture.get("window_pixels",[]).size()==2 and not capture.has("viewport_pixels"),prefix+"capture_distinguishes_canvas_and_window_dimensions")
            var build_identity: Dictionary = capture.get("build_identity",{})
            check(build_identity.get("status","")=="declared_receipt_not_rehashed" and not build_identity.get("declared_dependencies",{}).is_empty() and build_identity.get("runtime_binary_hashes_verified",true)==false,prefix+"capture_records_declared_native_identity_with_explicit_scope")
            check(bool(lab.last_performance_file.get("accepted",false)) and FileAccess.file_exists(str(lab.last_performance_file.get("path",""))),
                prefix+"capture_saved_as_readable_json")
            if bool(lab.last_performance_file.get("accepted",false)):
                var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(lab.last_performance_file.path))
                # The timer produces integer microseconds. Preserve those exactly.
                # Godot decimal-to-double parsing can round a derived millisecond
                # summary by a few ULPs even with full-precision JSON output.
                var exact_samples: bool = saved is Dictionary and exact_integer_sequence(capture.raw_frame_intervals_us,saved.get("raw_frame_intervals_us"))
                check(exact_samples,prefix+"saved_capture_preserves_every_integer_microsecond")
                if exact_samples and not saved.raw_frame_intervals_us.is_empty():
                    var changed_sample: Array = saved.raw_frame_intervals_us.duplicate()
                    changed_sample[0] = float(changed_sample[0])+1.0
                    check(not exact_integer_sequence(capture.raw_frame_intervals_us,changed_sample) and not exact_integer_sequence([capture.frame_interval_ms.count],[float(saved.frame_interval_ms.count)+1.0]),prefix+"one_microsecond_or_count_corruption_is_rejected")
                var numeric_match: bool = saved is Dictionary and saved.get("frame_interval_ms") is Dictionary
                var maximum_error_ms: float = 0.0
                var roundoff: Dictionary = {}
                if numeric_match:
                    var expected: Dictionary = capture.frame_interval_ms
                    var observed: Dictionary = saved.frame_interval_ms
                    numeric_match = observed.size()==expected.size() and exact_integer_sequence([expected.count],[observed.get("count")])
                    for key: String in expected:
                        var wanted: float = float(expected[key])
                        var actual: float = float(observed.get(key,NAN))
                        var difference: float = absf(actual-wanted)
                        var allowed: float = 0.0 if key=="count" else 0.000000001
                        numeric_match = numeric_match and observed.has(key) and is_finite(actual) and difference<=allowed
                        maximum_error_ms = maxf(maximum_error_ms,difference)
                        if actual!=wanted:
                            roundoff[key]={"error_ms":difference,"before_bytes":var_to_bytes(wanted).hex_encode(),"after_bytes":var_to_bytes(actual).hex_encode()}
                    capture_readback={"count_type_before":typeof(expected.count),"count_type_after":typeof(observed.count),
                        "expected":expected,"observed":observed,"exact_integer_microseconds":exact_samples,
                        "summary_maximum_error_ms":maximum_error_ms,"summary_error_limit_ms":0.000000001,"roundoff":roundoff,
                        "scope":"one-picosecond JSON summary readback bound; physical gates unchanged"}
                check(numeric_match,prefix+"saved_capture_summaries_preserve_sub_timer_precision")
                DirAccess.remove_absolute(lab.last_performance_file.absolute_path)
        cases.append({"vessel_id":vessel_id,"empty_mass_kg":empty_mass,"generation":lab.ship.generation,
            "departure":departure,"vehicle_authorities":lab.coordinator.active_authorities(lab.SHIP_ID),
            "hatch_blocker_hull_clearance_m":hull_clearance,"capture_readback":capture_readback})
        lab.queue_free()
        await ticks(3)
    print("ES_PHYSICAL_RESULT ",JSON.stringify({"suite":"expedition_variants","checks":checks,"failures":failures,
        "retained_failures":retained_failures,"cases":cases,"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),
        "fixture_setup":"planar actor initially placed at airlock; cargo placed near vessel tow point for attachment checks; no traversal claim"}))
    quit(0 if failures==0 else 1)
