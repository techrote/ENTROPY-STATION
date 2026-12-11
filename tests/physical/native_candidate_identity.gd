extends SceneTree
## Active gameplay solver identity. The editor uses a normal EditorPlugin probe.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var expected := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--expected-native-version="):
			expected = argument.trim_prefix("--expected-native-version=")
	await process_frame
	var registered_2d := ClassDB.class_exists("RapierPhysicsServer2D")
	var registered_3d := ClassDB.class_exists("RapierPhysicsServer3D")
	var version_2d := str(PhysicsServer2D.call("get_version")) if PhysicsServer2D.has_method("get_version") else "MISSING"
	var version_3d := str(PhysicsServer3D.call("get_version")) if PhysicsServer3D.has_method("get_version") else "MISSING"
	var backend_2d := PhysicsServer2D.get_class()
	var backend_3d := PhysicsServer3D.get_class()
	var checks := [not expected.is_empty(), backend_2d == "RapierPhysicsServer2D",
		backend_3d == "RapierPhysicsServer3D",
		version_2d == expected, version_3d == expected]
	var failures := 0
	for passed in checks:
		if not passed:
			failures += 1
	print("ES_NATIVE_IDENTITY ", JSON.stringify({"checks": checks.size(), "failures": failures,
		"backend_2d": backend_2d, "backend_3d": backend_3d, "version_2d": version_2d, "version_3d": version_3d,
		"expected": expected, "editor_hint": Engine.is_editor_hint(), "registered_2d": registered_2d, "registered_3d": registered_3d,
		"identity_scope": "active_runtime_physics_servers",
		"extensions": Array(GDExtensionManager.get_loaded_extensions()), "engine": Engine.get_version_info()}))
	quit(0 if failures == 0 else 1)
