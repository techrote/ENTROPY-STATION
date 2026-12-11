@tool
extends EditorPlugin

const Dock = preload("res://addons/entropy_authoring/authoring_dock.gd")
var _dock: VBoxContainer
var _wrapper: ScrollContainer

func _enter_tree() -> void:
	_wrapper = ScrollContainer.new()
	_wrapper.name = "Orbital Foundry"
	_wrapper.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_wrapper.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_wrapper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wrapper.custom_minimum_size = Vector2(330, 320)
	_dock = Dock.new()
	_dock.name = "FoundryControls"
	_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wrapper.add_child(_dock)
	add_control_to_dock(EditorPlugin.DOCK_SLOT_LEFT_BR, _wrapper)
	# Include the vertical scrollbar in the minimum dock width. The full controls
	# stay within the viewport without horizontal clipping at narrow editor widths.
	_wrapper.custom_minimum_size.x = _dock.get_combined_minimum_size().x + \
		_wrapper.get_v_scroll_bar().get_combined_minimum_size().x + 8.0

func _exit_tree() -> void:
	if is_instance_valid(_wrapper):
		remove_control_from_docks(_wrapper)
		_wrapper.queue_free()
	_wrapper = null
	_dock = null
