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
        check(lab.initialized,prefix+"initialized")
        var retired: Node=lab.ship
        check(lab.select_vessel(index),prefix+"selection_admitted")
        await ticks(4)
        check(not is_instance_valid(retired),prefix+"previous_body_retired")
        check(lab.coordinator.active_authorities(lab.SHIP_ID)==1,prefix+"one_vehicle_authority")
        check(lab.ship.docked,prefix+"replacement_secured")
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
        var preview: Dictionary=lab.ship.preview_disembark(lab.PLAYER,lab.ship.generation)
        check(bool(preview.accepted),prefix+"departure_preview_available")
        var obstacle:=StaticBody3D.new()
        var shape:=CollisionShape3D.new()
        var box:=BoxShape3D.new()
        box.size=Vector3(1.3,2.5,1.3)
        shape.shape=box
        obstacle.add_child(shape)
        lab.exterior.add_child(obstacle)
        obstacle.global_position=preview.position_m
        await ticks(3)
        check(not bool(lab.exit_ship().get("accepted",false)),prefix+"blocked_hatch_refused")
        check(lab.ship.occupant_id==lab.PLAYER and lab.actor.session.vehicle_id==lab.SHIP_ID,prefix+"blocked_exit_preserves_both_occupancy_records")
        check(absf(lab.ship.mass-empty_mass-100)<0.01 and lab.actor.freeze,prefix+"blocked_exit_preserves_crew_mass_and_exclusion")
        obstacle.queue_free()
        await ticks(3)
        var departure: Dictionary=lab.exit_ship()
        if check(bool(departure.get("accepted",false)),prefix+"clear_hatch_disembarks"):
            check(absf(lab.ship.mass-empty_mass)<0.01,prefix+"crew_mass_removed_once")
            check(not lab.actor.freeze and lab.actor.visible and lab.actor.collision_layer!=0,prefix+"departed_actor_reactivated")
            check(not bool(lab.board_ship(true).get("accepted",false)),prefix+"secured_airlock_access_cannot_be_reused")
            check(bool(lab.board_ship().get("accepted",false)),prefix+"ordinary_exterior_hatch_reboards")
            lab.actor.global_position=Vector3(100,100,100)
            lab.actor.linear_velocity=Vector3(7,8,9)
            lab.actor.angular_velocity=Vector3.ONE
            await ticks(3)
            check(lab.actor.global_position.distance_to(lab.ship.hull_transform().origin)<0.01,prefix+"seat_snapshot_position_follows_hull")
            check(lab.actor.global_basis.get_rotation_quaternion().angle_to(lab.ship.hull_basis().get_rotation_quaternion())<0.01,prefix+"seat_snapshot_orientation_follows_hull")
            check(lab.actor.linear_velocity.distance_to(lab.ship.velocity_at_hull_point(Vector3.ZERO))<0.01 and lab.actor.angular_velocity.distance_to(lab.ship.angular_velocity)<0.01,prefix+"seat_snapshot_velocity_and_spin_follow_hull")
        cases.append({"vessel_id":vessel_id,"empty_mass_kg":empty_mass,"generation":lab.ship.generation,
            "departure":departure,"vehicle_authorities":lab.coordinator.active_authorities(lab.SHIP_ID)})
        lab.queue_free()
        await ticks(3)
    print("ES_PHYSICAL_RESULT ",JSON.stringify({"suite":"expedition_variants","checks":checks,"failures":failures,
        "retained_failures":retained_failures,"cases":cases,"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),
        "fixture_setup":"planar actor initially placed at airlock; no traversal claim"}))
    quit(0 if failures==0 else 1)
