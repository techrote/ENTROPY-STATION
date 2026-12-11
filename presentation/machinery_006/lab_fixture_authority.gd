extends RefCounted
## Explicit ES-006 laboratory command/state fixture. No habitat or mechanical solver.
## Integration replaces this object with the owning mission's accepted state source.

signal snapshot_ready(machine_id: String, envelope: Dictionary)

const Gate = preload("res://presentation/machinery_006/machinery_state_gate.gd")
const Clearance = preload("res://presentation/machinery_006/passage_clearance.gd")
const STEP_S: float = 1.0 / 60.0
const FIXTURE_KINDS := ["generic", "curtain", "divider", "crane", "mirror", "membrane", "frost", "insert", "glass"]
const COMMANDS := ["toggle", "activate", "set_position", "set_angle", "toggle_power", "set_power", "repair", "damage", "remove", "install", "cycle_insert", "set_frost", "set_pressure_boundary", "equalize"]

# A restored location uses a new Fixture instance. A per-instance generation
# increment alone can therefore reuse the prior lifetime's generation and admit
# a delayed command. This process-local high-water mark fences every successful
# configure/restore, including replacement instances and dormant validation probes.
# External production authorities own their own persisted generation contract.
static var _lifetime_generation: int = 0

var _environment_id: String = ""
var _machines: Dictionary = {}
var _tick: int = 0
var _accumulator_s: float = 0.0
var _receipts: Dictionary = {}

func configure(package: Dictionary) -> Dictionary:
	if not Gate.counter(package.get("schema_version", null)) or package.get("schema_version", null) != 1 or not package.get("environment_id", null) is String or not Gate.valid_id(package.environment_id):
		return _reject("Fixture requires a versioned environment package.")
	if not package.get("mechanisms", null) is Array or package.mechanisms.is_empty() or package.mechanisms.size() > 64:
		return _reject("Fixture requires 1..64 mechanism definitions.")
	var staged: Dictionary = {}
	for definition: Variant in package.mechanisms:
		if not definition is Dictionary or not definition.get("id", null) is String or not Gate.valid_id(definition.id) or staged.has(definition.id):
			return _reject("Fixture IDs must be bounded and unique.")
		var binding: Variant = definition.get("binding", {})
		if not binding is Dictionary or binding.get("source_kind", "") != "laboratory_fixture":
			return _reject("The laboratory fixture cannot impersonate an external authority.")
		for key in ["entity_id", "sector_id"]:
			if not binding.get(key, null) is String or not Gate.valid_id(binding[key]):
				return _reject("Invalid fixture binding identity.")
		var configuration: Variant = definition.get("fixture", {})
		if not configuration is Dictionary or configuration.get("kind", "generic") not in FIXTURE_KINDS:
			return _reject("Unsupported explicit fixture kind.")
		var clearance: Dictionary = Clearance.validate_definition(definition)
		if not clearance.ok:
			return _reject(str(clearance.reason))
		if configuration.has("powered") and not configuration.powered is bool:
			return _reject("Fixture powered policy must be an explicit boolean.")
		if configuration.has("aligned_angle_rad") and (not Gate.number(configuration.aligned_angle_rad) or absf(float(configuration.aligned_angle_rad)) > TAU * 16.0):
			return _reject("Fixture aligned angle must be finite radians within +/-16 turns.")
		if configuration.has("insert_states"):
			if not configuration.insert_states is Array or configuration.insert_states.is_empty() or configuration.insert_states.size() > 4:
				return _reject("Fixture insert states must be a bounded nonempty array.")
			var seen_states: Array = []
			for entry: Variant in configuration.insert_states:
				if entry not in Gate.ENUM_FIELDS.insert_state or entry in seen_states:
					return _reject("Unknown or duplicate fixture insert state.")
				seen_states.append(entry)
				var prospective: Dictionary = _default_state()
				if configuration.get("initial_state", null) is Dictionary:
					prospective.merge(configuration.initial_state, true)
				prospective.insert_state = entry
				var endpoint_error: String = _component_state_error(definition, prospective)
				if not endpoint_error.is_empty():
					return _reject(endpoint_error)
		var state: Variant = configuration.get("initial_state", null)
		var initial: Dictionary = _default_state()
		if state != null:
			if not state is Dictionary:
				return _reject("Fixture initial state must be an object.")
			initial.merge(state, true)
		var check: String = Gate.validate_snapshot(_envelope(binding, initial, 0, 0, 0))
		if not check.is_empty():
			return _reject(check)
		check = _component_state_error(definition, initial)
		if not check.is_empty():
			return _reject(check)
		var seconds: Variant = configuration.get("actuation_seconds", 1.5)
		if not Gate.number(seconds) or float(seconds) < 0.1 or float(seconds) > 30.0:
			return _reject("Fixture actuation duration must be finite in 0.1..30 seconds.")
		var commands: Variant = definition.get("commands", [])
		if not commands is Array or commands.size() > 32:
			return _reject("Fixture command list is invalid.")
		var seen_commands: Array = []
		for command: Variant in commands:
			if command not in COMMANDS or command in seen_commands:
				return _reject("Unknown or duplicate fixture command.")
			seen_commands.append(command)
		var minimum_generation: Variant = binding.get("minimum_generation", 0)
		if not Gate.counter(minimum_generation):
			return _reject("Invalid fixture generation floor.")
		staged[definition.id] = {"definition": definition.duplicate(true), "state": initial,
			"generation": int(minimum_generation), "sequence": 0,
			"targets": {"position_fraction": initial.position_fraction, "angle_rad": initial.angle_rad, "frost_fraction": initial.frost_fraction},
			"seconds": float(seconds), "clearance_fraction": float(clearance.fraction)}
	var generation: int = _lifetime_generation
	for machine_id: String in staged:
		generation = maxi(generation, int(staged[machine_id].generation))
	if generation >= Gate.MAX_COUNTER - 1:
		return _reject("Laboratory generation space is exhausted.")
	generation += 1
	for machine_id: String in staged:
		staged[machine_id].generation = generation
	_lifetime_generation = generation
	_machines = staged
	_environment_id = str(package.environment_id)
	_tick = 0
	_accumulator_s = 0.0
	_receipts.clear()
	for machine_id: String in _machines:
		_derive(machine_id)
	return {"ok": true, "classification": "laboratory_fixture_only", "mechanisms": _machines.size()}

func snapshots() -> Dictionary:
	var result: Dictionary = {}
	for machine_id: String in _machines:
		result[machine_id] = _snapshot(machine_id)
	return result

func get_state(machine_id: String) -> Dictionary:
	return _machines[machine_id].state.duplicate(true) if _machines.has(machine_id) else {}

func command(request: Dictionary) -> Dictionary:
	var machine_id: Variant = request.get("machine_id", null)
	if not machine_id is String or not _machines.has(machine_id):
		return _reject("Unknown laboratory mechanism.")
	var machine: Dictionary = _machines[machine_id]
	var binding: Dictionary = machine.definition.binding
	var command_id: Variant = request.get("command_id", null)
	if not Gate.counter(request.get("schema_version", null)) or request.get("schema_version", null) != 1 or not command_id is String or command_id.is_empty() or command_id.length() > 300:
		return _reject("Invalid command envelope.")
	if _receipts.has(command_id):
		return {"ok": false, "reason": "Duplicate command ID.", "receipt": _receipts[command_id].duplicate(true)}
	for key in ["entity_id", "sector_id"]:
		if request.get(key, null) != binding[key]:
			return _receipt(machine_id, request, false, "Command identity does not match this fixture.")
	if not Gate.counter(request.get("expected_generation", null)) or int(request.expected_generation) != int(machine.generation):
		return _receipt(machine_id, request, false, "Stale fixture generation.")
	if not Gate.counter(request.get("expected_sequence", null)) or int(request.expected_sequence) != int(machine.sequence):
		return _receipt(machine_id, request, false, "Command was based on stale completed state.")
	var kind: Variant = request.get("command", null)
	if not kind is String or kind not in machine.definition.commands:
		return _receipt(machine_id, request, false, "Command is not enabled for this fixture.")
	var value: Variant = request.get("value", null)
	var value_error: String = Gate.validate_command_value(kind, value)
	if not value_error.is_empty():
		return _receipt(machine_id, request, false, value_error)
	var actuating: bool = kind in ["toggle", "activate", "set_position", "set_angle", "cycle_insert", "set_frost"]
	var state: Dictionary = machine.state
	var configuration: Dictionary = machine.definition.get("fixture", {})
	if actuating:
		if not state.installed:
			return _receipt(machine_id, request, false, "Fixture mechanism has been removed.")
		if float(state.damage_fraction) >= 0.75:
			return _receipt(machine_id, request, false, "Fixture damage interlock requires repair.")
		if bool(configuration.get("powered", true)) and float(state.power_fraction) <= 0.05:
			return _receipt(machine_id, request, false, "Fixture power interlock: restore power first.")
		if configuration.get("kind", "generic") == "membrane" and float(state.pressure_delta_pa) > 3000.0:
			return _receipt(machine_id, request, false, "Fixture pressure interlock: equalize the declared boundary first.")
	match kind:
		"toggle", "activate":
			match configuration.get("kind", "generic"):
				"frost": machine.targets.frost_fraction = 0.0 if float(machine.targets.frost_fraction) > 0.5 else 1.0
				"insert", "glass": _cycle_insert(state, configuration)
				"mirror": machine.targets.angle_rad = 0.0 if absf(float(machine.targets.angle_rad)) > 0.01 else float(configuration.get("aligned_angle_rad", 0.28))
				_: machine.targets.position_fraction = 0.0 if float(machine.targets.position_fraction) > 0.5 else 1.0
		"set_position": machine.targets.position_fraction = float(value)
		"set_angle": machine.targets.angle_rad = float(value)
		"set_frost": machine.targets.frost_fraction = float(value)
		"cycle_insert": _cycle_insert(state, configuration)
		"toggle_power": state.power_fraction = 0.0 if float(state.power_fraction) > 0.5 else 1.0
		"set_power": state.power_fraction = float(value)
		"repair":
			state.damage_fraction = 0.0
			if state.pressure_boundary == "breached":
				state.pressure_boundary = "sealed"
		"damage":
			state.damage_fraction = 0.9
			state.operating = false
		"remove":
			state.installed = false
			state.operating = false
		"install": state.installed = true
		"set_pressure_boundary": state.pressure_boundary = str(value)
		"equalize": state.pressure_delta_pa = 0.0
	_derive(machine_id)
	_publish(machine_id)
	return _receipt(machine_id, request, true, "Accepted by explicit laboratory fixture; no physical or habitat mutation.")

func advance(delta: float) -> void:
	if not Gate.number(delta) or delta < 0.0 or _machines.is_empty():
		return
	# The fixture is a bounded demonstrator. Large wall-time gaps are not simulated.
	_accumulator_s += minf(delta, 0.25)
	while _accumulator_s >= STEP_S:
		_accumulator_s -= STEP_S
		_tick += 1
		for machine_id: String in _machines:
			var machine: Dictionary = _machines[machine_id]
			var state: Dictionary = machine.state
			var before: Dictionary = state.duplicate(true)
			var configuration: Dictionary = machine.definition.get("fixture", {})
			var allowed: bool = state.installed and float(state.damage_fraction) < 0.75 and (not configuration.get("powered", true) or float(state.power_fraction) > 0.05)
			if configuration.get("kind", "") == "membrane" and float(state.pressure_delta_pa) > 3000.0:
				allowed = false
			if allowed:
				for field: String in machine.targets:
					state[field] = move_toward(float(state[field]), float(machine.targets[field]), STEP_S / float(machine.seconds))
			_derive(machine_id)
			if state != before:
				_publish(machine_id)

func set_group_condition(power_fraction: float, damage_fraction: float) -> Dictionary:
	if not Gate.number(power_fraction) or not Gate.number(damage_fraction) or power_fraction < 0 or power_fraction > 1 or damage_fraction < 0 or damage_fraction > 1:
		return _reject("Fixture power and damage must be finite fractions.")
	for machine_id: String in _machines:
		_machines[machine_id].state.power_fraction = power_fraction
		_machines[machine_id].state.damage_fraction = damage_fraction
		_derive(machine_id)
		_publish(machine_id)
	return {"ok": true, "classification": "laboratory_fixture_only"}

func export_state() -> Dictionary:
	var entries: Dictionary = {}
	for machine_id: String in _machines:
		var machine: Dictionary = _machines[machine_id]
		entries[machine_id] = {"generation": machine.generation, "state": machine.state.duplicate(true), "targets": machine.targets.duplicate(true)}
	return {"schema_version": 1, "classification": "laboratory_fixture_only",
		"environment_id": _environment_id, "mechanisms": entries}

func restore_state(saved: Dictionary) -> Dictionary:
	if not Gate.counter(saved.get("schema_version", null)) or saved.get("schema_version", null) != 1 or saved.get("classification", "") != "laboratory_fixture_only" or saved.get("environment_id", "") != _environment_id:
		return _reject("This is not a matching laboratory fixture save.")
	var incoming: Variant = saved.get("mechanisms", null)
	if not incoming is Dictionary or incoming.size() != _machines.size():
		return _reject("Saved fixture mechanism set differs from the loaded package.")
	var staged: Dictionary = {}
	for machine_id: String in _machines:
		var data: Variant = incoming.get(machine_id, null)
		if not data is Dictionary or not Gate.counter(data.get("generation", null)) or int(data.generation) >= Gate.MAX_COUNTER:
			return _reject("Invalid saved fixture generation.")
		if not data.get("state", null) is Dictionary or not data.get("targets", null) is Dictionary:
			return _reject("Saved fixture state/targets must be objects.")
		for field: String in _default_state():
			if not data.state.has(field):
				return _reject("Saved fixture state is incomplete.")
		var envelope: Dictionary = _envelope(_machines[machine_id].definition.binding, data.state, int(data.generation), 0, 0)
		var error: String = Gate.validate_snapshot(envelope)
		if not error.is_empty():
			return _reject(error)
		error = _component_state_error(_machines[machine_id].definition, data.state)
		if not error.is_empty():
			return _reject(error)
		if data.targets.size() != 3:
			return _reject("Saved fixture targets are incomplete.")
		for field: String in ["position_fraction", "angle_rad", "frost_fraction"]:
			if not data.targets.has(field) or not Gate.number(data.targets[field]):
				return _reject("Saved fixture target is missing or nonfinite.")
			var bounds: Array = Gate.NUMERIC_FIELDS[field]
			if float(data.targets[field]) < float(bounds[0]) or float(data.targets[field]) > float(bounds[1]):
				return _reject("Saved fixture target is out of bounds.")
		var generation: int = maxi(maxi(int(data.generation), int(_machines[machine_id].generation)), _lifetime_generation) + 1
		if generation >= Gate.MAX_COUNTER:
			return _reject("Saved fixture generation cannot safely advance.")
		staged[machine_id] = {"generation": generation, "state": data.state.duplicate(true), "targets": data.targets.duplicate(true)}
	for machine_id: String in staged:
		_machines[machine_id].generation = staged[machine_id].generation
		_lifetime_generation = maxi(_lifetime_generation, int(staged[machine_id].generation))
		_machines[machine_id].state = staged[machine_id].state
		_machines[machine_id].targets = staged[machine_id].targets
		_machines[machine_id].sequence = 0
		_derive(machine_id)
	_receipts.clear()
	_accumulator_s = 0.0
	for machine_id: String in _machines:
		_publish(machine_id)
	return {"ok": true, "classification": "laboratory_fixture_only", "generation_advanced": true}

func _derive(machine_id: String) -> void:
	var machine: Dictionary = _machines[machine_id]
	var state: Dictionary = machine.state
	var configuration: Dictionary = machine.definition.get("fixture", {})
	var powered: bool = not configuration.get("powered", true) or float(state.power_fraction) > 0.05
	var working: bool = state.installed and float(state.damage_fraction) < 0.75 and powered
	if configuration.get("kind", "") == "membrane" and float(state.pressure_delta_pa) > 3000.0:
		working = false
	var moving: bool = false
	for field: String in machine.targets:
		moving = moving or not is_equal_approx(float(state[field]), float(machine.targets[field]))
	state.operating = working and moving
	state.condition = "removed" if not state.installed else ("damaged" if float(state.damage_fraction) >= 0.75 else ("operating" if state.operating else "idle"))
	state.passable = not state.installed
	match configuration.get("kind", "generic"):
		"curtain", "divider": state.passable = not state.installed or float(state.position_fraction) >= float(machine.clearance_fraction)
		"mirror":
			var target: float = float(configuration.get("aligned_angle_rad", 0.28))
			state.sensor_accessible = working and absf(float(state.angle_rad) - target) < 0.035
			state.illumination_fraction = float(state.power_fraction) if state.sensor_accessible else 0.0
		"membrane":
			if state.pressure_boundary != "breached":
				if float(state.position_fraction) >= 0.999:
					state.pressure_boundary = "open"
				elif float(state.position_fraction) <= 0.001:
					state.pressure_boundary = "sealed"
				else:
					state.pressure_boundary = "unknown"
			state.pose = "retracted" if float(state.position_fraction) >= 0.999 else "extended"
			state.illumination_fraction = 1.0 if state.pressure_boundary == "sealed" else 0.0
			# Physical clearance follows the actual completed opening. Pressure
			# interlocks actuation, but cannot create collision in an empty aperture.
			# The habitat producer owns consequences of an open unsafe boundary.
			state.passable = not state.installed or float(state.position_fraction) >= float(machine.clearance_fraction)
		"crane": state.pose = "folded" if float(state.position_fraction) >= 0.999 else "deployed"
		"insert", "glass": state.sensor_accessible = state.installed and state.insert_state == "clear"

func _publish(machine_id: String) -> void:
	_machines[machine_id].sequence += 1
	snapshot_ready.emit(machine_id, _snapshot(machine_id))

func _snapshot(machine_id: String) -> Dictionary:
	var machine: Dictionary = _machines[machine_id]
	return _envelope(machine.definition.binding, machine.state, machine.generation, _tick, machine.sequence)

static func _envelope(binding: Dictionary, state: Dictionary, generation: int, tick: int, sequence: int) -> Dictionary:
	return {"schema_version": 1, "entity_id": binding.entity_id, "sector_id": binding.sector_id,
		"generation": generation, "tick": tick, "sequence": sequence, "state": state.duplicate(true)}

func _receipt(machine_id: String, request: Dictionary, accepted: bool, reason: String) -> Dictionary:
	var receipt: Dictionary = {"schema_version": 1, "command_id": request.command_id,
		"entity_id": request.get("entity_id", ""), "sector_id": request.get("sector_id", ""),
		"generation": request.get("expected_generation", -1), "accepted": accepted, "reason": reason,
		"classification": "laboratory_fixture_only"}
	_receipts[request.command_id] = receipt.duplicate(true)
	if _receipts.size() > 256:
		_receipts.erase(_receipts.keys()[0])
	return {"ok": true, "accepted": accepted, "receipt": receipt,
		"snapshot": _snapshot(machine_id), "machine_id": machine_id}

static func _cycle_insert(state: Dictionary, configuration: Dictionary) -> void:
	var states: Array = configuration.get("insert_states", ["clear", "smoked", "opaque"])
	var index: int = states.find(state.insert_state)
	state.insert_state = states[(index + 1) % states.size()]

static func _component_state_error(definition: Dictionary, state: Dictionary) -> String:
	for component: Variant in definition.get("components", []):
		if not component is Dictionary:
			return "Fixture component definition must be an object."
		var motion: String = str(component.get("motion", "static"))
		if motion in ["static", "link"]:
			continue
		var field: String = str(component.get("field", ""))
		if not state.has(field):
			return "Fixture state omits required component field: " + field
		if motion == "pose" and (not component.get("states", null) is Dictionary or not component.states.has(str(state[field]))):
			return "Fixture state selects an unauthored component endpoint."
	return ""

static func _default_state() -> Dictionary:
	return {"position_fraction": 0.0, "angle_rad": 0.0, "power_fraction": 1.0,
		"damage_fraction": 0.0, "pressure_boundary": "unknown", "pressure_delta_pa": 0.0,
		"frost_fraction": 0.0, "insert_state": "clear", "pose": "deployed", "installed": true,
		"operating": false, "sensor_accessible": false, "passable": false, "condition": "idle", "illumination_fraction": 0.0}

static func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "classification": "laboratory_fixture_only"}
