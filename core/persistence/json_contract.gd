extends RefCounted
## JSON-only contract: authoritative state never contains engine objects or handles.
const MAX_DEPTH: int = 48
const MAX_ITEMS: int = 250000
const MAX_EXACT_INTEGER: int = 9007199254740991

static func validate(value: Variant) -> Dictionary:
	var errors: Array = []
	var budget: Array = [MAX_ITEMS]
	_visit(value, "$", 0, budget, errors)
	return {"ok": errors.is_empty(), "errors": errors}

static func _visit(value: Variant, path: String, depth: int, budget: Array, errors: Array) -> void:
	if errors.size() >= 32:
		return
	budget[0] = int(budget[0]) - 1
	if int(budget[0]) < 0:
		errors.append(path + ": item budget exceeded")
		return
	if depth > MAX_DEPTH:
		errors.append(path + ": nesting limit exceeded")
		return
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return
		TYPE_INT:
			if value > MAX_EXACT_INTEGER or value < -MAX_EXACT_INTEGER:
				errors.append(path + ": integer exceeds exact JSON range")
		TYPE_FLOAT:
			if not is_finite(float(value)):
				errors.append(path + ": nonfinite number")
		TYPE_ARRAY:
			for i in range(value.size()):
				_visit(value[i], path + "[" + str(i) + "]", depth + 1, budget, errors)
				if errors.size() >= 32:
					return
		TYPE_DICTIONARY:
			for key in value:
				# GDScript's dictionary.field assignment can intern a new key.
				# StringName keys serialize to stable text, not runtime handles.
				if not typeof(key) in [TYPE_STRING, TYPE_STRING_NAME]:
					errors.append(path + ": dictionary keys must be strings")
					continue
				if key in ["engine_rid", "runtime_handle", "instance_id", "node_path"]:
					errors.append(path + "." + str(key) + ": temporary engine identity forbidden")
					continue
				_visit(value[key], path + "." + str(key), depth + 1, budget, errors)
				if errors.size() >= 32:
					return
		_:
			errors.append(path + ": non-JSON engine value forbidden")

static func is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))

static func is_integer(value: Variant) -> bool:
	return is_number(value) and float(value) == floor(float(value)) and abs(float(value)) <= float(MAX_EXACT_INTEGER)

static func vector(value: Variant, size: int) -> bool:
	if not value is Array or value.size() != size:
		return false
	for item in value:
		if not is_number(item):
			return false
	return true

static func canonical(value: Variant) -> String:
	# The exact byte string, rather than a parse-and-reserialize result, is hashed.
	return JSON.stringify(value, "", true, true)
