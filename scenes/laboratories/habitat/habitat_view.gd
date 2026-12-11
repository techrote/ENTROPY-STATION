extends Control
## Replaceable survey presentation. It never alters gas, power or actor authority.
signal exit_selected(target_id: String)
var expedition: RefCounted = null
var chart_mode: bool = false
var visual_time: float = 0.0
var _textures: Dictionary = {}
var _hit_regions: Array = []
var _font: Font
var _display: Dictionary = {}

const INK = Color("#081018")
const PANEL = Color("#101f2b")
const LINE = Color("#33505e")
const TEXT = Color("#d9e7e6")
const MUTED = Color("#839caa")
const AMBER = Color("#f1bd73")
const TEAL = Color("#73d3c3")
const DANGER = Color("#e88d76")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_font = ThemeDB.fallback_font

func _process(delta: float) -> void:
	visual_time += delta
	queue_redraw()

func refresh_snapshot() -> void:
	if expedition != null and expedition.ready:
		_display = {"simulation":expedition.simulation.snapshot(),"gameplay":expedition.gameplay.snapshot(),"exits":expedition.exits()}

func _draw() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	_hit_regions.clear()
	if expedition == null or not expedition.ready:
		_text(Vector2(28, 60), "Awaiting habitat authority", 26, MUTED)
		return
	if chart_mode:
		_draw_chart()
	else:
		_draw_compartment()

func _draw_compartment() -> void:
	var room: Dictionary = expedition.sector_by_id(expedition.current_sector_id())
	var env: Dictionary = expedition.environment()
	var label: String = str(room.get("label", "Unknown compartment"))
	_text(Vector2(26, 37), label.to_upper(), 26, TEXT)
	_text(Vector2(27, 64), str(room.get("tradition_id", "")).replace("tradition:", "").capitalize() + " construction · PRESSURE SUIT SEALED", 14, MUTED)
	var extent: Array = room.get("extent_m", [20.0, 8.0])
	var available: Vector2 = Vector2(maxf(50.0, size.x-56.0), maxf(50.0, size.y-178.0))
	var factor: float = minf(available.x/float(extent[0]), available.y/float(extent[1]))
	var chamber: Rect2 = Rect2(Vector2((size.x-float(extent[0])*factor)*0.5, 94.0+(available.y-float(extent[1])*factor)*0.5), Vector2(float(extent[0]), float(extent[1]))*factor)
	draw_rect(chamber.grow(7), PANEL)
	draw_rect(chamber.grow(7), LINE, false, 1.5)
	var package: Dictionary = {}
	for candidate in expedition.world.get("environment_packages", []):
		if candidate.environment_id == room.get("environment_id"):
			package = candidate
	for layer in package.get("layers", []):
		if float(layer.get("depth_m", 0.0)) >= 0.0:
			_draw_layer(str(layer.get("albedo", "")), chamber)
	var pressure_fraction: float = clampf(float(env.get("pressure_pa", 0.0))/101325.0, 0.0, 1.0)
	draw_rect(chamber, Color(0.05, 0.24, 0.30, (1.0-pressure_fraction)*0.17))
	# A compartment metric grid is a survey overlay, not a source of topology.
	for x in range(1, int(float(extent[0]))):
		var px: float = chamber.position.x+float(x)*factor
		draw_line(Vector2(px,chamber.position.y),Vector2(px,chamber.end.y),Color(0.4,0.7,0.8,0.035),1.0)
	_draw_machines(room, chamber, factor)
	var inhabitants: Dictionary = _display.get("gameplay",{}).get("autonomy", {}).get("actors", {})
	var npc_index: int = 0
	for id in inhabitants:
		var actor: Dictionary = inhabitants[id]
		if str(actor.get("sector_id", "")) != str(room.id):
			continue
		var at: Vector2 = _local_to_screen(Vector2(float(extent[0])*0.62+float(npc_index)*1.7, float(extent[1])*0.4), chamber, factor)
		var kind: String = str(actor.get("kind", "survivor"))
		var color: Color = DANGER if kind in ["security", "hostile"] else TEAL
		_draw_actor(at, color, kind, false)
		_text(at+Vector2(-45,38), str(actor.get("label", kind)).left(22), 12, color)
		_text(at+Vector2(-45,54), str(actor.get("goal", "observing")).replace("_"," ").left(24), 11, MUTED)
		npc_index += 1
	var local: Array = expedition.player_entity.pose_m.position_xyz
	var player_at: Vector2 = _local_to_screen(Vector2(float(local[0]), float(local[1])), chamber, factor)
	for layer in package.get("layers", []):
		if float(layer.get("depth_m", 0.0)) < 0.0:
			_draw_layer(str(layer.get("albedo", "")), chamber)
	for edge in _display.get("exits",[]):
		var anchor: Array = edge.get("a_anchor_m", [1.0,1.0,0.0]) if str(edge.a) == str(room.id) else edge.get("b_anchor_m", [1.0,1.0,0.0])
		var at: Vector2 = _local_to_screen(Vector2(float(anchor[0]),float(anchor[1])), chamber, factor)
		var open: bool = float(edge.open_fraction) > 0.9
		var color: Color = TEAL if open else AMBER
		draw_rect(Rect2(at-Vector2(11,25),Vector2(22,50)), PANEL)
		draw_rect(Rect2(at-Vector2(11,25),Vector2(22,50)), color, false, 2)
		draw_line(at-Vector2(5,18),at+Vector2(5,18),color,2)
		_hit_regions.append({"rect":Rect2(at-Vector2(28,35),Vector2(56,70)), "target":str(edge.target_id)})
		var tx: float = clampf(at.x-70.0, chamber.position.x, chamber.end.x-150.0)
		_text(Vector2(tx, at.y-37), str(edge.label).left(23), 12, color)
	_draw_construction(room,chamber,factor)
	# This is the survey overlay. Keep its explorer readable at the entrance,
	# even when the replaceable placeholder foreground covers the hatch anchor.
	_draw_actor(player_at, AMBER, "explorer", true)
	_text(Vector2(28,size.y-58), str(room.get("description", "")).left(int(maxf(30.0,size.x/7.4))), 14, MUTED)
	_text(Vector2(28,size.y-30), "WASD / ARROWS  move    ·    E  inspect    ·    Click a hatch to focus its controls", 14, TEXT)

func _draw_layer(path: String, rect: Rect2) -> void:
	if path.is_empty():
		return
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D
	var texture: Texture2D = _textures[path]
	if texture != null:
		draw_texture_rect(texture,rect,false,Color(0.83,0.91,0.94,1.0))

func _local_to_screen(at: Vector2, room: Rect2, factor: float) -> Vector2:
	return Vector2(room.position.x+at.x*factor,room.end.y-at.y*factor)

func _draw_actor(at: Vector2, color: Color, kind: String, player: bool) -> void:
	var bob: float = sin(visual_time*2.2)*0.7
	at.y += bob
	draw_circle(at+Vector2(0,13),18,Color(color,0.08))
	if kind in ["maintenance_robot","robot"]:
		draw_rect(Rect2(at-Vector2(10,7),Vector2(20,18)),color.darkened(0.65))
		draw_rect(Rect2(at-Vector2(10,7),Vector2(20,18)),color,false,1.5)
		draw_circle(at-Vector2(3,1),2.5,color)
		draw_circle(at+Vector2(5,1),2.5,color)
	else:
		draw_line(at+Vector2(-6,3),at+Vector2(-8,19),color,4,true)
		draw_line(at+Vector2(6,3),at+Vector2(9,19),color,4,true)
		draw_rect(Rect2(at-Vector2(9,13),Vector2(18,22)),color.darkened(0.65))
		draw_rect(Rect2(at-Vector2(9,13),Vector2(18,22)),color,false,1.5)
		draw_circle(at-Vector2(0,21),9,color.darkened(0.75))
		draw_arc(at-Vector2(0,21),9,0.0,TAU,24,color,1.7,true)
		draw_line(at-Vector2(5,22),at+Vector2(5,-22),color,3,true)
	if player:
		draw_arc(at,31,0.2,2.9,24,Color(color,0.45),1.0,true)
		_text(at+Vector2(-18,43),"YOU",12,color)

func _draw_machines(room: Dictionary, chamber: Rect2, factor: float) -> void:
	var machines: Dictionary = _display.get("simulation",{}).get("machines", {})
	var local: Array = []
	for id in machines:
		if str(machines[id].get("compartment_id","")) == str(room.id):
			local.append(machines[id])
	for i in range(local.size()):
		var machine: Dictionary = local[i]
		var x: float = chamber.position.x+chamber.size.x*(0.3+0.45*float(i+1)/float(local.size()+1))
		var at: Vector2 = Vector2(x,chamber.position.y+chamber.size.y*0.2)
		var operating: bool = str(machine.get("operating_state","")) in ["running","operating","generating"] or float(machine.get("power_fraction",0.0))>0.0
		var color: Color = TEAL if operating else DANGER
		var frame: Rect2 = Rect2(at-Vector2(27,20),Vector2(54,40))
		draw_rect(frame,PANEL)
		draw_rect(frame,color,false,1.5)
		for j in range(3):
			draw_line(at+Vector2(-17,-10+float(j)*10),at+Vector2(13,-10+float(j)*10),color.darkened(0.4),2)
		draw_circle(at+Vector2(18,0),3.5,color)
		_text(at+Vector2(-65,38),str(machine.get("label",machine.get("id","machine"))).replace("anchorage:","").left(23),12,color)
		_text(at+Vector2(-42,55),"%.1f K" % float(machine.get("temperature_k",293.15)),12,MUTED)

func _draw_construction(room: Dictionary, chamber: Rect2, factor: float) -> void:
	var placements: Dictionary = _display.get("gameplay",{}).get("construction",{}).get("placements",{})
	for entity in placements.values():
		if entity.get("sector_id")!=room.id:
			continue
		var pose: Array = entity.pose_m.position_xyz
		var at: Vector2 = _local_to_screen(Vector2(float(pose[0]),float(pose[1])),chamber,factor)
		var kind: String = str(entity.kind)
		var color: Color = TEAL
		var label: String = ""
		match kind:
			"shelter":
				var safe: bool = bool(_display.get("gameplay",{}).get("safe_compartments",{}).get(str(room.id),{}).get("currently_safe",false))
				color=TEAL if safe else AMBER
				draw_line(at+Vector2(-29,7),at+Vector2(29,7),color,3,true)
				draw_line(at+Vector2(-25,7),at+Vector2(-25,18),color,3,true)
				draw_line(at+Vector2(25,7),at+Vector2(25,18),color,3,true)
				draw_rect(Rect2(at+Vector2(-25,-5),Vector2(50,10)),color.darkened(0.55))
				draw_rect(Rect2(at+Vector2(-22,-10),Vector2(12,12)),color,false,1.5)
				draw_arc(at,44,PI,TAU,32,Color(color,0.5),1.5,true)
				label="SURVEY SHELTER" if safe else "SHELTER · CHECK AIR"
			"storage":
				draw_rect(Rect2(at-Vector2(22,18),Vector2(44,36)),PANEL)
				draw_rect(Rect2(at-Vector2(22,18),Vector2(44,36)),color,false,1.5)
				draw_line(at+Vector2(-21,-7),at+Vector2(21,-7),color,1.5,true)
				draw_rect(Rect2(at-Vector2(5,6),Vector2(10,9)),color,false,1.5)
				label="SALVAGE CACHE · %.1f kg" % float(entity.mass_kg)
			"beacon":
				var powered: bool = bool(entity.state.enabled) and float(entity.state.battery_j)>0.0
				color=TEAL if powered else MUTED
				draw_line(at+Vector2(0,15),at+Vector2(0,-25),color,3,true)
				draw_line(at+Vector2(-15,15),at+Vector2(15,15),color,3,true)
				draw_circle(at+Vector2(0,-25),3.5,color)
				if powered:
					draw_arc(at+Vector2(0,-25),14,-2.8,-0.35,20,Color(color,0.7),1.3,true)
					draw_arc(at+Vector2(0,-25),24,-2.8,-0.35,20,Color(color,0.35),1.3,true)
				label="SERVICE BEACON · %.0f kJ" % (float(entity.state.battery_j)/1000.0)
			_:
				continue
		var text_at: Vector2 = Vector2(clampf(at.x-65.0,chamber.position.x,chamber.end.x-190.0),at.y+39.0)
		_text(text_at,label,12,color)

func _draw_chart() -> void:
	_text(Vector2(28,38),"MAINTENANCE DISTRICT",26,TEXT)
	_text(Vector2(29,65),"Pressure boundaries and recorded locations · hatch controls remain local",14,MUTED)
	var bounds: Rect2 = Rect2(0,-16,140,42)
	for room in expedition.world.get("sectors",[]):
		var origin: Array = room.origin_m
		bounds = bounds.merge(Rect2(Vector2(float(origin[0]),float(origin[1])),Vector2(float(room.extent_m[0]),float(room.extent_m[1]))))
	var area: Rect2 = Rect2(Vector2(35,110),Vector2(size.x-70,maxf(120,size.y-220)))
	var factor: float = minf(area.size.x/bounds.size.x,area.size.y/bounds.size.y)
	var offset: Vector2 = area.position+(area.size-bounds.size*factor)*0.5
	var regions: Dictionary = {}
	var visited: Dictionary = _display.get("gameplay",{}).get("visited",{})
	var graph: Dictionary = _display.get("simulation",{})
	for room in expedition.world.get("sectors",[]):
		var p: Vector2 = Vector2(float(room.origin_m[0]),float(room.origin_m[1]))
		var rect: Rect2 = Rect2(offset+Vector2(p.x-bounds.position.x,bounds.end.y-p.y-float(room.extent_m[1]))*factor,Vector2(float(room.extent_m[0]),float(room.extent_m[1]))*factor)
		regions[room.id]=rect
	for route in expedition.world.get("traversal",[]):
		var ra: Rect2 = regions[route.a]
		var rb: Rect2 = regions[route.b]
		var open: bool = float(graph.get("connections",{}).get(str(route.connection_id),{}).get("open_fraction",0.0))>0.9
		draw_line(ra.get_center(),rb.get_center(),TEAL if open else LINE,2.5,true)
	for room in expedition.world.get("sectors",[]):
		var rect: Rect2 = regions[room.id]
		var current: bool = str(room.id)==expedition.current_sector_id()
		var known: bool = visited.has(room.id)
		var env: Dictionary = graph.get("compartments",{}).get(str(room.id),{})
		var pressure: float = float(env.get("pressure_pa",0.0))/1000.0
		var color: Color = TEAL if pressure >= 50.0 else DANGER
		if not known:
			color = MUTED
		draw_rect(rect.grow(-2),color.darkened(0.83))
		draw_rect(rect.grow(-2),AMBER if current else color,false,2.0 if current else 1.0)
		var label: String = str(room.get("alias","")).replace("_"," ").capitalize() if known else "Unsurveyed"
		_text(rect.position+Vector2(7,20),label.left(18),12,TEXT if known else MUTED)
		if known:
			_text(rect.position+Vector2(7,39),"%.1f kPa" % pressure,12,color)
		if current:
			draw_circle(rect.get_center()+Vector2(0,12),4,AMBER)
		_hit_regions.append({"rect":rect,"target":str(room.id)})
	_text(Vector2(28,size.y-64),"TEAL  pressure ≥ 50 kPa     CORAL  reduced pressure     AMBER  current compartment",13,MUTED)
	_text(Vector2(28,size.y-36),"TAB  return to compartment     ·     Select a connected neighbour to view its hatch",14,TEXT)

func _text(at: Vector2, value: String, font_size: int, color: Color) -> void:
	draw_string(_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,maxf(0.0,size.x-at.x-16.0),font_size,color)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		for hit in _hit_regions:
			if hit.rect.has_point(event.position):
				exit_selected.emit(str(hit.target))
				accept_event()
				return

