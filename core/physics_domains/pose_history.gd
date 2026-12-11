extends RefCounted
## Presentation-only fixed-boundary samples. Never writes a physical body.
var _entries: Dictionary={}
var _retired: Dictionary={}

func observe(record: Dictionary,tick: Variant) -> Dictionary:
    for field in ["entity_id","physics_domain","sector_id"]:
        if not record.get(field) is String:
            return {"accepted":false,"reason":"invalid_identity_or_tick"}
    var id: String=record["entity_id"]
    var generation: Variant=record.get("generation")
    var domain: String=record["physics_domain"]
    var sector: String=record["sector_id"]
    if id.is_empty() or sector.is_empty() or not generation is int or generation<0 or not tick is int or tick<0 or domain not in ["2d","3d"]:
        return {"accepted":false,"reason":"invalid_identity_or_tick"}
    var pose: Variant=record.get("pose_m")
    if not pose is Dictionary: return {"accepted":false,"reason":"missing_pose"}
    var p: Variant=_vector(pose.get("position_xyz"))
    var q: Variant=_quaternion(pose.get("quaternion_xyzw"))
    var v: Variant=_vector(record.get("linear_velocity_m_s"))
    var w: Variant=_vector(record.get("angular_velocity_rad_s"))
    if p==null or q==null or v==null or w==null: return {"accepted":false,"reason":"invalid_pose_or_velocity"}
    if domain=="2d" and (absf(p.z)>0.000001 or absf(v.z)>0.000001 or absf(q.x)+absf(q.y)>0.000001 or Vector2(w.x,w.y).length()>0.000001):
        return {"accepted":false,"reason":"nonplanar_physical_state"}
    if _retired.has(id) and generation<=int(_retired[id]):
        return {"accepted":false,"reason":"retired_generation"}
    var sample: Dictionary={"entity_id":id,"generation":generation,"physics_domain":domain,
        "sector_id":sector,"tick":tick,"position":p,"orientation":q,"velocity":v,"spin":w}
    if _entries.has(id):
        var entry: Dictionary=_entries[id]
        var current: Dictionary=entry.current
        if generation<int(current.generation) or tick<int(current.tick):
            return {"accepted":false,"reason":"stale_sample"}
        if generation==int(current.generation):
            if domain!=current.physics_domain or sector!=current.sector_id:
                return {"accepted":false,"reason":"frame_changed_without_generation"}
            if tick==int(current.tick): return {"accepted":false,"reason":"duplicate_fixed_tick"}
            entry.previous=current
            entry.current=sample
            return {"accepted":true,"reason":"advanced"}
    _entries[id]={"previous":sample.duplicate(true),"current":sample}
    return {"accepted":true,"reason":"reset_on_new_authority"}

func sample(entity_id: String,fraction: float) -> Dictionary:
    if not _entries.has(entity_id) or not is_finite(fraction): return {}
    var entry: Dictionary=_entries[entity_id]
    var a: Dictionary=entry.previous
    var b: Dictionary=entry.current
    var alpha: float=clampf(fraction,0.0,1.0)
    var p: Vector3=(a.position as Vector3).lerp(b.position,alpha)
    var q: Quaternion=(a.orientation as Quaternion).slerp(b.orientation,alpha).normalized()
    var v: Vector3=(a.velocity as Vector3).lerp(b.velocity,alpha)
    var w: Vector3=(a.spin as Vector3).lerp(b.spin,alpha)
    return {"entity_id":entity_id,"generation":b.generation,"physics_domain":b.physics_domain,
        "sector_id":b.sector_id,"presentation_only":true,"authoritative":false,
        "source_ticks":[a.tick,b.tick],"fraction":alpha,
        "pose_m":{"position_xyz":[p.x,p.y,p.z],"quaternion_xyzw":[q.x,q.y,q.z,q.w]},
        "linear_velocity_m_s":[v.x,v.y,v.z],"angular_velocity_rad_s":[w.x,w.y,w.z]}

func retire(entity_id: Variant,generation: Variant) -> bool:
    if not entity_id is String or not generation is int or generation<0: return false
    if not _entries.has(entity_id) or int(_entries[entity_id].current.generation)!=generation: return false
    _retired[entity_id]=generation
    _entries.erase(entity_id)
    return true

static func _vector(value: Variant) -> Variant:
    if not value is Array or value.size()!=3: return null
    for number in value:
        if not (number is float or number is int) or not is_finite(float(number)): return null
    var result:=Vector3(value[0],value[1],value[2])
    return result if result.is_finite() else null

static func _quaternion(value: Variant) -> Variant:
    if not value is Array or value.size()!=4: return null
    for number in value:
        if not (number is float or number is int) or not is_finite(float(number)): return null
    var q:=Quaternion(value[0],value[1],value[2],value[3])
    if absf(q.length_squared()-1.0)>0.0001: return null
    return q.normalized()
