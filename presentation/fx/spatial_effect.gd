extends Node3D
## A reusable visual effect. Never creates physics bodies or owns simulation state.
## All transforms are sector-local metres, +Y up and +Z towards a side camera.

const PLUME_SHADER = preload("res://presentation/fx/shaders/plume.gdshader")
const GLOW_SHADER = preload("res://presentation/fx/shaders/glow_particle.gdshader")
const HOLOGRAM_SHADER = preload("res://presentation/fx/shaders/hologram.gdshader")
const DISTORTION_SHADER = preload("res://presentation/fx/shaders/distortion.gdshader")

var effect_id: String = ""
var kind: String = ""
var source_entity_id: String = ""
var active: bool = false
var persistent: bool = false
var age_s: float = 0.0
var lifetime_s: float = 2.0
var intensity: float = 1.0
var particle_capacity: int = 0
var light_capacity: int = 0
var fog_capacity: int = 0
var debris_capacity: int = 0
var descriptor: Dictionary = {}

var _profile: Dictionary = {}
var _particles: GPUParticles3D
var _light: OmniLight3D
var _fog: FogVolume
var _hologram: MeshInstance3D
var _distortion: MeshInstance3D
var _arc: MultiMeshInstance3D
var _debris: MultiMeshInstance3D
var _debris_state: Array[Dictionary] = []
var _arc_clock: float = 0.0
var _seed: int = 1
var _allow_light: bool = false
var _allow_fog: bool = false
var _particle_limit: int = 0
var _geometry_recipe: Dictionary = {}
var _pose_tick: int = -1
var _pose_generation: int = -1
var _pose_elapsed: float = 0.0
var _pose_interval: float = 1.0 / 60.0
var _pose_from: Transform3D = Transform3D.IDENTITY
var _pose_target: Transform3D = Transform3D.IDENTITY

func configure(data: Dictionary, profile: Dictionary, particle_limit: int,
		allow_light: bool, allow_fog: bool, is_persistent: bool) -> void:
	var recipe: Dictionary = data.duplicate(true)
	for field: String in ["id", "position_m", "intensity", "duration_s", "source_entity_id"]:
		recipe.erase(field)
	var reuse: bool = kind == str(data.get("kind", "")) and kind != "debris"
	reuse = reuse and _profile == profile and _particle_limit == particle_limit
	reuse = reuse and _allow_light == allow_light and _allow_fog == allow_fog and persistent == is_persistent
	reuse = reuse and _geometry_recipe == recipe
	if not reuse:
		_destroy_children()
	_geometry_recipe = recipe
	descriptor = data.duplicate(true)
	_profile = profile.duplicate(true)
	effect_id = str(data.get("id", ""))
	kind = str(data.get("kind", "dust"))
	source_entity_id = str(data.get("source_entity_id", ""))
	persistent = is_persistent
	age_s = 0.0
	lifetime_s = clampf(float(data.get("duration_s", _default_lifetime(kind))), 0.08, 30.0)
	intensity = clampf(float(data.get("intensity", 1.0)), 0.0, 1.0)
	transform = Transform3D(Basis.IDENTITY, _vector(data.get("position_m", [0, 0, 0])))
	_pose_tick = -1
	_pose_generation = -1
	_seed = absi(effect_id.hash()) % 2147483000 + 1
	_allow_light = allow_light
	_allow_fog = allow_fog
	_particle_limit = maxi(0, particle_limit)
	if reuse:
		if is_instance_valid(_particles):
			_particles.seed = _seed
		activate()
		return
	particle_capacity = 0
	light_capacity = 0
	fog_capacity = 0
	debris_capacity = 0
	match kind:
		"sparks", "steam", "smoke", "thruster", "plasma", "dust":
			_make_particles()
		"arc":
			_make_arc()
		"debris":
			_make_debris()
		"hologram":
			_make_hologram()
		"distortion":
			_make_distortion()
		"light_pulse":
			pass
	if allow_light and kind in ["sparks", "arc", "thruster", "plasma", "light_pulse", "hologram"]:
		_make_light()
	if allow_fog and kind in ["steam", "smoke"]:
		_make_fog()
	activate()

func activate() -> void:
	active = true
	visible = true
	age_s = 0.0
	_arc_clock = 1.0
	if is_instance_valid(_particles):
		_particles.emitting = intensity > 0.001
		_particles.restart(true)
	_apply_intensity()

func deactivate() -> void:
	active = false
	visible = false
	if is_instance_valid(_particles):
		_particles.emitting = false
	if is_instance_valid(_light):
		_light.light_energy = 0.0

func set_intensity(value: float) -> void:
	intensity = clampf(value, 0.0, 1.0)
	_apply_intensity()

func set_render_enabled(enabled: bool) -> void:
	visible = enabled and active
	if is_instance_valid(_particles):
		_particles.emitting = enabled and active and intensity > 0.001

func advance(delta: float) -> void:
	if not active:
		return
	age_s += maxf(0.0, delta)
	if _pose_tick >= 0 and _pose_elapsed < _pose_interval:
		_pose_elapsed = minf(_pose_interval, _pose_elapsed + delta)
		transform = _pose_from.interpolate_with(_pose_target, _pose_elapsed / _pose_interval)
	if not persistent and age_s >= lifetime_s:
		deactivate()
		return
	if is_instance_valid(_arc):
		_arc_clock += delta
		# Shape updates are bounded to 12 Hz, while the enclosing transform remains continuous.
		if _arc_clock >= 1.0 / 12.0:
			_arc_clock = 0.0
			_update_arc()
	if is_instance_valid(_debris):
		_update_debris(delta)
	if is_instance_valid(_light):
		var pulse: float = 1.0
		if kind in ["arc", "sparks", "plasma"]:
			pulse = 0.74 + 0.20 * sin(age_s * 17.1 + float(_seed % 29)) + 0.06 * sin(age_s * 43.7)
		elif kind == "light_pulse":
			pulse = 0.55 + 0.45 * sin(age_s * 3.0)
		if not persistent:
			pulse *= clampf(1.0 - age_s / lifetime_s, 0.0, 1.0)
		_light.light_energy = intensity * pulse * float(descriptor.get("light_energy", 1.4))

func get_statistics() -> Dictionary:
	return {
		"id": effect_id, "kind": kind, "active": active, "persistent": persistent,
		"particle_capacity": particle_capacity, "light_capacity": light_capacity,
		"fog_capacity": fog_capacity, "debris_capacity": debris_capacity,
		"position_m": [position.x, position.y, position.z],
		"child_nodes": get_child_count()
	}

func update_pose(snapshot: Dictionary) -> void:
	# Continuous interpolation of completed snapshots, never extrapolation/authority.
	var pose: Dictionary = snapshot.get("pose_m", {})
	var target: Transform3D = transform
	if snapshot.has("position_m"):
		target.origin = _vector(snapshot["position_m"])
	elif pose.has("position_xyz"):
		target.origin = _vector(pose["position_xyz"])
	var q: Variant = pose.get("quaternion_xyzw", snapshot.get("quaternion_xyzw", []))
	if q is Array and q.size() == 4:
		var rotation_q := Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
		if rotation_q.length_squared() > 0.000001:
			target.basis = Basis(rotation_q.normalized())
	var tick: int = int(snapshot.get("tick", 0))
	var generation: int = int(snapshot.get("generation", 0))
	if _pose_tick < 0 or generation != _pose_generation:
		transform = target
		_pose_from = target
	else:
		_pose_from = transform
		_pose_interval = clampf(float(tick - _pose_tick) / 60.0, 1.0 / 240.0, 0.25)
	_pose_target = target
	_pose_tick = tick
	_pose_generation = generation
	_pose_elapsed = 0.0

func _destroy_children() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_particles = null
	_light = null
	_fog = null
	_hologram = null
	_distortion = null
	_arc = null
	_debris = null
	_debris_state.clear()

func _make_particles() -> void:
	if _particle_limit < 1:
		return
	var specs: Dictionary = _particle_spec(kind)
	var requested: int = maxi(4, int(float(specs["amount"]) * float(_profile.get("particle_scale", 1.0))))
	particle_capacity = mini(requested, _particle_limit)
	_particles = GPUParticles3D.new()
	_particles.name = "SpatialParticles"
	_particles.amount = particle_capacity
	_particles.lifetime = float(specs["life"])
	_particles.one_shot = not persistent
	_particles.explosiveness = 0.80 if not persistent else 0.0
	_particles.randomness = 0.45
	_particles.local_coords = false
	_particles.fixed_fps = 60
	_particles.interpolate = true
	_particles.fract_delta = true
	_particles.use_fixed_seed = true
	_particles.seed = _seed
	_particles.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	if kind in ["sparks", "thruster"]:
		_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = _vector(descriptor.get("direction_xyz", [0, 1, 0]), Vector3.UP).normalized()
	process.spread = float(specs["spread"])
	process.initial_velocity_min = float(specs["speed"]) * 0.65
	process.initial_velocity_max = float(specs["speed"])
	process.gravity = _vector(specs["gravity"])
	process.damping_min = float(specs["damping"])
	process.damping_max = float(specs["damping"]) * 1.2
	process.scale_min = float(specs["size"]) * 0.65
	process.scale_max = float(specs["size"])
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -16.0
	process.angular_velocity_max = 16.0
	process.lifetime_randomness = 0.25
	process.color = _colour(descriptor.get("colour", specs["colour"]))
	var extent: Vector3 = _vector(descriptor.get("extent_m", [0.12, 0.12, 0.12]))
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extent * 0.5 if kind == "dust" else Vector3(0.05, 0.05, 0.05)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.08, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0),
		Color(1, 1, 1, 0.64), Color(1, 1, 1, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	_particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var material := ShaderMaterial.new()
	if kind in ["steam", "smoke"]:
		material.shader = PLUME_SHADER
		material.set_shader_parameter("density", 0.44 if kind == "steam" else 0.58)
		material.set_shader_parameter("noise_scale", 4.0)
	else:
		material.shader = GLOW_SHADER
		material.set_shader_parameter("radiance", 1.2 if kind == "dust" else 3.0)
		material.set_shader_parameter("elongation", 2.4 if kind == "sparks" else 1.0)
	quad.material = material
	_particles.draw_pass_1 = quad
	# Visibility bounds contain initial extents and maximum travel over particle life.
	var travel: float = float(specs["speed"]) * float(specs["life"]) + float(specs["size"]) * 2.0
	var half: Vector3 = extent * 0.5 + Vector3.ONE * travel
	_particles.visibility_aabb = AABB(-half, half * 2.0)
	add_child(_particles)

func _make_arc() -> void:
	_arc = MultiMeshInstance3D.new()
	_arc.name = "SpatialArc"
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 4
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = _colour(descriptor.get("colour", [0.45, 0.74, 0.93]))
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 3.0
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = int(_profile.get("arc_segments", 12))
	_arc.multimesh = multimesh
	add_child(_arc)
	_update_arc()

func _update_arc() -> void:
	var count: int = _arc.multimesh.instance_count
	var extent: Vector3 = _vector(descriptor.get("extent_m", [1.7, 0.5, 0.4]))
	var direction: Vector3 = _vector(descriptor.get("direction_xyz", [1, 0, 0]), Vector3.RIGHT).normalized()
	var distance: float = maxf(0.3, maxf(extent.x, maxf(extent.y, extent.z)))
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + int(age_s * 12.0) * 997
	var previous := Vector3.ZERO
	for index: int in count:
		var t: float = float(index + 1) / float(count)
		var endpoint: Vector3 = direction * distance * t
		if index < count - 1:
			endpoint += Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(-0.18, 0.18), rng.randf_range(-0.12, 0.12))
		var segment: Vector3 = endpoint - previous
		var up: Vector3 = segment.normalized()
		var right: Vector3 = up.cross(Vector3.FORWARD).normalized()
		if right.length_squared() < 0.1:
			right = up.cross(Vector3.RIGHT).normalized()
		var forward: Vector3 = right.cross(up).normalized()
		var radius: float = 0.008 + intensity * 0.013
		var basis := Basis(right * radius, up * segment.length(), forward * radius)
		_arc.multimesh.set_instance_transform(index, Transform3D(basis, (previous + endpoint) * 0.5))
		previous = endpoint

func _make_debris() -> void:
	_debris = MultiMeshInstance3D.new()
	_debris.name = "DecorativeDebris"
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.albedo_color = _colour(descriptor.get("colour", [0.22, 0.19, 0.15]))
	material.metallic = 0.65
	material.roughness = 0.77
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	var max_debris: int = int(_profile.get("debris_per_effect", 12))
	debris_capacity = 1 if str(descriptor.get("motion_mode", "decorative")) == "snapshot" else clampi(int(descriptor.get("count", 12)), 1, max_debris)
	multimesh.instance_count = debris_capacity
	_debris.multimesh = multimesh
	add_child(_debris)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var extent: Vector3 = _vector(descriptor.get("extent_m", [2.0, 1.0, 0.7]))
	var direction: Vector3 = _vector(descriptor.get("direction_xyz", [0, 1, 0]), Vector3.UP)
	for index: int in debris_capacity:
		var offset := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * extent
		if str(descriptor.get("motion_mode", "decorative")) == "snapshot":
			offset = Vector3.ZERO
		var velocity := Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.3, 0.6), rng.randf_range(-0.5, 0.5))
		velocity += direction * (0.15 if persistent else 1.4) * intensity
		_debris_state.append({
			"position": offset, "origin": offset, "velocity": velocity,
			"rotation": Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU,
			"spin": Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.7, 0.7), rng.randf_range(-0.4, 0.4)),
			"size": Vector3(rng.randf_range(0.02, 0.09), rng.randf_range(0.03, 0.18), rng.randf_range(0.02, 0.06))
		})
	_update_debris(0.0)

func _update_debris(delta: float) -> void:
	for index: int in _debris_state.size():
		var state: Dictionary = _debris_state[index]
		if str(descriptor.get("motion_mode", "decorative")) == "snapshot":
			var physical_size: Vector3 = _vector(descriptor.get("debris_size_m", [0.14, 0.08, 0.06]))
			_debris.multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(physical_size), Vector3.ZERO))
			continue
		var rotation_value: Vector3 = state["rotation"]
		rotation_value += (state["spin"] as Vector3) * delta
		state["rotation"] = rotation_value
		var offset: Vector3 = state["position"]
		if persistent:
			# Decorative zero-g eddies, explicitly not a physical trajectory.
			var origin: Vector3 = state["origin"]
			var phase: float = float(index) * 1.71
			offset = origin + Vector3(sin(age_s * 0.13 + phase), cos(age_s * 0.11 + phase), sin(age_s * 0.09 + phase)) * 0.2
		else:
			offset += (state["velocity"] as Vector3) * delta
		state["position"] = offset
		var basis: Basis = Basis.from_euler(rotation_value).scaled(state["size"])
		_debris.multimesh.set_instance_transform(index, Transform3D(basis, offset))

func _make_hologram() -> void:
	_hologram = MeshInstance3D.new()
	_hologram.name = "SpatialHologram"
	_hologram.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var extent: Vector3 = _vector(descriptor.get("extent_m", [1.8, 1.2, 0.1]))
	var quad := QuadMesh.new()
	quad.size = Vector2(maxf(0.1, extent.x), maxf(0.1, extent.y))
	var material := ShaderMaterial.new()
	material.shader = HOLOGRAM_SHADER
	material.set_shader_parameter("tint", _colour(descriptor.get("colour", [0.25, 0.61, 0.49])))
	material.set_shader_parameter("phase", float(_seed % 31))
	quad.material = material
	_hologram.mesh = quad
	add_child(_hologram)

func _make_distortion() -> void:
	if not bool(_profile.get("distortion", false)):
		return
	_distortion = MeshInstance3D.new()
	_distortion.name = "LocalHeatShimmer"
	_distortion.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var extent: Vector3 = _vector(descriptor.get("extent_m", [1.0, 2.0, 0.1]))
	var quad := QuadMesh.new()
	quad.size = Vector2(maxf(0.1, extent.x), maxf(0.1, extent.y))
	var material := ShaderMaterial.new()
	material.shader = DISTORTION_SHADER
	material.set_shader_parameter("strength", 0.002)
	quad.material = material
	_distortion.mesh = quad
	add_child(_distortion)

func _make_light() -> void:
	_light = OmniLight3D.new()
	_light.name = "LocalEffectLight"
	_light.light_color = _colour(descriptor.get("colour", [0.82, 0.51, 0.25]))
	_light.omni_range = clampf(float(descriptor.get("light_range_m", 3.2)), 0.25, 12.0)
	_light.omni_attenuation = 1.5
	_light.shadow_enabled = bool(descriptor.get("shadow", false))
	add_child(_light)
	light_capacity = 1

func _make_fog() -> void:
	if not bool(_profile.get("volumetric", false)):
		return
	_fog = FogVolume.new()
	_fog.name = "LocalFogVolume"
	_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var extent: Vector3 = _vector(descriptor.get("extent_m", [1.4, 2.0, 1.2]))
	_fog.size = Vector3(maxf(0.4, extent.x), maxf(0.4, extent.y), maxf(0.4, extent.z))
	var material := FogMaterial.new()
	material.albedo = _colour(descriptor.get("colour", [0.48, 0.53, 0.55]))
	material.density = intensity * 0.035
	material.edge_fade = 0.4
	_fog.material = material
	add_child(_fog)
	fog_capacity = 1

func _apply_intensity() -> void:
	if is_instance_valid(_particles):
		_particles.amount_ratio = intensity
		_particles.emitting = active and visible and intensity > 0.001
	if is_instance_valid(_light):
		_light.light_energy = intensity * float(descriptor.get("light_energy", 1.4))
	if is_instance_valid(_hologram):
		(_hologram.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("intensity", intensity)
	if is_instance_valid(_distortion):
		(_distortion.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("opacity", intensity * 0.25)
	if is_instance_valid(_fog):
		(_fog.material as FogMaterial).density = intensity * 0.035
	if is_instance_valid(_arc):
		_arc.visible = intensity > 0.001
	if is_instance_valid(_debris):
		_debris.visible = intensity > 0.001

static func _vector(value: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback

static func _colour(value: Variant) -> Color:
	if value is Color:
		return value
	if value is Array and value.size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]), float(value[3]) if value.size() > 3 else 1.0)
	return Color.WHITE

static func _default_lifetime(value: String) -> float:
	match value:
		"arc", "sparks": return 1.4
		"smoke", "steam", "debris": return 5.0
		_: return 2.0

static func _particle_spec(value: String) -> Dictionary:
	match value:
		"sparks":
			return {"amount": 72, "life": 0.8, "speed": 4.2, "size": 0.12, "spread": 40.0, "damping": 0.4, "gravity": [0, -1.0, 0], "colour": [1.0, 0.55, 0.18]}
		"steam":
			return {"amount": 112, "life": 3.4, "speed": 1.1, "size": 0.82, "spread": 24.0, "damping": 0.10, "gravity": [0, 0.05, 0], "colour": [0.63, 0.70, 0.70]}
		"smoke":
			return {"amount": 128, "life": 5.0, "speed": 0.48, "size": 1.28, "spread": 35.0, "damping": 0.07, "gravity": [0, 0.03, 0], "colour": [0.24, 0.29, 0.31]}
		"thruster":
			return {"amount": 96, "life": 0.38, "speed": 4.8, "size": 0.32, "spread": 9.0, "damping": 0.0, "gravity": [0, 0, 0], "colour": [0.42, 0.69, 1.0]}
		"plasma":
			return {"amount": 88, "life": 1.7, "speed": 0.8, "size": 0.30, "spread": 80.0, "damping": 0.13, "gravity": [0, 0.02, 0], "colour": [0.37, 0.81, 0.64]}
		_:
			return {"amount": 224, "life": 12.0, "speed": 0.07, "size": 0.025, "spread": 180.0, "damping": 0.0, "gravity": [0, 0, 0], "colour": [0.65, 0.64, 0.50]}
