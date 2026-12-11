extends RefCounted
## Pure dormant-pose admission. No nodes, physics world, simulation or state mutation.
## Capsule vs authored oriented-box proxies matches the fixture's clearance query.
const Layout = preload("res://presentation/spatial_006/layout_guard.gd")

static func inspect(source: Variant, saved: Dictionary, accepted_gate_passability: Dictionary = {}) -> Dictionary:
	var checked := Layout.read(source)
	if not checked.ok:
		return {"ok":false,"reason":"Invalid spatial sidecar.","errors":checked.errors}
	var layout: Dictionary=checked.layout
	if saved.get("schema_version")!=1 or saved.get("environment_id")!=layout.environment_id:
		return {"ok":false,"reason":"Saved actor identity or schema does not match the destination."}
	var raw: Variant=saved.get("position_art_m")
	if not _vector(raw,3):return {"ok":false,"reason":"Saved actor position must be three finite numbers."}
	if not _number(saved.get("facing",1.0)) or not saved.get("crouching",false) is bool:
		return {"ok":false,"reason":"Saved facing must be finite and crouching boolean."}
	for key in accepted_gate_passability:
		if not key is String or not accepted_gate_passability[key] is bool:
			return {"ok":false,"reason":"Accepted gate passability must map machine IDs to booleans."}
	var point:=Vector3(raw[0],raw[1],raw[2])
	var pixels:=Layout.art_to_pixel(layout,point)
	if pixels.x<0 or pixels.x>float(layout.image_size_px[0]) or pixels.y<0 or pixels.y>float(layout.image_size_px[1])+8:
		return {"ok":false,"reason":"Saved pose lies outside the authored source frame."}
	var lane:="default"
	var plane_valid:=absf(point.z-float(layout.actor.get("z_m",0.04)))<0.001
	for item in layout.get("lanes",[]):
		if absf(point.z-float(item.z_m))<0.001:
			plane_valid=true;lane=str(item.id)
	if not plane_valid:return {"ok":false,"reason":"Saved pose uses an unauthored traversal plane."}
	if saved.has("lane") and str(saved.lane)!=lane:
		return {"ok":false,"reason":"Saved lane identity disagrees with its position."}
	var height:=float(layout.actor.crouch_height_m if saved.get("crouching",false) else layout.actor.height_m)
	var radius:=float(layout.actor.radius_m)*0.98
	# Exactly the deliberately inset, foot-lifted query used by traversal_fixture.can_place_at.
	var bottom:=Vector2(point.x,point.y+0.028+radius)
	var top:=Vector2(point.x,point.y+height+0.008-radius)
	for section in ["surfaces","obstacles"]:
		for proxy in layout.get(section,[]):
			if not proxy.get("fixture_collision",true):continue
			var machine_id:=str(proxy.get("machinery_id",""))
			if not machine_id.is_empty() and accepted_gate_passability.get(machine_id,false):continue
			var thickness:=float(proxy.get("thickness_m",0.08))
			var depth:=clampf(float(proxy.get("depth_m",1.0)),0.05,4.0)
			var z_distance:=maxf(0.0,absf(point.z-float(proxy.get("z_m",0.04)))-depth*0.5)
			if z_distance>=radius:continue
			for index in range(1,proxy.points_px.size()):
				var a3:=Layout.pixel_to_art(layout,_v2(proxy.points_px[index-1]),0)
				var b3:=Layout.pixel_to_art(layout,_v2(proxy.points_px[index]),0)
				var a:=Vector2(a3.x,a3.y);var b:=Vector2(b3.x,b3.y)
				var direction:=(b-a).normalized();var normal:=Vector2(-direction.y,direction.x)
				var side:=str(proxy.get("solid_side","center" if section=="obstacles" else "below"))
				var center:=(a+b)*0.5+normal*thickness*(0.5 if side=="above" else (-0.5 if side=="below" else 0.0))
				var local_bottom:=Vector2((bottom-center).dot(direction),(bottom-center).dot(normal))
				var local_top:=Vector2((top-center).dot(direction),(top-center).dot(normal))
				var half:=Vector2((a.distance_to(b)+0.015)*0.5,thickness*0.5)
				var distance_sq:=_segment_rect_distance_squared(local_bottom,local_top,half)+z_distance*z_distance
				if distance_sq<radius*radius-0.000001:
					return {"ok":false,"reason":"Saved capsule overlaps authored collision geometry.","proxy_id":proxy.id,"segment":index-1,"distance_squared":distance_sq}
	return {"ok":true,"environment_id":layout.environment_id,"lane":lane,"validation":"finite identity, authored plane, frame bounds and independent capsule/proxy overlap","historical_reachability_proven":false}

static func _segment_rect_distance_squared(a: Vector2,b: Vector2,half: Vector2) -> float:
	if absf(a.x)<=half.x and absf(a.y)<=half.y:return 0.0
	if absf(b.x)<=half.x and absf(b.y)<=half.y:return 0.0
	var corners: Array[Vector2]=[Vector2(-half.x,-half.y),Vector2(half.x,-half.y),Vector2(half.x,half.y),Vector2(-half.x,half.y)]
	var closest:=INF
	for index in 4:
		var c:=corners[index];var d:=corners[(index+1)%4]
		if Geometry2D.segment_intersects_segment(a,b,c,d)!=null:return 0.0
		closest=minf(closest,_point_segment_distance_squared(a,c,d))
		closest=minf(closest,_point_segment_distance_squared(b,c,d))
		closest=minf(closest,_point_segment_distance_squared(c,a,b))
		closest=minf(closest,_point_segment_distance_squared(d,a,b))
	return closest

static func _point_segment_distance_squared(point: Vector2,a: Vector2,b: Vector2) -> float:
	var delta:=b-a
	var fraction:=clampf((point-a).dot(delta)/maxf(delta.length_squared(),0.00000001),0,1)
	return point.distance_squared_to(a+delta*fraction)

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
static func _vector(value: Variant,count: int) -> bool:
	if not value is Array or value.size()!=count:return false
	for part in value:
		if not _number(part):return false
	return true
static func _v2(value: Array) -> Vector2:return Vector2(float(value[0]),float(value[1]))
