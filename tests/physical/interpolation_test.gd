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
    adversarial(history,record)
    print("ES_PHYSICAL_RESULT ",JSON.stringify({"suite":"interpolation","checks":checks,"failures":failures,
        "retained_failures":retained_failures,"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),
        "evidence_class":"presentation_math_under_actual_backend_runtime"}))
    quit(0 if failures==0 else 1)

func adversarial(history: RefCounted,record: Dictionary) -> void:
    var malformed: Dictionary=record.duplicate(true)
    malformed.entity_id=42
    check(not bool(history.observe(malformed,15).accepted),"numeric_identity_rejected")
    malformed=record.duplicate(true)
    malformed.sector_id=42
    check(not bool(history.observe(malformed,15).accepted),"numeric_sector_rejected")
    malformed=record.duplicate(true)
    malformed.generation=2.0
    check(not bool(history.observe(malformed,15).accepted),"runtime_generation_float_rejected")
    check(not bool(history.observe(record,15.0).accepted),"runtime_tick_float_rejected")
    check(not bool(history.observe(record,15.5).accepted),"fractional_tick_rejected")
    malformed=record.duplicate(true)
    malformed.sector_id="frame:unannounced"
    check(not bool(history.observe(malformed,15).accepted),"same_generation_sector_change_rejected")
    malformed=record.duplicate(true)
    malformed.pose_m.position_xyz=[1e100,0.0,0.0]
    check(not bool(history.observe(malformed,15).accepted),"vector_narrowing_overflow_rejected")
    malformed=record.duplicate(true)
    malformed.linear_velocity_m_s=[NAN,0.0,0.0]
    check(not bool(history.observe(malformed,15).accepted),"nonfinite_velocity_rejected")
    check(history.sample("presentation:test",NAN).is_empty(),"nonfinite_fraction_rejected")
    check(not history.retire("presentation:test",1),"wrong_generation_retirement_rejected")
    check(not history.retire("presentation:test",2.0),"float_generation_retirement_rejected")
    check(not history.sample("presentation:test",0.5).is_empty(),"rejected_retirement_preserves_history")
    var planar: Dictionary=record.duplicate(true)
    planar.entity_id="presentation:planar"
    planar.generation=0
    planar.physics_domain="2d"
    planar.pose_m={"position_xyz":[0.0,0.0,0.0],"quaternion_xyzw":[0.0,0.0,0.0,1.0]}
    planar.linear_velocity_m_s=[0.0,0.0,0.0]
    planar.angular_velocity_rad_s=[0.0,0.0,0.0]
    malformed=planar.duplicate(true)
    malformed.pose_m.position_xyz[2]=0.1
    check(not bool(history.observe(malformed,15).accepted),"planar_position_z_rejected")
    malformed=planar.duplicate(true)
    malformed.linear_velocity_m_s[2]=0.1
    check(not bool(history.observe(malformed,15).accepted),"planar_velocity_z_rejected")
    malformed=planar.duplicate(true)
    var tilt:=Quaternion(Vector3.RIGHT,0.2)
    malformed.pose_m.quaternion_xyzw=[tilt.x,tilt.y,tilt.z,tilt.w]
    check(not bool(history.observe(malformed,15).accepted),"planar_tilt_rejected")
    malformed=planar.duplicate(true)
    malformed.angular_velocity_rad_s[0]=0.1
    check(not bool(history.observe(malformed,15).accepted),"planar_spin_xy_rejected")
    quaternion_sign_case(planar)
    var next_authority: Dictionary=record.duplicate(true)
    next_authority.generation=3
    next_authority.pose_m.position_xyz=[99.0,0.0,0.0]
    check(bool(history.observe(next_authority,14).accepted),"same_tick_new_generation_resets")
    var sampled: Dictionary=history.sample("presentation:test",0.2)
    check(sampled.source_ticks==[14,14] and sampled.pose_m.position_xyz==[99.0,0.0,0.0],"same_tick_authority_change_has_no_old_frame_interpolation")
    check(not bool(history.observe(record,15).accepted),"old_authority_cannot_advance_new_generation")

func quaternion_sign_case(record: Dictionary) -> void:
    var signs=HISTORY.new()
    var signed_record: Dictionary=record.duplicate(true)
    signed_record.physics_domain="3d"
    var expected:=Quaternion(Vector3.UP,PI*0.7)
    signed_record.pose_m.quaternion_xyzw=[expected.x,expected.y,expected.z,expected.w]
    check(bool(signs.observe(signed_record,1).accepted),"antipodal_fixture_initial")
    signed_record.pose_m.quaternion_xyzw=[-expected.x,-expected.y,-expected.z,-expected.w]
    check(bool(signs.observe(signed_record,2).accepted),"antipodal_equivalent_sample")
    var sampled: Dictionary=signs.sample("presentation:planar",0.5)
    var components: Array=sampled.pose_m.quaternion_xyzw
    var orientation:=Quaternion(components[0],components[1],components[2],components[3])
    check(absf(absf(orientation.dot(expected))-1.0)<0.000001,"antipodal_quaternions_do_not_invent_rotation")
