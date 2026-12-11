extends SceneTree
func _initialize() -> void:
    if not FileAccess.file_exists("res://physical-stage.json"):
        push_error("Export preparation requires a recorded disposable stage")
        quit(2)
        return
    var project := ConfigFile.new()
    var override := ConfigFile.new()
    if project.load("res://project.godot") != OK:
        quit(2)
        return
    if not FileAccess.file_exists("res://override.cfg"):
        var ready: bool = project.get_value("application","run/main_scene","") == "res://scenes/laboratories/physical/expedition.tscn" and project.get_value("physics","2d/physics_engine","") == "Rapier2D" and project.get_value("physics","3d/physics_engine","") == "Rapier3D"
        print("ES_EXPORT_SETTINGS ",JSON.stringify({"accepted":ready,"scope":"disposable_stage_already_prepared"}))
        quit(0 if ready else 2)
        return
    if override.load("res://override.cfg") != OK:
        quit(2)
        return
    for section: String in override.get_sections():
        for key: String in override.get_section_keys(section):
            project.set_value(section,key,override.get_value(section,key))
    project.set_value("application","config/name","ENTROPY STATION — Physical Evaluation")
    project.set_value("display","window/size/window_width_override",1280)
    project.set_value("display","window/size/window_height_override",720)
    var result: Error = project.save("res://project.godot")
    if result == OK:
        DirAccess.remove_absolute(ProjectSettings.globalize_path("res://override.cfg"))
    print("ES_EXPORT_SETTINGS ",JSON.stringify({"accepted":result==OK,"scope":"disposable_stage"}))
    quit(0 if result==OK else 2)
