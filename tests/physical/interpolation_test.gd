extends SceneTree
const HISTORY=preload("res://core/physics_domains/pose_history.gd")
var checks: int=0
var failures: int=0
var retained_failures: Array[String]=[]
func check(value: bool,label: String) -> void:
    checks+=1
    if not value:
        failures+=1
        retained_failures.append(label)
        push_error(label)
func _initialize() -> void:
    call_deferred("_run")
func _run() -> void:
    var history=HISTORY.new()
    var record: Dictionary={"entity_id":"presentation:test","generation":0,"physics_domain":"2d","sector_id":"frame:one",
        "pose_m":{"position_xyz":[0.0,0.0,0.0],"quaternion_xyzw":[0.0,0.0,0.0,1.0]},
        "linear_velocity_m_s":[1.0,0.0,0.0],"angular_velocity_rad_s":[0.0,0.0,1.0]}
    check(bool(history.observe(record,10).accepted),"initial_sample")
    check(history.sample("presentation:test",0.5).source_ticks==[10,10],"first_sample_does_not_invent_history")
    record.pose_m.position_xyz=[2.0,0.0,0.0]
    var q:=Quaternion(Vector3(0,0,1),PI*0.5)
    record.pose_m.quaternion_xyzw=[q.x,q.y,q.z,q.w]
    check(bool(history.observe(record,11).accepted),"next_fixed_sample")
    var middle: Dictionary=history.sample("presentation:test",0.5)
    check(absf(float(middle.pose_m.position_xyz[0])-1.0)<0.000001,"linear_position_interpolation")
    var mq: Array=middle.pose_m.quaternion_xyzw
    check(absf(Quaternion(mq[0],mq[1],mq[2],mq[3]).get_angle()-PI*0.25)<0.000001,"quaternion_interpolation")
    check(bool(middle.presentation_only) and not bool(middle.authoritative),"presentation_cannot_claim_authority")
    check(history.sample("presentation:test",-2.0).pose_m.position_xyz==[0.0,0.0,0.0],"fraction_low_clamped")
    check(history.sample("presentation:test",2.0).pose_m.position_xyz==[2.0,0.0,0.0],"fraction_high_clamped")
    check(not bool(history.observe(record,11).accepted),"duplicate_tick_rejected")
    check(not bool(history.observe(record,9).accepted),"stale_tick_rejected")
    record.physics_domain="3d"
    check(not bool(history.observe(record,12).accepted),"same_generation_domain_change_rejected")
    record.generation=1
    record.sector_id="frame:two"
    record.pose_m.position_xyz=[40.0,5.0,2.0]
    check(bool(history.observe(record,12).accepted),"new_authority_resets_history")
    check(history.sample("presentation:test",0.1).pose_m.position_xyz==[40.0,5.0,2.0],"no_interpolation_between_domains")
    var malformed: Dictionary=record.duplicate(true)
    malformed.pose_m.quaternion_xyzw=[0.0,0.0,0.0,2.0]
    check(not bool(history.observe(malformed,13).accepted),"nonunit_quaternion_rejected")
    check(history.retire("presentation:test",1),"retire_current_generation")
    check(history.sample("presentation:test",0.5).is_empty(),"retired_representation_removed")
    check(not bool(history.observe(record,14).accepted),"retired_generation_not_resurrected")
    record.generation=2
    check(bool(history.observe(record,14).accepted),"new_generation_reuse")
    check(history.sample("unknown",0.5).is_empty(),"unknown_entity_empty")
    print("ES_PHYSICAL_RESULT ",JSON.stringify({"suite":"interpolation","checks":checks,"failures":failures,
        "retained_failures":retained_failures,"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),
        "evidence_class":"presentation_math_under_actual_backend_runtime"}))
    quit(0 if failures==0 else 1)
