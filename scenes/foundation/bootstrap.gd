extends Control
## Dependency-free shell; no claim of physics, compositor or gameplay qualification.

const CONTRACTS = preload("res://core/contracts/foundation_contracts.gd")

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("#10191f")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 64)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)
	_add_label(column, "ENTROPY STATION", 60, Color("#e3e9e7"))
	_add_label(column, "ES-FOUNDATION-000  /  SHARED ARCHITECTURAL BASELINE", 24, Color("#7eb6b5"))
	_add_label(column, "Archaeological space survival · layered environments · dual physical domains", 25, Color("#c9d3d2"))
	_add_label(column, "Contract version: %d   |   Engine: %s" % [CONTRACTS.VERSION, Engine.get_version_info().get("string", "unknown")], 21, Color("#b1c4c3"))
	_add_label(column, "001  Physical foundation     PENDING\n002  Layered visual foundation     PENDING\n003  Habitat simulation     PENDING", 25, Color("#d7af77"))
	_add_label(column, "Bootstrap only. Rapier and gameplay are not installed or qualified.", 21, Color("#b1c4c3"))
	var quit_button := Button.new()
	quit_button.text = "Exit"
	quit_button.custom_minimum_size = Vector2(160, 48)
	quit_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	column.add_child(quit_button)

func _add_label(parent: VBoxContainer, value: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
