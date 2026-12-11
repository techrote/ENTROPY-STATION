@tool
extends RefCounted
## Addon-local reversible display policy. Validation has no presentation dependency.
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
var _saved: Dictionary = {}
var _active: bool = false

func bind(environment: Environment) -> void:
	if _environment == environment:
		return
	set_active(false)
	_environment = environment
	_saved.clear()

func set_active(value: bool) -> void:
	if _environment == null:
		return
	if value and not _active:
		for property: String in OVERRIDES:
			_saved[property] = _environment.get(property)
	_active = value
	if _active:
		for property: String in OVERRIDES:
			_environment.set(property, OVERRIDES[property])
	else:
		for property: String in _saved:
			_environment.set(property, _saved[property])
		_saved.clear()

func get_state() -> Dictionary:
	var effective: Dictionary = {}
	if _environment != null:
		for property: String in OVERRIDES:
			effective[property] = _environment.get(property)
	return {"active":_active, "effective":effective, "saved_presentation":_saved.duplicate()}
