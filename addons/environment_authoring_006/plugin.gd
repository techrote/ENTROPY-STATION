@tool
extends EditorPlugin
const Dock = preload("res://addons/environment_authoring_006/spatial_dock.gd")
const PackageDock = preload("res://addons/environment_authoring_006/package_dock.gd")
var _package_scroll: ScrollContainer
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
	_package_scroll = ScrollContainer.new()
	_package_scroll.name = "Packages006"
	_package_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_package_scroll.custom_minimum_size = Vector2(370, 300)
	var package := PackageDock.new()
	package.name = "PackageControls006"
	package.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_package_scroll.add_child(package)
	add_control_to_dock(EditorPlugin.DOCK_SLOT_LEFT_BR, _package_scroll)
func _exit_tree() -> void:
	if is_instance_valid(_package_scroll):
		remove_control_from_docks(_package_scroll)
		_package_scroll.queue_free()
	_package_scroll = null
	if is_instance_valid(_scroll):
		remove_control_from_docks(_scroll)
		_scroll.queue_free()
	_scroll = null
