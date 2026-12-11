extends "res://tests/visual/exhibition_render_suite.gd"
## A matched architecture comparison, plus one ordinary candidate presentation.
var stage_name: String = "candidate"
func _initialize() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--stage="):
            stage_name = arg.trim_prefix("--stage=")
    super._initialize()
func _run() -> void:
    if DisplayServer.get_name() == "headless":
        print("ES_APPROACH_COMPARISON=SKIP: dummy rendering has no image witness")
        quit(2)
        return
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
    var exhibition = Scene.instantiate()
    root.add_child(exhibition)
    await settle(3)
    if not exhibition.ready_ok:
        failures.append("Exhibition failed to initialize for exterior comparison")
        _finish()
        return
    exhibition.load_environment_index(4)
    exhibition.paused = true
    exhibition.mock.position_m = Vector3(-6,-5.5,0)
    exhibition.actor.apply_snapshot(exhibition.mock.advance(0.0,Vector3.ZERO))
    exhibition.compositor.set_camera_pan(Vector2(.35,.06))
    exhibition.set_survey_light(Vector3(-4,1,4),3.0)
    exhibition.set_effects_enabled(false)
    await capture("orbital-approach-"+stage_name,
        "Matched exterior architecture comparison: same viewport/camera/actor/survey light; FX disabled to avoid transient differences",exhibition)
    if stage_name == "after":
        exhibition.set_effects_enabled(true)
        await capture("orbital-approach-after-presentation",
            "Selected candidate ordinary presentation with local spatial effects enabled",exhibition)
    await exhibition.streamer.cancel_and_drain()
    exhibition.queue_free()
    _finish()
