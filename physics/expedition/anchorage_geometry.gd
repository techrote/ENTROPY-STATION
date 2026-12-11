extends RefCounted
## Continuous physical geometry registered to the habitat generator's metre graph.
## No body position is authored by the renderer. Shafts are real connected space.
const PPM: float = 64.0

static func vec(value: Array) -> Vector3:
	return Vector3(float(value[0]),float(value[1]),float(value[2]))

static func canvas(value: Vector3) -> Vector2:
	return Vector2(value.x,-value.y)*PPM

static func wall(host: Node2D, id: String, centre: Vector3, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = id.replace(":","_")
	body.position = canvas(centre)
	body.collision_layer = 1
	body.collision_mask = 14
	body.set_meta("es_magnetic",true)
	body.set_meta("entity_id",id)
	host.add_child(body)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size*PPM
	shape.shape = rectangle
	body.add_child(shape)
	body.set_meta("centre_m",[centre.x,centre.y,centre.z])
	body.set_meta("size_m",[size.x,size.y])
	return body

static func _span(host: Node2D, id: String, lo: float, hi: float, y: float, openings: Array, rows: Array) -> void:
	var pieces: Array = [[lo,hi]]
	for opening: Array in openings:
		var next: Array = []
		for piece: Array in pieces:
			if float(opening[1])<=float(piece[0]) or float(opening[0])>=float(piece[1]):
				next.append(piece)
			else:
				if float(opening[0])>float(piece[0]): next.append([piece[0],opening[0]])
				if float(opening[1])<float(piece[1]): next.append([opening[1],piece[1]])
		pieces=next
	for i in range(pieces.size()):
		var piece: Array=pieces[i]
		var centre:=Vector3((float(piece[0])+float(piece[1]))*0.5,y,0)
		var size:=Vector2(float(piece[1])-float(piece[0]),0.5)
		wall(host,id+":%d"%i,centre,size)
		rows.append({"id":id+":%d"%i,"centre_m":[centre.x,centre.y,0],"size_m":[size.x,size.y],"kind":"deck"})

static func build(host: Node2D, world: Dictionary) -> Dictionary:
	var regions: Array=[]
	var by_id: Dictionary={}
	var colliders: Array=[]
	var hatches: Dictionary={}
	var shafts: Array=[]
	var tether_anchors: Array=[]
	for room: Dictionary in world.sectors:
		by_id[str(room.id)]=room
		regions.append({"sector_id":room.id,"alias":room.alias,"origin_m":room.origin_m.duplicate(),"extent_m":room.extent_m.duplicate()})
	# Side routes connect actual authored rooms; the former survey avatar's
	# menu transition is replaced by a climbable shaft and open aperture.
	for spec: Dictionary in [{"route":"bypass_west","room":"workshop","branch":"service_bypass","end":"entry"},
		{"route":"bypass_east","room":"archive","branch":"service_bypass","end":"exit"},
		{"route":"scar_access","room":"coolant_gallery","branch":"scar","end":"service"}]:
		var main: Dictionary=by_id[world.roles[spec.room]]
		var branch: Dictionary=by_id[world.roles[spec.branch]]
		var origin: Vector3=vec(branch.origin_m)
		var x: float=origin.x+1.6 if spec.end=="entry" else origin.x+float(branch.extent_m[0])-1.6
		if spec.end=="service": x=origin.x+float(branch.extent_m[0])*0.5
		var bottom: float=minf(0.0,origin.y)
		var top: float=maxf(float(main.extent_m[1]),origin.y+float(branch.extent_m[1]))
		var shaft: Dictionary={"id":"anchorage:route:"+str(spec.route),"connection_id":"anchorage:hatch:"+str(spec.route),
			"x_m":x,"half_width_m":1.4,"bottom_m":bottom,"top_m":top,"main_sector_id":main.id,"branch_sector_id":branch.id,
			"branch_floor_m":origin.y,"boundary_y_m":float(main.extent_m[1]) if origin.y>0 else 0.0}
		shafts.append(shaft)
	# Main floors/roofs have real apertures, not unreachable painted ladders.
	for room: Dictionary in world.sectors:
		var origin: Vector3=vec(room.origin_m)
		var width: float=float(room.extent_m[0])
		var height: float=float(room.extent_m[1])
		var floor_openings: Array=[]
		var roof_openings: Array=[]
		for shaft: Dictionary in shafts:
			if shaft.main_sector_id==room.id:
				if float(shaft.branch_floor_m)>0: roof_openings.append([float(shaft.x_m)-1.4,float(shaft.x_m)+1.4])
				else: floor_openings.append([float(shaft.x_m)-1.4,float(shaft.x_m)+1.4])
			elif shaft.branch_sector_id==room.id:
				if origin.y>0: floor_openings.append([float(shaft.x_m)-1.4,float(shaft.x_m)+1.4])
				else: roof_openings.append([float(shaft.x_m)-1.4,float(shaft.x_m)+1.4])
		_span(host,str(room.id)+":floor",origin.x,origin.x+width,origin.y-0.25,floor_openings,colliders)
		_span(host,str(room.id)+":roof",origin.x,origin.x+width,origin.y+height+0.25,roof_openings,colliders)
		if room.alias in ["dock","service_bypass","scar"]:
			wall(host,str(room.id)+":left",Vector3(origin.x-0.25,origin.y+height*0.5,0),Vector2(0.5,height))
		if room.alias in ["refuge","service_bypass","scar"]:
			wall(host,str(room.id)+":right",Vector3(origin.x+width+0.25,origin.y+height*0.5,0),Vector2(0.5,height))
		var anchor:=wall(host,str(room.id)+":tether",Vector3(origin.x+width*0.5,origin.y+height-0.6,0),Vector2(0.15,0.15))
		tether_anchors.append(anchor)
	for route: Dictionary in world.traversal:
		if not str(route.id).contains(":main_"): continue
		var a: Dictionary=by_id[route.a]
		var b: Dictionary=by_id[route.b]
		var x: float=float(b.origin_m[0])
		var height: float=minf(float(a.extent_m[1]),float(b.extent_m[1]))
		# Side walls above the 2.8m human passage are explicit registered colliders.
		wall(host,str(route.connection_id)+":lintel",Vector3(x,(height+2.8)*0.5,0),Vector2(0.3,height-2.8))
		var door:=wall(host,str(route.connection_id),Vector3(x,1.4,0),Vector2(0.28,2.8))
		hatches[str(route.connection_id)]={"body":door,"shape":door.get_child(0),"open":false,"centre_m":[x,1.4,0],"size_m":[0.28,2.8],"a":route.a,"b":route.b}
	for shaft: Dictionary in shafts:
		var x: float=float(shaft.x_m)
		var lo: float=float(shaft.bottom_m)
		var hi: float=float(shaft.top_m)
		# Rails occupy the edges and are physically climbable from either side.
		for side in [-1.0,1.0]:
			var rail:=wall(host,str(shaft.id)+":rail:"+str(side),Vector3(x+float(side)*1.35,(lo+hi)*0.5,0),Vector2(0.1,hi-lo))
			rail.set_meta("es_climb",true)
		var y: float=float(shaft.boundary_y_m)
		var door:=wall(host,str(shaft.connection_id),Vector3(x,y,0),Vector2(2.8,0.28))
		hatches[str(shaft.connection_id)]={"body":door,"shape":door.get_child(0),"open":false,"centre_m":[x,y,0],"size_m":[2.8,0.28],"a":shaft.main_sector_id,"b":shaft.branch_sector_id}
	var cargo:=RigidBody2D.new()
	cargo.name="PhysicalWorkshopCrate"
	cargo.mass=12.0
	cargo.gravity_scale=0.0
	cargo.constant_force=Vector2(0,12.0*9.81*PPM)
	cargo.linear_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
	cargo.angular_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
	cargo.linear_damp=0.0
	cargo.angular_damp=0.0
	cargo.position=canvas(vec(by_id[world.roles.workshop].origin_m)+Vector3(3.5,0.8,0))
	cargo.set_meta("entity_id","cargo:workshop_crate")
	host.add_child(cargo)
	var shape:=CollisionShape2D.new()
	var box:=RectangleShape2D.new()
	box.size=Vector2(0.6,0.6)*PPM
	shape.shape=box
	cargo.add_child(shape)
	return {"hatch_m":Vector3(2,1.1,0),"tether_anchor":tether_anchors[0],"tether_anchors":tether_anchors,
		"cargo":cargo,"regions":regions,"hatches":hatches,"shafts":shafts,"colliders":colliders,"rooms_by_id":by_id}
