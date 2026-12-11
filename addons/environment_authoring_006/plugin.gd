@tool
extends EditorPlugin
const Dock = preload("res://addons/environment_authoring_006/spatial_dock.gd")
var _scroll: ScrollContainer
func _enter_tree() -> void:
	_scroll = ScrollContainer.new()
	_scroll.name = "Spatial006"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(360, 300)
	var dock := Dock.new()
	dock.name = "SpatialControls006"
	dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(dock)
	add_control_to_dock(EditorPlugin.DOCK_SLOT_LEFT_BR, _scroll)
func _exit_tree() -> void:
	if is_instance_valid(_scroll):
		remove_control_from_docks(_scroll)
		_scroll.queue_free()
	_scroll = null
