extends SceneTree
func _initialize() -> void:
	var args: PackedStringArray=OS.get_cmdline_user_args()
	if args.is_empty():quit(2);return
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	if file==null:quit(2);return
	file.store_line("GODOT ENGINE "+str(Engine.get_version_info().string))
	file.store_line(Engine.get_license_text())
	file.store_line("\nBUNDLED COMPONENT COPYRIGHT INVENTORY\n")
	file.store_line(JSON.stringify(Engine.get_copyright_info(),"  "))
	var licenses: Dictionary=Engine.get_license_info()
	var names:Array=licenses.keys();names.sort()
	for name in names:file.store_line("\n"+str(name)+"\n"+str(licenses[name]))
	file.close();quit(0)
