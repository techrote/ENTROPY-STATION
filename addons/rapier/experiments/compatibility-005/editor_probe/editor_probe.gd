@tool
extends EditorPlugin
## Enabled only while the qualification driver observes the real editor lifecycle.

func _enter_tree() -> void:
	call_deferred("_observe")

func _observe() -> void:
	var expected := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--expected-native-version="):
			expected = argument.trim_prefix("--expected-native-version=")
	var registered_2d := ClassDB.class_exists("RapierPhysicsServer2D")
	var registered_3d := ClassDB.class_exists("RapierPhysicsServer3D")
	var version_2d := str(ClassDB.class_call_static("RapierPhysicsServer2D", "get_version")) if registered_2d else "MISSING"
	var version_3d := str(ClassDB.class_call_static("RapierPhysicsServer3D", "get_version")) if registered_3d else "MISSING"
	var checks := [not expected.is_empty(), registered_2d, registered_3d, version_2d == expected, version_3d == expected]
	var failures := 0
	for passed in checks:
		if not passed:
			failures += 1
	print("ES_NATIVE_IDENTITY ", JSON.stringify({"checks": checks.size(), "failures": failures,
		"expected": expected, "editor_hint": Engine.is_editor_hint(),
		"identity_scope": "editor_registered_extension_classes", "registered_2d": registered_2d, "registered_3d": registered_3d,
		"version_2d": version_2d, "version_3d": version_3d,
		"configured_2d": str(ProjectSettings.get_setting("physics/2d/physics_engine", "")),
		"configured_3d": str(ProjectSettings.get_setting("physics/3d/physics_engine", "")),
		"backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
		"extensions": Array(GDExtensionManager.get_loaded_extensions()), "engine": Engine.get_version_info()}))

func _exit_tree() -> void:
	print("ES_NATIVE_EDITOR_EXIT ", JSON.stringify({"editor_hint": Engine.is_editor_hint(), "plugin_exited": true}))
