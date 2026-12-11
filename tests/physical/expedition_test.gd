extends SceneTree
## Full route uses actual body movement. No actor or vessel pose teleports complete it.
const EXPEDITION = preload("res://scenes/laboratories/physical/expedition.gd")
var lab: Node
var checks: int=0
var failures: int=0
var retained_failures: Array[String]=[]
var metrics: Dictionary={}
var began_tick: int=0
var capture_directory: String=""
var rendered_intervals_ms: Array[float]=[]
var previous_render_usec: int=0

func _initialize() -> void:
    print("ES_EXPEDITION_PROGRESS initialize")
    for argument: String in OS.get_cmdline_user_args():
        if argument.begins_with("--capture-directory="):
            capture_directory=argument.trim_prefix("--capture-directory=")
    call_deferred("_run")

func _process(_delta: float) -> bool:
    if not capture_directory.is_empty():
        var now: int=Time.get_ticks_usec()
        if previous_render_usec>0: rendered_intervals_ms.append(float(now-previous_render_usec)/1000.0)
        previous_render_usec=now
    return false

func check(value: bool,label: String) -> bool:
    checks+=1
    if not value:
        failures+=1
        retained_failures.append(label)
        push_error("EXPEDITION: "+label)
    return value

func ticks(count: int) -> void:
    var start: int=Engine.get_physics_frames()
    while Engine.get_physics_frames()-start<count:
        await physics_frame
        await process_frame

func capture(label: String) -> void:
    if capture_directory.is_empty(): return
    if not check(DisplayServer.get_name()!="headless","capture_requires_rendering:"+label): return
    DirAccess.make_dir_recursive_absolute(capture_directory)
    await process_frame
    await RenderingServer.frame_post_draw
    var frame: Image=root.get_texture().get_image()
    check(not frame.is_empty(),"rendered_frame_present:"+label)
    check(frame.save_png(capture_directory.path_join(label+".png"))==OK,"rendered_frame_saved:"+label)
    # Real viewport previews allow review even if the development executor is unavailable.
    # Originals remain the seven full-resolution PNGs in the evidence artifact.
    if label in ["01-interior-arrival","03-utility-cockpit","05-tethered-eva"]:
        var preview: Image=frame.duplicate()
        preview.resize(960,540,Image.INTERPOLATE_LANCZOS)
        var png: PackedByteArray=preview.save_png_to_buffer()
        var digest: HashingContext=HashingContext.new()
        digest.start(HashingContext.HASH_SHA256)
        digest.update(png)
        print("ES_RENDER_PREVIEW_BEGIN ",JSON.stringify({"label":label,"bytes":png.size(),
            "sha256":digest.finish().hex_encode(),"width":960,"height":540,"source":"actual_viewport"}))
        var encoded: String=Marshalls.raw_to_base64(png)
        for offset: int in range(0,encoded.length(),4096):
            print("ES_RENDER_PREVIEW_DATA ",label," ",offset," ",encoded.substr(offset,4096))
        print("ES_RENDER_PREVIEW_END ",label)

func fly_actor_to(target: Vector3,limit: int=600) -> bool:
    var start: int=Engine.get_physics_frames()
    while Engine.get_physics_frames()-start<limit:
        var error: Vector3=target-lab.actor.global_position
        var velocity: Vector3=lab.actor.linear_velocity
        if error.length()<0.25 and velocity.length()<0.55:
            lab.inject_input({"move":Vector3.ZERO,"brake":true})
            return true
        var desired: Vector3=error.limit_length(2.0)
        var local: Vector3=lab.actor.global_basis.transposed()*desired/float(lab.actor.session.profile.eva_speed_m_s)
        lab.inject_input({"move":local,"rotate":Vector3.ZERO})
        await physics_frame
        await process_frame
    return false

func _run() -> void:
    print("ES_EXPEDITION_PROGRESS constructing_lab")
    began_tick=Engine.get_physics_frames()
    lab=EXPEDITION.new()
    lab.external_control=true
    root.add_child(lab)
    print("ES_EXPEDITION_PROGRESS lab_added")
    await ticks(6)
    if not check(lab.initialized,"cumulative_lab_initializes_on_actual_backends"):
        _finish()
        return
    check(lab.actor is RigidBody2D,"starts_with_planar_actor")
    check(lab.coordinator.active_authorities(lab.PLAYER)==1,"initial_single_authority")
    check(lab.ship.docked,"initial_ship_uses_actual_docking_joint")
    check(lab.VESSELS.size()==5,"five_vessels_accessible_in_cumulative_lab")
    await capture("01-interior-arrival")
    lab.actor.session.inventory_ids=["inventory:survey-kit"]
    lab.actor.session.damage=0.125
    var equipment: Array=lab.actor.session.equipment_ids.duplicate()
    var walk_start: Vector3=lab.actor_position_m()
    var start: int=Engine.get_physics_frames()
    print("ES_EXPEDITION_PROGRESS walking")
    while lab.actor_position_m().x<18.9 and Engine.get_physics_frames()-start<1200:
        var p: Vector3=lab.actor_position_m()
        var jump: bool=p.x>3.0 and p.x<9.8 and Engine.get_physics_frames()%65<2
        lab.inject_input({"move":Vector3.RIGHT,"jump":jump})
        await physics_frame
        await process_frame
    lab.inject_input({"move":Vector3.ZERO,"brake":true})
    await ticks(45)
    metrics["interior_walk_distance_m"]=lab.actor_position_m().distance_to(walk_start)
    metrics["interior_arrival_m"]=str(lab.actor_position_m())
    metrics["interior_upright_error_rad"]=absf(wrapf(lab.actor.rotation,-PI,PI))
    if not check(lab.actor_position_m().distance_to(lab.interior_layout.hatch_m)<1.2,"walk_steps_slope_and_hatch_without_teleport"):
        _finish()
        return
    check(float(metrics.interior_upright_error_rad)<deg_to_rad(10.0) and lab.actor_position_m().y>0.65,"physical_self_righting_retained_after_obstacle_route")
    await capture("02-interior-hatch")
    print("ES_EXPEDITION_PROGRESS airlock")
    var previous_body: Node=lab.actor
    var queued: Dictionary=lab.interact()
    check(bool(queued.get("accepted",false)),"airlock_transfer_queued")
    await ticks(8)
    if not check(lab.actor is RigidBody3D,"authentic_2d_to_3d_body_handoff"):
        _finish()
        return
    check(not is_instance_valid(previous_body),"source_body_retired")
    check(lab.actor.generation==1,"generation_incremented_once")
    check(lab.actor.session.equipment_ids==equipment and lab.actor.session.inventory_ids==["inventory:survey-kit"],"equipment_inventory_references_preserved")
    check(is_equal_approx(lab.actor.session.damage,0.125),"damage_reference_preserved")
    check(lab.coordinator.active_authorities(lab.PLAYER)==1,"single_authority_after_handoff")
    if not check(lab.ship.occupant_id==lab.PLAYER and lab.actor.freeze,"boarding_has_exclusive_disabled_passenger"):
        _finish()
        return
    check(absf(lab.ship.mass-2500.0)<0.01,"seated_crew_mass_is_carried_by_ship")
    await capture("03-utility-cockpit")
    var stale: Dictionary=lab.coordinator.accept_command({"entity_id":lab.PLAYER,"generation":0,"sequence":100000,"tick":Engine.get_physics_frames()})
    check(not bool(stale.accepted),"stale_pretransfer_command_rejected")
    check(bool(lab.toggle_dock().accepted),"physical_dock_release")
    lab.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO})
    lab.navigation_assist=true
    start=Engine.get_physics_frames()
    var progress_tick: int=start
    print("ES_EXPEDITION_PROGRESS flight")
    while (not lab.ship.docked or lab.ship.global_position.z>-20.0) and Engine.get_physics_frames()-start<1600:
        if Engine.get_physics_frames()-progress_tick>=120:
            progress_tick=Engine.get_physics_frames()
            print("ES_EXPEDITION_PROGRESS flight_tick ",progress_tick," position ",lab.ship.global_position," velocity ",lab.ship.linear_velocity)
        await physics_frame
        await process_frame
    metrics["flight_distance_m"]=lab.ship.global_position.length()
    metrics["dock_position_m"]=str(lab.ship.global_position)
    if not check(lab.ship.docked and lab.ship.global_position.z<-25.0,"thrust_driven_flight_and_actual_destination_dock"):
        _finish()
        return
    await ticks(20)
    await capture("04-salvage-dock")
    check(bool(lab.exit_ship().accepted),"safe_disembark_to_eva")
    check(absf(lab.ship.mass-2400.0)<0.01,"disembark_restores_ship_mass")
    check(not lab.actor.freeze and lab.actor.visible,"actor_reactivated_after_disembark")
    check(bool(lab.toggle_tether().accepted),"eva_tether_attached")
    print("ES_EXPEDITION_PROGRESS eva")
    await capture("05-tethered-eva")
    var cargo: RigidBody3D=lab.exterior_layout.cargo
    var cargo_start: Vector3=cargo.global_position
    check(await fly_actor_to(cargo.global_position+Vector3(0,0,1.5)),"eva_thrust_to_physical_cargo")
    check(bool(lab.toggle_grab().accepted),"physical_cargo_grasp")
    lab.actor.release_tether()
    var carrying_target: Vector3=lab.ship.hull_point_to_world(Vector3(3.4,0,-1))
    check(await fly_actor_to(carrying_target),"carry_core_towards_vessel")
    await ticks(30)
    metrics["cargo_displacement_m"]=cargo.global_position.distance_to(cargo_start)
    check(float(metrics.cargo_displacement_m)>0.3,"recovery_moves_real_cargo")
    await capture("06-cargo-recovery")
    lab.toggle_grab()
    lab.actor.session.boots_armed=false
    lab.actor.magnetic=false
    check(await fly_actor_to(lab.ship.hull_point_to_world(lab.ship.model.definition.boarding_point_m)),"return_to_hatch_with_physical_thrust")
    check(bool(lab.board_ship().accepted),"return_to_spacecraft")
    check(lab.coordinator.active_authorities(lab.PLAYER)==1,"one_authority_through_complete_route")
    for key: String in lab.ledger: check(bool(lab.ledger[key]),"route_witness:"+key)
    metrics["transfers"]=lab.coordinator.receipts()
    metrics["event_count"]=lab.events.size()
    print("ES_EXPEDITION_PROGRESS returned")
    await capture("07-returned-to-vessel")
    _finish()

func _finish() -> void:
    metrics["actual_physics_ticks"]=Engine.get_physics_frames()-began_tick
    if is_instance_valid(lab):
        metrics["ledger"]=lab.ledger.duplicate(true)
        metrics["source_bound_scene"]="res://scenes/laboratories/physical/expedition.tscn"
    if not capture_directory.is_empty() and not rendered_intervals_ms.is_empty():
        rendered_intervals_ms.sort()
        metrics["presentation"]={"frame_count":rendered_intervals_ms.size(),
            "p50_ms":rendered_intervals_ms[int((rendered_intervals_ms.size()-1)*0.50)],
            "p95_ms":rendered_intervals_ms[int((rendered_intervals_ms.size()-1)*0.95)],
            "p99_ms":rendered_intervals_ms[int((rendered_intervals_ms.size()-1)*0.99)],
            "display_server":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),
            "renderer":RenderingServer.get_current_rendering_method(),"evidence_class":"rendered_functional_uncontrolled_host","owner_hardware_acceptance":false}
    print("ES_PHYSICAL_RESULT ",JSON.stringify({"suite":"expedition","checks":checks,"failures":failures,
        "retained_failures":retained_failures,"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),
        "metrics":metrics,"evidence_class":"actual_backend_cumulative_headless" if capture_directory.is_empty() else "rendered_functional_uncontrolled_host"}))
    quit(0 if failures==0 else 1)
