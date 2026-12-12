extends SceneTree
## Isolated presentation contract probe with synthetic completed observations.
## It is not a physical actuator, atmosphere or hardware qualification.
const ActorSkin := preload("res://presentation/reclamation/actor_visual.gd")
const District := preload("res://presentation/reclamation/mooring_district.gd")
class ObservedActor extends Node2D:
	var family := "spacecraft"
	var profile := {"turn_accel_rad_s2":4.0}
	var procedural_skin_enabled := true
	var _support_body: Object
	var _support_point := Vector2.ZERO
	var support_normal := Vector2.UP
	var state := {"energy_fraction":1.0,"integrity":1.0,"temperature_k":293.15,"grounded":false,"controlled":true,"attached":false,"inertia_kg_m2":2135.0,"actuator":{"powered":true,"force_n":[0.0,6800.0],"torque_nm":0.0,"throttle":1.0,"energy_scale":1.0}}
	func observation() -> Dictionary:return state.duplicate(true)
var checks: Array = []
func _initialize() -> void:_run.call_deferred()
func _check(name_value: String, passed: bool, detail: Variant={}) -> void:
	checks.append({"name":name_value,"pass":passed,"detail":detail})
func _step_skin(skin: Node2D, count: int=120) -> void:
	for _i in count:
		skin._process(1.0/120.0)
		skin._fx._process(1.0/120.0)
func _count(fx: Node2D, kind: String) -> int:return int(fx.diagnostics().emitted.get(kind,0))

func _run() -> void:
	var actor := ObservedActor.new()
	root.add_child(actor)
	var skin := ActorSkin.new()
	actor.add_child(skin)
	_check("native skin and explicit material channels bind",skin.configure(actor) and bool(skin._material.get_shader_parameter("registered_channels")))
	skin.set_process(false);skin._fx.set_process(false)
	_step_skin(skin)
	_check("completed upward force emits two downward nozzles",skin._active_jets.size()==2 and skin._active_jets[0].direction==Vector2.DOWN and _count(skin._fx,"thrust")>0)
	actor.state.actuator.force_n=[0.0,0.0];actor.state.actuator.energy_scale=0.0;actor.state.energy_fraction=0.0
	var before := _count(skin._fx,"thrust")
	_step_skin(skin)
	_check("depleted final wrench emits no thrust despite raw throttle1",skin._active_jets.is_empty() and _count(skin._fx,"thrust")==before)
	actor.state.actuator.force_n=[6800.0,0.0];actor.state.actuator.energy_scale=1.0;actor.state.energy_fraction=1.0
	_step_skin(skin,1)
	_check("lateral final force chooses opposing hull jet",skin._active_jets.size()==1 and skin._active_jets[0].direction==Vector2.LEFT)
	actor.state.actuator.force_n=[0.0,-6800.0]
	_step_skin(skin,1)
	_check("reverse final force chooses upper opposing jet",skin._active_jets.size()==1 and skin._active_jets[0].direction==Vector2.UP)
	actor.state.attached=true
	before=_count(skin._fx,"thrust");_step_skin(skin)
	_check("stowed actor produces no new thrust",skin._active_jets.is_empty() and _count(skin._fx,"thrust")==before)
	actor.state.attached=false;actor.state.actuator.powered=false
	before=_count(skin._fx,"thrust");_step_skin(skin)
	_check("powered-off actor produces no new thrust",skin._active_jets.is_empty() and _count(skin._fx,"thrust")==before)
	actor.state.temperature_k=560.0
	_step_skin(skin)
	_check("measured overheat emits smoke even after power stops",_count(skin._fx,"smoke")>0)
	actor.state.temperature_k=293.15
	before=_count(skin._fx,"smoke");_step_skin(skin,300)
	_check("cooled intact actor stops smoke and old particles expire",_count(skin._fx,"smoke")==before and int(skin._fx.diagnostics().active)==0)
	actor.state.integrity=0.4
	_step_skin(skin)
	_check("actual integrity loss independently emits damage smoke",_count(skin._fx,"smoke")>before)
	skin._fx.emit_particles("spark",Vector2.ZERO,Vector2.UP,1.0,1000)
	_check("actor particle pool has strict high bound",int(skin._fx.diagnostics().active)<=36 and int(skin._fx.diagnostics().capacity)==36)
	skin.set_quality("low")
	_check("actor low quality bounds pool and skips normal sampling",int(skin._fx.diagnostics().active)<=8 and not bool(skin._material.get_shader_parameter("relief_enabled")))
	seed(7351);var expected := randf();seed(7351)
	skin._fx.clear_ephemeral();skin._fx.emit_particles("spark",Vector2.ZERO,Vector2.UP,1.0,8)
	_check("private particle RNG leaves global gameplay sequence untouched",randf()==expected)
	var district := District.new()
	root.add_child(district)
	district.set_process(false);district._fx.set_process(false)
	_check("gallery machinery console and foreground maps all bind",district._relight_materials.size()>4 and district._relight_materials.all(func(effect:ShaderMaterial)->bool:return bool(effect.get_shader_parameter("registered_channels"))))
	district.apply_environment_state({"power_fraction":0.0,"gravity_power_fraction":0.0,"gravity_mps2":0.0,"restoration_serial":0,"connections":{}})
	district._emit_environment_fx(1.0)
	_check("unpowered closed environment emits no particles",int(district.fx_diagnostics().active)==0)
	var active := {"power_fraction":1.0,"gravity_power_fraction":1.0,"gravity_mps2":3.2,"restoration_serial":1,"connections":{"main_gate":{"signed_flow_mol_s":-50.0,"pressure_delta_pa":12000.0,"open_fraction":0.5}}}
	district.apply_environment_state(active)
	for _i in 120:district._emit_environment_fx(1.0/120.0);district._fx._process(1.0/120.0)
	_check("accepted restoration flow and powered gravity emit distinct effects",_count(district._fx,"spark")==24 and _count(district._fx,"steam")>0 and _count(district._fx,"plasma")>0)
	district.apply_environment_state(active)
	_check("same accepted restoration serial does not replay sparks",_count(district._fx,"spark")==24)
	district.apply_environment_state({"restoration_serial":0})
	district.apply_environment_state({"restoration_serial":1})
	_check("power loss and return cannot replay the same accepted transaction",_count(district._fx,"spark")==24)
	var actual_origin: Vector2 = district._pressure_jet_origin("main_gate",{"open_fraction":0.1,"physical_aperture":{"position_px":[3712,1694.4]}})
	_check("gas origin lies in actual partial physical opening",actual_origin.y>=1774.4 and actual_origin.y<=1792.0,actual_origin.y)
	district.reset_transients(1)
	district.apply_environment_state({"restoration_serial":1})
	_check("restored paid receipt baselines without replay and clears particles",_count(district._fx,"spark")==24 and int(district.fx_diagnostics().active)==0)
	var steam_before := _count(district._fx,"steam")
	var plasma_before := _count(district._fx,"plasma")
	active.connections.main_gate.signed_flow_mol_s=0.0;active.connections.main_gate.pressure_delta_pa=0.0;active.gravity_power_fraction=0.0;active.gravity_mps2=0.0
	district.apply_environment_state(active)
	for _i in 240:district._emit_environment_fx(1.0/120.0);district._fx._process(1.0/120.0)
	_check("equalized pressure and powered-off gravity stop emission",_count(district._fx,"steam")==steam_before and _count(district._fx,"plasma")==plasma_before and int(district.fx_diagnostics().active)==0)
	active.connections.main_gate.signed_flow_mol_s=-50.0;active.connections.main_gate.pressure_delta_pa=12000.0;active.connections.main_gate.open_fraction=0.0
	district.apply_environment_state(active);district._emit_environment_fx(1.0)
	_check("closed physical aperture suppresses stale flow observation",_count(district._fx,"steam")==steam_before)
	district._fx.emit_particles("spark",Vector2.ZERO,Vector2.UP,1.0,1000)
	_check("world particle pool has strict high bound",int(district.fx_diagnostics().active)<=144)
	district.set_quality("low")
	_check("world low quality bounds pool",int(district.fx_diagnostics().active)<=28)
	var passed := checks.all(func(item:Dictionary)->bool:return bool(item.pass))
	var report := {"schema":"es007.presentation-fx-contract.v1","pass":passed,"passed":checks.filter(func(item:Dictionary)->bool:return bool(item.pass)).size(),"total":checks.size(),"scope":"isolated presentation contract with synthetic completed observations; no physical or hardware qualification","checks":checks,"thread_key":ProjectSettings.get_setting("physics/rapier/solver/num_threads",-1),"engine":Engine.get_version_info().string}
	var file := FileAccess.open("res://docs/reclamation/fx-qualification.json",FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(report,"\t")+"\n")
	print("ES007_FX_CONTRACT "+JSON.stringify(report))
	quit(0 if passed else 1)
