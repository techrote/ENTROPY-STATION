extends SceneTree
func _initialize() -> void:
    if not FileAccess.file_exists("res://physical-stage.json"):
        quit(2)
        return
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts/physical"))
    var file := FileAccess.open("res://artifacts/physical/Godot-embedded-notices.txt",FileAccess.WRITE)
    if file == null:
        quit(2)
        return
    file.store_line("GODOT ENGINE "+str(Engine.get_version_info().string))
    file.store_line(Engine.get_license_text())
    file.store_line("\nBUNDLED COMPONENT COPYRIGHT INVENTORY\n")
    file.store_line(JSON.stringify(Engine.get_copyright_info(),"  "))
    file.store_line("\nBUNDLED LICENSE TEXTS\n")
    var licenses: Dictionary = Engine.get_license_info()
    var names: Array = licenses.keys()
    names.sort()
    for name: String in names:
        file.store_line("\n===== "+name+" =====\n")
        file.store_line(str(licenses[name]))
    file.close()
    print("ES_ENGINE_NOTICES ",JSON.stringify({"accepted":true,"license_texts":names.size(),"engine":Engine.get_version_info().string}))
    quit(0)
