extends Control
## Read-only chart of topology and completed physical position.
var world: Dictionary = {}
var location: Dictionary = {}
var environment: Dictionary = {}
var layout: Dictionary = {}

func update_chart(source: Dictionary, physical_location: Dictionary, completed_environment: Dictionary = {}, physical_layout: Dictionary = {}) -> void:
	world = source
	location = physical_location
	environment = completed_environment
	layout = physical_layout
	queue_redraw()

func _draw() -> void:
	if world.is_empty():
		return
	var sectors: Array = world.get("sectors", [])
	var bounds := Rect2()
	var first: bool = true
	for s: Dictionary in sectors:
		var origin: Array = s.origin_m
		var extent: Array = s.extent_m
		var room_bounds := Rect2(Vector2(float(origin[0]), -float(origin[1]) - float(extent[1])), Vector2(float(extent[0]), float(extent[1])))
		bounds = room_bounds if first else bounds.merge(room_bounds)
		first = false
	if first: return
	bounds = bounds.grow(4.0)
	var scale_m: float = minf((size.x - 40) / bounds.size.x, (size.y - 150) / bounds.size.y)
	var plot_origin := Vector2((size.x - bounds.size.x * scale_m) * 0.5, 40)
	var centers: Dictionary = {}
	var font: Font = ThemeDB.fallback_font
	for s: Dictionary in sectors:
		var origin: Array = s.origin_m
		var extent: Array = s.extent_m
		var rect := Rect2(Vector2(float(origin[0]), -float(origin[1]) - float(extent[1])), Vector2(float(extent[0]), float(extent[1])))
		rect.position = plot_origin + (rect.position - bounds.position) * scale_m
		rect.size *= scale_m
		centers[s.id] = rect.get_center()
		var active: bool = bool(location.get("is_interior", false)) and str(location.get("sector_id", "")) == str(s.id)
		draw_rect(rect, Color("285558") if active else Color("17282e"))
		draw_rect(rect, Color("99ddd2") if active else Color("536b70"), false, 1.5)
		draw_string(font, rect.position + Vector2(4, rect.size.y + 19), str(s.alias).replace("_", " "), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8, 14, Color("d2dbd6"))
		var room: Dictionary = environment.get("compartments", {}).get(str(s.id), {})
		if room.has("pressure_pa"):
			var pressure: float = float(room.pressure_pa) / 1000.0
			draw_string(font, rect.position + Vector2(5, 19), "%.0f kPa" % pressure, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8, 13, Color("b8c8c1") if pressure >= 50 else Color("d9ae7a"))
	for route: Dictionary in world.get("traversal", []):
		if centers.has(route.a) and centers.has(route.b):
			draw_line(centers[route.a], centers[route.b], Color(0.75, 0.6, 0.36, 0.5), 1.3)
	for hatch: Dictionary in layout.get("hatches", []):
		var centre: Array = hatch.get("centre_m", [])
		if centre.size() != 3: continue
		var point: Vector2 = plot_origin + (Vector2(float(centre[0]), -float(centre[1])) - bounds.position) * scale_m
		var open: bool = bool(hatch.get("open", false))
		draw_circle(point, 3.2, Color("92c7b1") if open else Color("dda878"))
		if not open: draw_line(point - Vector2(3, 3), point + Vector2(3, 3), Color("253036"), 1.5)
	var current: Dictionary = environment.get("compartments", {}).get(str(location.get("sector_id", "")), {})
	var position: Array = location.get("world_position_m", [])
	if bool(location.get("is_interior", false)) and position.size() == 3:
		var point: Vector2 = plot_origin + (Vector2(float(position[0]), -float(position[1])) - bounds.position) * scale_m
		draw_circle(point, 7, Color("07151c"))
		draw_circle(point, 4.5, Color("e8e1b4"))
		draw_arc(point, 8, 0, TAU, 24, Color("e8e1b4"), 1.2, true)
		draw_string(font, Vector2(20, size.y - 72), "SUIT POSITION  %.1f m / %.1f m   ·   %.1f kPa   ·   %.1f K" % [float(position[0]), float(position[1]), float(current.get("pressure_pa", 0)) / 1000.0, float(current.get("temperature_k", 0))], HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 15, Color("c8d5ce"))
	else:
		draw_string(font, Vector2(20, size.y - 72), "EXTERIOR  ·  Enter the maintenance airlock beside the station berth to join this district.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 15, Color("c8d5ce"))
	draw_string(font, Vector2(20, 25), "MAINTENANCE DISTRICT  /  SURVEY CHART", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("a8c9c4"))
	draw_string(font, Vector2(20, size.y - 44), "Pale ring: your measured position. Green hatch: open. Amber hatch: closed. Lines: pressure connections.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 14, Color("a4b6b2"))
	draw_string(font, Vector2(20, size.y - 19), "Pressure alone does not establish a safe refuge. Inspect oxygen, heat and radiation.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 13, Color("91a5a7"))
