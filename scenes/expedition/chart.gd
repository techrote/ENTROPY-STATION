extends Control
## A chart of the persistent topology. It never moves the explorer.
var world: Dictionary = {}
var location: Dictionary = {}

func update_chart(source: Dictionary, physical_location: Dictionary) -> void:
	world = source
	location = physical_location
	queue_redraw()

func _draw() -> void:
	if world.is_empty():
		return
	var sectors: Array = world.get("sectors", [])
	var bounds := Rect2(-6, -22, 160, 55)
	for s: Dictionary in sectors:
		var origin: Array = s.origin_m
		var extent: Array = s.extent_m
		bounds = bounds.expand(Vector2(float(origin[0]) + float(extent[0]) + 6, -float(origin[1]) + 6))
	var scale_m: float = minf((size.x - 40) / bounds.size.x, (size.y - 90) / bounds.size.y)
	var centers: Dictionary = {}
	var font: Font = ThemeDB.fallback_font
	for s: Dictionary in sectors:
		var origin: Array = s.origin_m
		var extent: Array = s.extent_m
		var rect := Rect2(Vector2(float(origin[0]), -float(origin[1]) - float(extent[1])), Vector2(float(extent[0]), float(extent[1])))
		rect.position = Vector2(20, 40) + (rect.position - bounds.position) * scale_m
		rect.size *= scale_m
		centers[s.id] = rect.get_center()
		var active: bool = str(location.get("sector_id", "")) == str(s.id)
		draw_rect(rect, Color("285558") if active else Color("17282e"))
		draw_rect(rect, Color("99ddd2") if active else Color("536b70"), false, 1.5)
		draw_string(font, rect.position + Vector2(4, rect.size.y + 17), str(s.alias).replace("_", " "), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x + 15, 12, Color("d2dbd6"))
	for route: Dictionary in world.get("traversal", []):
		if centers.has(route.a) and centers.has(route.b):
			draw_line(centers[route.a], centers[route.b], Color(0.75, 0.6, 0.36, 0.5), 1.3)
	var room: String = str(location.get("sector_id", ""))
	if centers.has(room):
		draw_circle(centers[room], 5.5, Color("e0d9a9"))
	draw_string(font, Vector2(20, 25), "MAINTENANCE DISTRICT  /  SURVEY CHART", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("a8c9c4"))
	draw_string(font, Vector2(20, size.y - 15), "Amber lines: pressure connections. Physical passages and service shafts must be traversed.", HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 15, Color("91a5a7"))
