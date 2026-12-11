extends "res://presentation/layered/hybrid_actor_presenter.gd"
## Exhibition facade over the reusable snapshot presenter.
## Fixture motion is already sampled per rendered frame; completed physical
## snapshots use the bounded arrival interpolation implemented by the base class.
const SalvagerModel = preload("res://presentation/exhibition/preview_actor.gd")
var preview_model: Node3D

func _ready() -> void:
	preview_model = SalvagerModel.new()
	adopt_live_model(preview_model)
	set_interpolation_period(1.0 / 60.0)

func apply_snapshot(snapshot: Dictionary, completed_tick: Variant = null, completed_sequence: Variant = null) -> bool:
	var state: Variant = snapshot.get("state", {})
	var is_fixture: bool = state is Dictionary and state.get("adapter", "") == "visual_mock"
	var receipt: Dictionary = submit_snapshot(snapshot, completed_tick, completed_sequence)
	if not receipt.ok:
		return false
	interpolation_enabled = not is_fixture
	if is_fixture:
		apply_interpolation(1.0)
	apply_motion_hint(snapshot.get("linear_velocity_m_s", [0,0,0]))
	return true

func apply_motion_hint(velocity: Variant) -> void:
	if not is_instance_valid(preview_model) or not velocity is Array or velocity.size() != 3:
		return
	preview_model.apply_motion_hint(velocity)

