extends SceneTree

const CONTRACTS = preload("res://core/contracts/foundation_contracts.gd")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	_check(CONTRACTS.VERSION == 1, "contract version")
	_check(CONTRACTS.FIXED_PHYSICS_HZ == 60, "physics tick convention")
	var p := Vector2(12.5, -3.75)
	_check(CONTRACTS.canvas_to_metres(CONTRACTS.metres_to_canvas(p)).is_equal_approx(p), "canvas round trip")
	_check(CONTRACTS.metres_to_canvas(Vector2(1, 1)).is_equal_approx(Vector2(64, -64)), "canvas axes and scale")
	_check(CONTRACTS.sector_to_plane(CONTRACTS.plane_to_sector(p)).is_equal_approx(p), "plane round trip")
	_check(CONTRACTS.valid_transition("2d", "3d"), "cross domain candidate")
	_check(not CONTRACTS.valid_transition("2d", "2d"), "same domain rejection")
	_check(not CONTRACTS.valid_transition("invalid", "3d"), "invalid domain rejection")
	var scene := load("res://scenes/foundation/bootstrap.tscn") as PackedScene
	_check(scene != null, "bootstrap scene loads")
	if scene != null:
		var shell := scene.instantiate()
		root.add_child(shell)
		await process_frame
		_check(shell.get_child_count() >= 2, "bootstrap creates interface")
		shell.queue_free()
	print("ES-FOUNDATION-000 smoke failures: ", failures)
	quit(0 if failures == 0 else 1)
