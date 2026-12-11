extends Node
var application: Node
func _physics_process(delta: float) -> void:
	application.sample_controls(delta)
