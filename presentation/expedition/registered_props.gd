extends RefCounted
## Small real-time fittings added around registered physical anchors. Every mesh
## is visual only, at metre scale, and stays behind the physical walking plane.
## Source environment artwork and source Blender plates are never edited here.

static func material(colour: Color, metal: float = 0.4, glow: float = 0.0) -> StandardMaterial3D:
	var value := StandardMaterial3D.new()
	value.albedo_color = colour
	value.metallic = metal
	value.roughness = 0.76
	if glow > 0.0:
		value.emission_enabled = true
		value.emission = colour
		value.emission_energy_multiplier = glow
	return value

static func box(parent: Node3D, p: Vector3, size_m: Vector3, surface: Material) -> MeshInstance3D:
	var value := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_m
	value.mesh = mesh
	value.position = p
	value.material_override = surface
	parent.add_child(value)
	return value

static func cylinder(parent: Node3D, p: Vector3, radius: float, length_m: float, surface: Material, axis: Vector3 = Vector3.UP) -> MeshInstance3D:
	var value := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length_m
	mesh.radial_segments = 12
	value.mesh = mesh
	value.position = p
	value.quaternion = Quaternion(Vector3.UP, axis)
	value.material_override = surface
	parent.add_child(value)
	return value

static func terminal(parent: Node3D, floor_offset_m: float, archaeology: bool, tint: Color) -> void:
	var case := material(Color("#50615f"), 0.35)
	var rim := material(Color("#a79b7f"), 0.55)
	var recess := material(Color("#121e22"), 0.18)
	var signal_surface := material(tint * 0.65, 0.2, 0.35)
	var height: float = maxf(0.2, -floor_offset_m - 0.32)
	box(parent, Vector3(0.0, floor_offset_m + 0.06, -0.48), Vector3(0.60, 0.12, 0.46), case)
	box(parent, Vector3(0.0, floor_offset_m + height * 0.5 + 0.12, -0.50), Vector3(0.16, height, 0.18), case)
	box(parent, Vector3(0.0, -0.05, -0.39), Vector3(0.72, 0.66, 0.30), case)
	box(parent, Vector3(0.0, 0.035, -0.223), Vector3(0.60, 0.39, 0.04), rim)
	box(parent, Vector3(0.0, 0.035, -0.194), Vector3(0.52, 0.31, 0.03), recess)
	# The status pattern is a reflective etched face. Dynamic infrastructure
	# lighting is owned by ExpeditionView and does not come from this artwork.
	for index in range(4):
		box(parent, Vector3(-0.17, 0.13 - float(index) * 0.06, -0.172), Vector3(0.25 - float(index % 2) * 0.07, 0.012, 0.008), signal_surface)
	for side: float in [-1.0, 1.0]:
		box(parent, Vector3(side * 0.315, -0.05, -0.208), Vector3(0.045, 0.49, 0.035), rim)
		for y: float in [-0.26, 0.19]:
			cylinder(parent, Vector3(side * 0.315, y, -0.18), 0.023, 0.018, recess, Vector3.FORWARD)
	for index in range(3):
		cylinder(parent, Vector3(-0.20 + float(index) * 0.16, -0.25, -0.20), 0.036, 0.045, rim, Vector3.FORWARD)
	if archaeology:
		# Broken annulus around the reader gives recovered operational knowledge
		# a different silhouette from contemporary maintenance hardware.
		for index in range(11):
			var angle: float = float(index) / 12.0 * TAU
			var arc := box(parent, Vector3(cos(angle) * 0.54, sin(angle) * 0.54 + 0.05, -0.58), Vector3(0.16, 0.05, 0.09), rim)
			arc.rotation.z = angle + PI * 0.5
		cylinder(parent, Vector3(0.51, -0.23, -0.59), 0.045, 0.72, case)

static func cargo(parent: Node3D, claimed: bool = false) -> void:
	var case := material(Color("#6c7465"), 0.35)
	var edge := material(Color("#a48b61"), 0.55)
	var dark := material(Color("#1d2a2b"), 0.25)
	box(parent, Vector3.ZERO, Vector3(0.55, 0.45, 0.42), case)
	box(parent, Vector3(0.0, 0.19, 0.0), Vector3(0.57, 0.07, 0.44), edge)
	for x: float in [-0.20, 0.20]:
		box(parent, Vector3(x, -0.005, 0.22), Vector3(0.055, 0.44, 0.025), edge)
		box(parent, Vector3(x, -0.005, -0.22), Vector3(0.055, 0.44, 0.025), edge)
	box(parent, Vector3(0.0, 0.02, 0.23), Vector3(0.22, 0.15, 0.02), dark)
	box(parent, Vector3(0.0, 0.02, 0.245), Vector3(0.12, 0.025, 0.008), material(Color("#545e59") if claimed else Color("#c2c1a4"), 0.2, 0.15))
	for side: float in [-1.0, 1.0]:
		box(parent, Vector3(side * 0.285, 0.07, 0.0), Vector3(0.035, 0.13, 0.17), dark)

static func deck_trim(parent: Node3D, left: float, right: float, centre_y: float, height: float) -> void:
	var edge := material(Color("#6f7870"), 0.34)
	var dark := material(Color("#1e2d30"), 0.18)
	var mark := material(Color("#9e8e63"), 0.22)
	var width: float = right - left
	box(parent, Vector3((left + right) * 0.5, centre_y + height * 0.5 - 0.035, 0.82), Vector3(width, 0.055, 0.035), edge)
	box(parent, Vector3((left + right) * 0.5, centre_y - height * 0.5 + 0.035, 0.82), Vector3(width, 0.055, 0.035), dark)
	for index in range(int(ceil(width / 1.6))):
		var x: float = left + 0.20 + float(index) * 1.6
		if x >= right:
			break
		box(parent, Vector3(x, centre_y, 0.825), Vector3(0.04, maxf(0.06, height - 0.05), 0.03), edge)
		box(parent, Vector3(x + 0.16, centre_y + height * 0.5 - 0.065, 0.85), Vector3(0.12, 0.035, 0.014), mark)

static func shaft_rail(parent: Node3D, centre: Vector3, bottom_y: float, top_y: float) -> void:
	var metal := material(Color("#7f8c83"), 0.35)
	var worn := material(Color("#bca573"), 0.30)
	var height: float = top_y - bottom_y
	for sign_value: float in [-1.0, 1.0]:
		cylinder(parent, Vector3(centre.x + sign_value * 1.35, (bottom_y + top_y) * 0.5, 0.0), 0.05, height, metal)
		for index in range(int(ceil(height / 0.42))):
			var y: float = bottom_y + 0.20 + float(index) * 0.42
			if y >= top_y:
				break
			# These are wall handholds beside the physical rail, not a false floor
			# or a decorative bridge across the actual open shaft.
			box(parent, Vector3(centre.x + sign_value * 1.18, y, 0.08), Vector3(0.36, 0.06, 0.16), worn)
			if index % 4 == 0:
				box(parent, Vector3(centre.x + sign_value * 1.45, y, -0.04), Vector3(0.16, 0.14, 0.20), metal)
	var sign := Label3D.new()
	sign.text = "HANDHOLDS  /  W + A or D\nSERVICE SHAFT"
	sign.font_size = 22
	sign.pixel_size = 0.006
	sign.position = Vector3(centre.x, bottom_y + 2.5, -0.04)
	sign.modulate = Color("#c6bd97")
	sign.outline_modulate = Color("#0a1517")
	sign.outline_size = 5
	sign.no_depth_test = false
	parent.add_child(sign)
