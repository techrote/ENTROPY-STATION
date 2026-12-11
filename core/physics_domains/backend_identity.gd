extends RefCounted
## The selected setting is not proof of which server is solving the world.

static func inspect() -> Dictionary:
	var two_d: String = PhysicsServer2D.get_class()
	var three_d: String = PhysicsServer3D.get_class()
	var result: Dictionary = {
		"engine": Engine.get_version_info(),
		"os": OS.get_name(),
		"backend_2d": two_d,
		"backend_3d": three_d,
		"configured_2d": str(ProjectSettings.get_setting("physics/2d/physics_engine", "")),
		"configured_3d": str(ProjectSettings.get_setting("physics/3d/physics_engine", "")),
		"registered_2d": ClassDB.class_exists("RapierPhysicsServer2D"),
		"registered_3d": ClassDB.class_exists("RapierPhysicsServer3D"),
		"extensions": Array(GDExtensionManager.get_loaded_extensions()),
		"physics_hz": Engine.physics_ticks_per_second,
		"evidence_kind": "headless_functional_not_hardware_performance",
	}
	if PhysicsServer2D.has_method("get_version"):
		result["rapier_version_2d"] = str(PhysicsServer2D.call("get_version"))
	if PhysicsServer3D.has_method("get_version"):
		result["rapier_version_3d"] = str(PhysicsServer3D.call("get_version"))
	result["rapier_pair_active"] = (
		two_d == "RapierPhysicsServer2D" and three_d == "RapierPhysicsServer3D"
		and bool(result["registered_2d"]) and bool(result["registered_3d"])
	)
	return result

static func is_rapier_pair() -> bool:
	return bool(inspect()["rapier_pair_active"])
