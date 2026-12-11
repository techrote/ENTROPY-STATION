extends SceneTree
## Observe the selected runtime profile in Godot, never infer it from Python alone.
var checks: int = 0
var failures: Array = []
var profile: Dictionary = {}
var requested_threads: int = -1
var observed_threads: int = -1

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)
	return value

func run() -> void:
	if not check(FileAccess.file_exists("res://physical-stage.json"), "Exact stage receipt exists"):
		finish(); return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://physical-stage.json"))
	if not check(parsed is Dictionary, "Exact stage receipt is readable"):
		finish(); return
	var stage: Dictionary = parsed
	var candidate: Variant = stage.get("native_worker_profile")
	if not check(candidate is Dictionary, "Stage declares its selected native worker profile"):
		finish(); return
	profile = candidate
	requested_threads = int(profile.get("requested_threads", -1))
	observed_threads = int(ProjectSettings.get_setting("physics/rapier/solver/num_threads", -1))
	check(requested_threads in [1, 2] and float(profile.get("requested_threads", -1)) == float(requested_threads), "Requested workers use supported bounded choices")
	check(observed_threads == requested_threads, "Actual Godot ProjectSettings equals requested native workers")
	check(str(profile.get("id", "")) == "rapier-workers-%d" % requested_threads, "Profile identifier matches requested workers")
	check(str(profile.get("setting_key", "")) == "physics/rapier/solver/num_threads", "Profile names the actual solver setting")
	check(profile.get("source", {}) == stage.get("source", {}), "Profile binds the same exact source identity")
	var dependencies: Dictionary = stage.get("dependencies", {})
	check(dependencies.get("native_worker_profile", {}) == profile, "Dependency receipt binds the same profile")
	check(profile.get("engine_binary_sha256", "") == dependencies.get("engine_binary_sha256", "missing"), "Profile binds the authenticated launcher executable")
	check(profile.get("rapier_source_commit", "") == dependencies.get("rapier_source_commit", "missing"), "Profile binds the unchanged Rapier source")
	var generated: Dictionary = stage.get("generated_configuration", {})
	check(FileAccess.get_sha256("res://override.cfg") == profile.get("generated_override_sha256", "missing"), "Actual generated override remains byte-bound")
	check(generated.get("override.cfg", "") == profile.get("generated_override_sha256", "missing"), "Generated configuration receipt binds that override")
	check(FileAccess.get_sha256("res://native-worker-profile.json") == generated.get("native-worker-profile.json", "missing"), "Generated profile file remains byte-bound")
	check(JSON.parse_string(FileAccess.get_file_as_string("res://native-worker-profile.json")) == profile, "Generated profile content equals the stage receipt")
	check(str(PhysicsServer2D.get_class()) == "RapierPhysicsServer2D", "Selected 2D native backend is active")
	check(str(PhysicsServer3D.get_class()) == "RapierPhysicsServer3D", "Selected 3D native backend is active")
	check(Engine.physics_ticks_per_second == 60, "Actual physical cadence remains 60 Hz")
	check(int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", -1)) == 60, "Configured physical cadence remains 60 Hz")
	check(float(ProjectSettings.get_setting("physics/rapier/solver/length_unit_2d", -1)) == 64.0, "Planar scale remains 64 px per metre")
	check(float(ProjectSettings.get_setting("physics/rapier/solver/length_unit_3d", -1)) == 1.0, "Spatial scale remains one metre")
	check(int(ProjectSettings.get_setting("physics/rapier/solver/max_ccd_substeps", -1)) == 8, "Selected CCD configuration remains unchanged")
	var version: Dictionary = Engine.get_version_info()
	check(int(version.major) == 4 and int(version.minor) == 7 and int(version.patch) == 2, "Selected Godot 4.7.2 runtime remains active")
	finish()

func finish() -> void:
	print("ES_EXPEDITION_NATIVE_CONFIGURATION=", JSON.stringify({"checks": checks, "failures": failures,
		"profile_id": profile.get("id", "missing"), "requested_threads": requested_threads,
		"observed_threads": observed_threads, "source_commit": profile.get("source", {}).get("commit", "missing"),
		"backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
		"physics_ticks_per_second": Engine.physics_ticks_per_second,
		"evidence_class": "actual_godot_configuration_observation", "hardware_acceptance": false}))
	quit(0 if failures.is_empty() else 1)
