extends SceneTree
## Read-only component accounting at unchanged application final states.

func v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func a3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		quit(2)
		return
	var input: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var results: Array = []
	for entry in input["cases"]:
		var mass: float = float(entry["requested_mass"])
		var radius: float = float(entry["size"][0]) / 2.0
		var height: float = float(entry["size"][1])
		var depth: float = float(entry["size"][2])
		# The original fixture's unchanged authored inertia expression.
		var diagonal: Vector3 = mass * Vector3(height * height + depth * depth,
			4.0 * radius * radius + depth * depth,
			4.0 * radius * radius + height * height) / 12.0
		var rotations: Array[Basis] = []
		var basis_columns: Array = []
		var requested_spin: Array[Vector3] = []
		var native_spin: Array[Vector3] = []
		for key in ["a", "b"]:
			var body: Dictionary = entry[key]
			var q: Array = body["orientation"]
			var rotation := Basis(Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])))
			rotations.append(rotation)
			basis_columns.append([a3(rotation.x), a3(rotation.y), a3(rotation.z)])
			var spin: Vector3 = v3(body["spin"])
			requested_spin.append(rotation * (diagonal * (rotation.transposed() * spin)))
			native_spin.append(rotation * (v3(body["native_principal_inertia"]) * (rotation.transposed() * spin)))
		var orbit_pair: Vector3 = v3(entry["a"]["position"]).cross(v3(entry["a"]["velocity"])) + v3(entry["b"]["position"]).cross(v3(entry["b"]["velocity"]))
		var original: Vector3 = mass * orbit_pair + requested_spin[0] + requested_spin[1]
		# A diagnostic with actual native parameters, retaining the original
		# common-mass operation order. Both bodies in this corpus have equal mass.
		var native_parameters: Vector3 = float(entry["a"]["native_mass"]) * orbit_pair + native_spin[0] + native_spin[1]
		results.append({"case": entry["case"], "basis_columns": basis_columns,
			"requested_inertia": a3(diagonal), "requested_spin_terms": [a3(requested_spin[0]), a3(requested_spin[1])],
			"native_spin_terms": [a3(native_spin[0]), a3(native_spin[1])],
			"orbit_pair_before_mass": a3(orbit_pair), "original_H": a3(original),
			"original_H_norm": original.length(), "native_parameters_H": a3(native_parameters),
			"native_parameters_H_norm": native_parameters.length()})
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	if file == null:
		quit(3)
		return
	file.store_string(JSON.stringify({"engine": Engine.get_version_info(), "cases": results,
		"scope": "Read-only unchanged-state component accounting; original gates remain authoritative"}))
	file.close()
	quit(0)
