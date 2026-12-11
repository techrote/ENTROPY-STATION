extends SceneTree
## Read-only native-state publication diagnostic. No physics is simulated here.
## The original application fixture and its acceptance result remain unchanged.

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
		var mass: float = float(entry["mass"])
		var radius: float = float(entry["size"][0]) / 2.0
		var height: float = float(entry["size"][1])
		var depth: float = float(entry["size"][2])
		# Verbatim box-inertia expression from the immutable original fixture.
		var diagonal: Vector3 = mass * Vector3(height * height + depth * depth,
			4.0 * radius * radius + depth * depth,
			4.0 * radius * radius + height * height) / 12.0
		var samples: Array = []
		for sample in entry["samples"]:
			var rotations: Array[Basis] = []
			var quaternions: Array = []
			for key in ["a", "b"]:
				var columns: Array = sample[key]["basis_columns"]
				var transform_basis := Basis(v3(columns[0]), v3(columns[1]), v3(columns[2]))
				var q := transform_basis.get_rotation_quaternion()
				quaternions.append([q.x, q.y, q.z, q.w])
				rotations.append(Basis(q))
			var va: Vector3 = v3(sample["a"]["velocity"])
			var vb: Vector3 = v3(sample["b"]["velocity"])
			var wa: Vector3 = v3(sample["a"]["spin"])
			var wb: Vector3 = v3(sample["b"]["spin"])
			var spin_a: Vector3 = rotations[0] * (diagonal * (rotations[0].transposed() * wa))
			var spin_b: Vector3 = rotations[1] * (diagonal * (rotations[1].transposed() * wb))
			var angular: Vector3 = mass * (v3(sample["a"]["position"]).cross(va) + v3(sample["b"]["position"]).cross(vb)) + spin_a + spin_b
			samples.append({"tick": sample["tick"], "angular": a3(angular),
				"angular_norm": angular.length(), "quaternion_a": quaternions[0], "quaternion_b": quaternions[1]})
		results.append({"case": entry["case"], "publication": entry["publication"],
			"inertia": a3(diagonal), "samples": samples})
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	if file == null:
		quit(3)
		return
	file.store_string(JSON.stringify({"scope": "Readout diagnostic only; no native or application physics qualification", "engine": Engine.get_version_info(), "cases": results}))
	file.close()
	quit(0)
