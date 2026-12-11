extends Node2D
## Physical, motor-driven planar machinery. Presentation receives actual bodies.
var machines: Dictionary = {}
var definitions: Dictionary = {}
var targets: Dictionary = {}
var accepted: Dictionary = {}
var blocked: Dictionary = {}
var generation: int = 0
var _power: Dictionary = {}

func initialise(layout: Dictionary) -> Dictionary:
	var source: Array = layout.get("machinery", layout.get("machines", []))
	if source.is_empty():
		source = [
			{"id": "main_gate", "closed_px": [3712.0, 1712.0], "open_px": [3712.0, 1536.0], "size_px": [32.0,160.0], "speed_px_s": 120.0},
			{"id": "service_shutter", "closed_px": [3712.0,1184.0], "open_px": [3712.0,1104.0], "size_px": [24.0,64.0], "speed_px_s": 72.0},
			{"id": "salvage_lift", "closed_px": [5376.0,1804.0], "open_px": [5376.0,1292.0], "size_px": [256.0,24.0], "speed_px_s": 108.0}
		]
	for definition in source:
		if not definition is Dictionary:
			return {"ok": false, "reason": "invalid machinery layout"}
		var id: String = str(definition.id)
		var d: Dictionary = _normalise_definition(definition)
		var body := AnimatableBody2D.new()
		body.name = id
		body.collision_layer = 1
		body.collision_mask = 2
		body.sync_to_physics = false
		body.position = _v(d.closed_px)
		var shape := RectangleShape2D.new()
		shape.size = _v(d.size_px)
		var collision := CollisionShape2D.new()
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
		machines[id] = body
		definitions[id] = d
		targets[id] = 0.0
		blocked[id] = false
		accepted[id] = _observation(id)
	return {"ok": true, "machine_ids": machines.keys()}

func _normalise_definition(raw: Dictionary) -> Dictionary:
	var id: String = str(raw.id)
	var fallback: Dictionary = {
		"main_gate": {"closed_px": [3712.0,1712.0], "open_px": [3712.0,1536.0], "size_px": [32.0,160.0], "speed_px_s": 120.0},
		"service_shutter": {"closed_px": [3712.0,1184.0], "open_px": [3712.0,1104.0], "size_px": [24.0,64.0], "speed_px_s": 72.0},
		"salvage_lift": {"closed_px": [5376.0,1804.0], "open_px": [5376.0,1292.0], "size_px": [256.0,24.0], "speed_px_s": 108.0}}
	var d: Dictionary = fallback.get(id, {}).duplicate(true)
	d.merge(raw, true)
	if raw.has("closed_position"):d.closed_px=raw.closed_position
	if raw.has("open_position"):d.open_px=raw.open_position
	if raw.has("size"):d.size_px=raw.size
	return d

func _v(array: Array) -> Vector2:
	return Vector2(float(array[0]), float(array[1]))

func command(id: String, target: float) -> Dictionary:
	if not machines.has(id) or not is_finite(target) or target < 0.0 or target > 1.0:
		return {"ok": false, "reason": "invalid machinery command"}
	if id != "service_shutter" and float(_power.get(id, 0.0)) < 0.95:
		return {"ok": false, "reason": "Service power is required. Use the compact drone service shutter to reach the generator."}
	targets[id] = target
	generation += 1
	return {"ok": true, "generation": generation, "target": target, "reason": "Motor command accepted; clearance follows the physical gate."}

func set_power(values: Dictionary) -> void:
	_power = values.duplicate()

func advance(delta: float) -> void:
	for id in machines:
		var body: AnimatableBody2D = machines[id]
		var d: Dictionary = definitions[id]
		var from: Vector2 = _v(d.closed_px)
		var to: Vector2 = _v(d.open_px)
		var target: Vector2 = from.lerp(to, float(targets[id]))
		var power: float = 1.0 if id == "service_shutter" else float(_power.get(id, 0.0))
		var candidate: Vector2 = body.position.move_toward(target, float(d.speed_px_s) * delta * power)
		var movement: Vector2 = candidate - body.position
		blocked[id] = false
		# Doors stop before intersecting actors. Lifts retain physical contact and
		# carry their loads; the rail recess excludes static structural geometry.
		if id != "salvage_lift" and movement.length_squared() > 0.0001:
			var collision := KinematicCollision2D.new()
			if body.test_move(body.global_transform, movement, collision, 0.02, true):
				blocked[id] = true
			else:
				body.position = candidate
		elif id == "salvage_lift":
			# Descending machinery stops before actors below its platform.
			# Non-recovery sweeps do not classify its supported rider as a crush.
			var collision := KinematicCollision2D.new()
			if movement.y>0.0 and body.test_move(body.global_transform,movement,collision,0.02,false):
				blocked[id]=true
			else:
				body.position=candidate
		accepted[id] = _observation(id)

func _observation(id: String) -> Dictionary:
	var body: AnimatableBody2D = machines[id]
	var d: Dictionary = definitions[id]
	var from: Vector2 = _v(d.closed_px)
	var to: Vector2 = _v(d.open_px)
	var direction: Vector2 = to - from
	var fraction: float = clampf((body.position - from).dot(direction) / maxf(0.0001, direction.length_squared()), 0.0, 1.0)
	var size: Vector2 = _v(d.size_px)
	# Gas/traversal opening is actual vacated aperture, not motor target.
	var aperture_fraction: float = clampf(body.position.distance_to(from) / maxf(1.0, size.y), 0.0, 1.0) if id != "salvage_lift" else fraction
	return {"id": id, "position_px": [body.position.x, body.position.y], "travel_fraction": fraction, "open_fraction": aperture_fraction, "target": float(targets.get(id, 0.0)), "blocked": bool(blocked.get(id, false)), "generation": generation, "body_authority": "Rapier2D/AnimatableBody2D"}

func observation(id: String) -> Dictionary:
	return accepted.get(id, {}).duplicate(true)

func snapshot() -> Dictionary:
	var rows: Dictionary = {}
	for id in machines:
		rows[id] = _observation(id)
	return {"schema_version": 1, "generation": generation, "machines": rows}

func validate_snapshot(data: Dictionary) -> Dictionary:
	if data.get("schema_version") != 1 or not data.get("machines") is Dictionary or data.machines.size() != machines.size():
		return {"ok": false, "reason": "invalid machinery snapshot"}
	for id in machines:
		var row: Dictionary = data.machines.get(id, {})
		if not row.get("position_px") is Array or row.position_px.size() != 2:
			return {"ok": false, "reason": "missing machinery pose"}
		if not is_finite(float(row.position_px[0])) or not is_finite(float(row.position_px[1])) or not is_finite(float(row.get("target", -1.0))) or float(row.get("target", -1.0)) < 0.0 or float(row.target) > 1.0:
			return {"ok": false, "reason": "invalid machinery numeric state"}
		var d: Dictionary = definitions[id]
		var from: Vector2 = _v(d.closed_px)
		var to: Vector2 = _v(d.open_px)
		var pose: Vector2 = _v(row.position_px)
		var expected: Vector2 = from.lerp(to, clampf(float(row.get("travel_fraction", -1.0)), 0.0, 1.0))
		if pose.distance_to(expected) > 0.05:
			return {"ok": false, "reason": "machinery escaped its physical rail"}
	return {"ok": true}

func restore(data: Dictionary) -> Dictionary:
	var validation: Dictionary = validate_snapshot(data)
	if not validation.ok:
		return validation
	for id in machines:
		machines[id].position = _v(data.machines[id].position_px)
		targets[id] = float(data.machines[id].target)
		blocked[id] = false
	generation = int(data.get("generation", 0)) + 1
	for id in machines:
		accepted[id] = _observation(id)
	return {"ok": true}
