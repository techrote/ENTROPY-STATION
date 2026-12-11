extends Node3D
## Presentation-only bridge for either a lit RGBA card, an owned live model, or both.
## Rejects collision/physics authority anywhere in an adopted model subtree.

signal snapshot_accepted(receipt: Dictionary)
signal snapshot_rejected(reason: String)
const Interpolator = preload("res://presentation/layered/snapshot_interpolator.gd")
const Guard = preload("res://presentation/layered/manifest_guard.gd")
const Materials = preload("res://presentation/layered/layer_material.gd")

var interpolation_enabled: bool = true
var automatic_interpolation: bool = true
var sprite_billboard: bool = false
var billboard_camera: Camera3D
var _poses = Interpolator.new()
var _live_model: Node3D
var _sprite: MeshInstance3D
var _sprite_textures: Dictionary = {}
var _mode: String = "live_model"
var _blend_start := Transform3D.IDENTITY
var _blend_target := Transform3D.IDENTITY
var _blend_elapsed: float = 1.0
var _blend_period: float = 1.0 / 60.0

func _init() -> void:
	# This node already interpolates completed snapshots in presentation time.
	# Enabling engine physics interpolation as well would add another transform delay.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func submit_snapshot(record: Dictionary, completed_tick: Variant = null, completed_sequence: Variant = null, cut: bool = false) -> Dictionary:
	var receipt: Dictionary = _poses.submit_snapshot(record, completed_tick, completed_sequence, cut)
	if receipt.ok:
		_blend_start = transform
		_blend_target = _poses.sample_transform(1.0)
		_blend_elapsed = 0.0
		if _poses.get_statistics().buffered_snapshots == 1 or not interpolation_enabled:
			apply_interpolation(1.0)
			_blend_start = transform
			_blend_elapsed = _blend_period
		snapshot_accepted.emit(receipt)
	else:
		snapshot_rejected.emit(str(receipt.reason))
	return receipt

func reset_entity(entity_id: String = "") -> void:
	_poses.reset(entity_id)
	_blend_elapsed = _blend_period

func set_interpolation_period(seconds: float) -> bool:
	if not is_finite(seconds) or seconds < 0.001 or seconds > 0.2:
		return false
	_blend_period = seconds
	return true

func adopt_live_model(model: Node3D) -> Dictionary:
	## Explicitly transfer a purely visual model's node ownership to this presenter.
	if not is_instance_valid(model) or model == self or model.is_ancestor_of(self):
		return {"ok": false, "errors": ["Model must be a valid independent Node3D subtree."]}
	if _contains_physics_authority(model):
		return {"ok": false, "errors": ["A presentation adapter cannot adopt or move collision/physics authority. Supply its visual model only."]}
	if model == _live_model:
		return {"ok": true, "errors": []}
	if is_instance_valid(_live_model):
		remove_child(_live_model)
		_live_model.queue_free()
	_live_model = model
	if model.get_parent() != null:
		model.reparent(self, false)
	else:
		add_child(model)
	model.transform = Transform3D.IDENTITY
	_refresh_representation()
	return {"ok": true, "errors": []}

func load_sprite(layer: Dictionary, size_m: Vector2, foot_offset_m: Vector3 = Vector3.ZERO) -> Dictionary:
	## Texture metadata uses the same colour/normal/emissive conventions as environment layers.
	## size_m is independent of the image resolution; the card's origin is at its feet.
	if not size_m.is_finite() or size_m.x <= 0.0 or size_m.y <= 0.0 or maxf(size_m.x, size_m.y) > 1000.0 or not foot_offset_m.is_finite() or maxf(maxf(absf(foot_offset_m.x), absf(foot_offset_m.y)), absf(foot_offset_m.z)) > 1000.0:
		return {"ok": false, "errors": ["Sprite dimensions and foot offset must be finite canonical metres."]}
	var definition := layer.duplicate(true)
	definition["id"] = str(definition.get("id", "actor_sprite"))
	definition["depth_m"] = 0.0
	definition["order"] = 0
	definition["parallax"] = 1.0
	definition["alpha_mode"] = definition.get("alpha_mode", "cutout")
	var wrapper := {
		"schema_version": 2, "environment_id": "presentation:sprite",
		"projection": "side", "extent_m": [size_m.x, size_m.y],
		"layers": [definition], "anchors": [], "colliders": []
	}
	var checked: Dictionary = Guard.validate(wrapper)
	if not checked.ok:
		return checked
	if definition.get("maps", {}).has("depth"):
		return {"ok": false, "errors": ["Actor sprite depth reconstruction is not supported; use a live model for that geometry."]}
	var textures: Dictionary = {}
	var errors: Array[String] = []
	for path in Guard.texture_paths(wrapper):
		if not ResourceLoader.exists(path):
			errors.append("Sprite texture unavailable: %s." % path)
			continue
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
		if texture == null or texture.get_width() < 1 or texture.get_height() < 1 or texture.get_width() > Guard.MAX_TEXTURE_DIMENSION or texture.get_height() > Guard.MAX_TEXTURE_DIMENSION:
			errors.append("Sprite texture has invalid type or dimensions: %s." % path)
		else:
			textures[path] = texture
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var albedo: Texture2D = textures[definition.albedo]
	var dimensions := Vector2i(albedo.get_width(), albedo.get_height())
	if definition.has("dimensions_px") and dimensions != Vector2i(int(definition.dimensions_px[0]), int(definition.dimensions_px[1])):
		errors.append("Sprite dimensions_px does not match its actual artwork.")
	for texture in textures.values():
		if dimensions != Vector2i(texture.get_width(), texture.get_height()):
			errors.append("Sprite auxiliary maps must match its colour dimensions.")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var card := MeshInstance3D.new()
	card.name = "LitActorSprite"
	var mesh := QuadMesh.new()
	mesh.size = size_m
	card.mesh = mesh
	card.material_override = Materials.create(definition, textures)
	card.position = foot_offset_m + Vector3(0.0, size_m.y * 0.5, 0.0)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if is_instance_valid(_sprite):
		remove_child(_sprite)
		_sprite.queue_free()
	_sprite = card
	_sprite_textures = textures
	add_child(card)
	_refresh_representation()
	return {"ok": true, "errors": [], "representation": "depth_tested_lit_rgba_card"}

func set_representation(mode: String) -> bool:
	if not mode in ["live_model", "sprite", "hybrid"]:
		return false
	if mode in ["live_model", "hybrid"] and not is_instance_valid(_live_model):
		return false
	if mode in ["sprite", "hybrid"] and not is_instance_valid(_sprite):
		return false
	_mode = mode
	_refresh_representation()
	return true

func _refresh_representation() -> void:
	if is_instance_valid(_live_model):
		_live_model.visible = _mode in ["live_model", "hybrid"]
	if is_instance_valid(_sprite):
		_sprite.visible = _mode in ["sprite", "hybrid"]

func apply_interpolation(fraction: float) -> bool:
	if not _poses.has_snapshot() or not is_finite(fraction):
		return false
	transform = _poses.sample_transform(fraction if interpolation_enabled else 1.0)
	return true

func sample_pose(fraction: float) -> Dictionary:
	return _poses.sample_fraction(fraction)

func _process(delta: float) -> void:
	advance_presentation(delta)

func advance_presentation(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	if automatic_interpolation and _poses.has_snapshot():
		# A one-shot arrival blend cannot rewind when a physics tick has no new snapshot.
		_blend_elapsed = minf(_blend_elapsed + delta, _blend_period)
		var alpha: float = _blend_elapsed / _blend_period if interpolation_enabled else 1.0
		var from_rotation := _blend_start.basis.get_rotation_quaternion()
		var to_rotation := _blend_target.basis.get_rotation_quaternion()
		transform = Transform3D(Basis(from_rotation.slerp(to_rotation, alpha).normalized()), _blend_start.origin.lerp(_blend_target.origin, alpha))
	if sprite_billboard and is_instance_valid(_sprite) and is_instance_valid(billboard_camera):
		_sprite.global_basis = billboard_camera.global_basis.orthonormalized()

func get_statistics() -> Dictionary:
	var result: Dictionary = _poses.get_statistics()
	result["representation"] = _mode
	result["live_model_available"] = is_instance_valid(_live_model)
	result["sprite_available"] = is_instance_valid(_sprite)
	result["sprite_texture_count"] = _sprite_textures.size()
	result["automatic_interpolation"] = automatic_interpolation
	result["interpolation_period_s"] = _blend_period
	result["automatic_policy"] = "one_shot_arrival_blend_no_extrapolation"
	return result

static func _contains_physics_authority(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionObject2D:
		return true
	for child in node.get_children():
		if _contains_physics_authority(child):
			return true
	return false
