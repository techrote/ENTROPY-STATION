extends RefCounted
## Pure JSON validation. Gameplay state never persists Nodes, RIDs or Callables.

static func finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func nonnegative(value: Variant) -> bool:
	return finite_number(value) and float(value) >= 0.0

static func integer_count(value: Variant) -> bool:
	return nonnegative(value) and float(value) == floor(float(value)) and float(value) <= 1000000.0

static func json_value(value: Variant, depth: int = 0) -> bool:
	if depth > 32:
		return false
	if value == null or value is bool or value is String:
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
			if not key is String or not json_value(value[key], depth + 1):
				return false
		return true
	return false

static func receipt(ok: bool, reason: String = "", extra: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"ok": ok, "reason": reason}
	result.merge(extra, true)
	return result
