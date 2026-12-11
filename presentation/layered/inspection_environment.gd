extends RefCounted
## Presentation-owned, reversible display policy for encoded image inspection.
## It never changes project defaults or reaches into the renderer's material state.

const OVERRIDES := {
	"tonemap_mode": Environment.TONE_MAPPER_LINEAR,
	"tonemap_exposure": 1.0,
	"glow_enabled": false,
	"fog_enabled": false,
	"volumetric_fog_enabled": false,
	"adjustment_enabled": false,
	"background_mode": Environment.BG_COLOR,
	"background_color": Color.BLACK
}
var _environment: Environment
var _requested: Dictionary = {}
var _active: bool = false

func bind(environment: Environment) -> void:
	if _environment == environment:
		return
	set_active(false)
	_environment = environment
	_requested.clear()

func set_active(value: bool) -> bool:
	if _environment == null:
		return false
	if value and not _active:
		_requested.clear()
		for property: String in OVERRIDES:
			_requested[property] = _environment.get(property)
	_active = value
	if _active:
		for property: String in OVERRIDES:
			_environment.set(property, OVERRIDES[property])
	else:
		for property: String in _requested:
			_environment.set(property, _requested[property])
		_requested.clear()
	return true

func set_requested(property: String, value: Variant) -> bool:
	if _environment == null or not OVERRIDES.has(property):
		return false
	if _active:
		_requested[property] = value
		_environment.set(property, OVERRIDES[property])
	else:
		_environment.set(property, value)
	return true

func get_requested(property: String) -> Variant:
	if _environment == null or not OVERRIDES.has(property):
		return null
	return _requested.get(property) if _active else _environment.get(property)

func is_active() -> bool:
	return _active

func get_state() -> Dictionary:
	var requested: Dictionary = {}
	var effective: Dictionary = {}
	if _environment != null:
		for property: String in OVERRIDES:
			requested[property] = get_requested(property)
			effective[property] = _environment.get(property)
	return {"active": _active, "requested": requested, "effective": effective}
