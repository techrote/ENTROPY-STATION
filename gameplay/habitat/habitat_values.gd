extends RefCounted
## Pure JSON validation. Gameplay state never persists Nodes, RIDs or Callables.

static func finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func nonnegative(value: Variant) -> bool:
	return finite_number(value) and float(value) >= 0.0

static func integer_count(value: Variant) -> bool:
	return nonnegative(value) and float(value) == floor(float(value)) and float(value) <= 1000000.0

static func nonnegative_integer(value: Variant) -> bool:
	# Clock and sequence IDs use JSON's exact integer range, not item capacity.
	return nonnegative(value) and float(value) == floor(float(value)) and float(value) <= 9007199254740991.0

static func json_value(value: Variant, depth: int = 0) -> bool:
	if depth > 32:
		return false
	if value == null or value is bool or value is String or value is StringName:
		return true
	if value is float or value is int:
		return is_finite(float(value))
	if value is Array:
		if value.size() > 10000:
			return false
		for child: Variant in value:
			if not json_value(child, depth + 1):
				return false
		return true
	if value is Dictionary:
		if value.size() > 10000:
			return false
		for key: Variant in value:
			if (not key is String and not key is StringName) or not json_value(value[key], depth + 1):
				return false
		return true
	return false

static func receipt(ok: bool, reason: String = "", extra: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"ok": ok, "reason": reason}
	result.merge(extra, true)
	return result

static func equivalent(a: Variant, b: Variant) -> bool:
	# JSON has one numeric category; Godot distinguishes int and float.
	if (a is String or a is StringName) and (b is String or b is StringName):
		return str(a) == str(b)
	if finite_number(a) and finite_number(b):
		# Godot's JSON writer rounds floating-point decimals. This tolerance is
		# much tighter than gameplay resolution; integer counts validate separately.
		return absf(float(a) - float(b)) <= maxf(0.0000000001, maxf(absf(float(a)), absf(float(b))) * 0.000000000001)
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not equivalent(a[key], b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for index: int in range(a.size()):
			if not equivalent(a[index], b[index]):
				return false
		return true
	return typeof(a) == typeof(b) and a == b
