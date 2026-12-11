@tool
extends EditorPlugin

const Dock = preload("res://addons/entropy_authoring/authoring_dock.gd")
var _dock: VBoxContainer

func _enter_tree() -> void:
	_dock = Dock.new()
	_dock.name = "Orbital Foundry"
	add_control_to_dock(EditorPlugin.DOCK_SLOT_LEFT_BR, _dock)

func _exit_tree() -> void:
	if is_instance_valid(_dock):
		remove_control_from_docks(_dock)
		_dock.queue_free()
