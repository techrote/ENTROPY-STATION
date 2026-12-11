extends SceneTree
## Deterministic data-channel extraction, not painted or measured depth.
## Native albedo bytes are never edited. Output shares each source's exact UVs.
const ROOT := "res://art_source/reclamation/"
const SOURCES := ["mooring_loom/gallery_backing.png","mooring_loom/platform_trim.png","mooring_loom/berth_rib.png","mooring_loom/pressure_leaf.png","mooring_loom/console.png","actors/spacecraft.png","actors/drone.png","actors/gyrocrate.png","actors/buggy.png","actors/wheel.png"]

func _initialize() -> void:
	var records: Array = []
	for relative in SOURCES:
		var image := Image.load_from_file(ProjectSettings.globalize_path(ROOT+relative))
		if image==null or image.is_empty():push_error("Missing material source "+relative);quit(1);return
		image.convert(Image.FORMAT_RGBA8)
		var size := image.get_size()
		var data := image.get_data()
		var normals := PackedByteArray()
		var emission := PackedByteArray()
		normals.resize(data.size());emission.resize(data.size())
		for y in size.y:
			var up := maxi(y-1,0)*size.x
			var down := mini(y+1,size.y-1)*size.x
			for x in size.x:
				var i := (y*size.x+x)*4
				var alpha := int(data[i+3])
				var normal := Vector3(0,0,1)
				var mask := 0.0
				if alpha>30:
					var left := (y*size.x+maxi(x-1,0))*4
					var right := (y*size.x+mini(x+1,size.x-1))*4
					normal = Vector3((_lum(data,left)-_lum(data,right))*0.012,(_lum(data,(up+x)*4)-_lum(data,(down+x)*4))*0.012,1.0).normalized()
					var r := float(data[i])/255.0
					var g := float(data[i+1])/255.0
					var b := float(data[i+2])/255.0
					mask = clampf(smoothstep(0.43,0.8,r)*smoothstep(0.12,0.35,r-b)+smoothstep(0.35,0.7,g)*smoothstep(0.1,0.3,g-r),0.0,1.0)
				normals[i] = int(round((normal.x*0.5+0.5)*255.0))
				normals[i+1] = int(round((normal.y*0.5+0.5)*255.0))
				normals[i+2] = int(round((normal.z*0.5+0.5)*255.0))
				normals[i+3] = alpha
				for component in 3:emission[i+component]=int(round(float(data[i+component])*mask))
				emission[i+3]=alpha
		var base := ROOT+"channels/"+String(relative).get_basename()
		DirAccess.make_dir_recursive_absolute(base.get_base_dir())
		var normal_path := base+".normal.png"
		var emissive_path := base+".emissive.png"
		var normal_image := Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBA8,normals)
		var emissive_image := Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBA8,emission)
		if normal_image.save_png(normal_path)!=OK or emissive_image.save_png(emissive_path)!=OK:quit(1);return
		records.append({"source":ROOT+relative,"source_sha256":FileAccess.get_sha256(ROOT+relative),"dimensions":[size.x,size.y],"normal":normal_path,"normal_sha256":FileAccess.get_sha256(normal_path),"emissive":emissive_path,"emissive_sha256":FileAccess.get_sha256(emissive_path),"alpha_preserved":true,"uv_registration":"identical native dimensions, no crop, scale or displacement"})
		print("BAKED_MATERIAL_CHANNELS "+relative)
	var report := {"schema":"es007.estimated-material-channels.v1","generator":"art_source/reclamation/bake_material_channels.gd","classification":"deterministic image-space estimates, not measured surface geometry or calibrated emission","normal_algorithm":"central difference of sRGB luminance proxy; x/y slope scale0.012 per8bit value, normalized with z1, RGB encoded0..1","emissive_algorithm":"warm/cyan chroma-luminance mask times native albedo; powered strength remains a separate accepted-state shader input","source_pixels_modified":false,"estimated_materials":records}
	var file := FileAccess.open(ROOT+"material_channels.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(JSON.stringify(report,"\t")+"\n")
	quit(0)

func _lum(data: PackedByteArray, at: int) -> float:
	return float(data[at])*0.2126+float(data[at+1])*0.7152+float(data[at+2])*0.0722
