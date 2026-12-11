extends SceneTree
## Actual integrated authority: no fake bridge, no direct pressure/knowledge/resource edits.
const Expedition = preload("res://scenes/laboratories/habitat/habitat_expedition.gd")
const Store = preload("res://core/persistence/habitat_save_store.gd")
const Values = preload("res://gameplay/habitat/habitat_values.gd")
var checks: int = 0
var failures: Array = []
var findings: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
	return condition

func _ok(receipt: Dictionary, message: String) -> bool:
	return _check(bool(receipt.get("ok",false)),message+" :: "+JSON.stringify(receipt))

func _wait(expedition: RefCounted, seconds: float) -> bool:
	var queued: Dictionary = expedition.queue_wait(seconds)
	if not queued.get("ok",false):
		return _ok(queued,"Queue physical elapsed time")
	var count: int = 0
	while float(expedition.pending_s) >= 0.1-0.0000001 and count < 2000:
		var result: Dictionary = expedition.advance(0.0)
		if not result.get("ok",false):
			return _ok(result,"Advance connected world")
		count += 1
	return _check(count<2000,"Elapsed time is processed with bounded per-call work and retained debt")

func _walk_to(expedition: RefCounted, target_id: String) -> bool:
	var count: int = 0
	while expedition.distance_to_exit(target_id)>1.3 and count<800:
		var p: Array = expedition.player_entity.pose_m.position_xyz
		var delta: Vector2 = expedition.exit_anchor(target_id)-Vector2(float(p[0]),float(p[1]))
		if not delta.is_finite():
			return _check(false,"Walking requires authored local hatch anchor")
		expedition.move_local(delta.normalized(),0.1)
		var result: Dictionary = expedition.advance(0.1)
		if not result.get("ok",false):
			return _ok(result,"Simulation continues during spatial approach")
		count += 1
	return _check(count<800,"Continuous movement reaches the authored pressure hatch")

func _go(expedition: RefCounted, alias: String, close_behind: bool = true) -> bool:
	var target: String = str(expedition.world.roles[alias])
	var edge: Dictionary = {}
	for candidate in expedition.exits():
		if candidate.target_id == target:
			edge = candidate
	if not _check(not edge.is_empty(),"Connected traversal to "+alias):
		return false
	if not _ok(expedition.set_hatch(str(edge.connection_id),true),"Open the actual pressure boundary for "+alias):
		return false
	if not _walk_to(expedition,target):
		return false
	if not _ok(expedition.travel(target),"Traverse to "+alias):
		return false
	if close_behind:
		return _ok(expedition.set_hatch(str(edge.connection_id),false),"Reseal pressure boundary behind explorer")
	return true

func _action(expedition: RefCounted, id: String, target: String = "", params: Dictionary = {}) -> bool:
	return _ok(expedition.perform(id,target,params),"Expedition action "+id)

func _campaign() -> RefCounted:
	var expedition = Expedition.new()
	if not _ok(expedition.start(),"Start original generated habitat expedition"):
		return expedition
	_check(expedition.world.sectors.size()==10,"Ten connected authored/procedural sectors")
	_check(expedition.simulation.snapshot().machines.size()==5,"Actual infrastructure configured from explicit topology")
	_check(expedition.player_entity.physics_domain=="none","Survey controller does not duplicate mission001 rigid-body authority")
	_check(not expedition.travel(expedition.world.roles.archive).ok,"Arbitrary remote room travel rejected")
	_check(not expedition.travel(expedition.world.roles.vestibule).ok,"Remote hatch crossing requires spatial approach")
	_check(not expedition.perform("salvage","anchorage:vault_salvage").ok,"Remote salvage rejected")
	_check(not expedition.perform("establish_refuge","anchorage:refuge_slot").ok,"Unsafe remote foothold rejected")
	if not _go(expedition,"vestibule") or not _go(expedition,"workshop"):
		return expedition
	_action(expedition,"observe","anchorage:coolant_observation")
	_action(expedition,"decipher","anchorage:coolant_observation")
	_check(expedition.gameplay.snapshot().knowledge.has("coolant_route"),"Operational knowledge is obtained from local evidence")
	_action(expedition,"salvage","anchorage:workshop_salvage")
	var inventory_before: Dictionary = expedition.gameplay.snapshot().inventory
	_check(not expedition.perform("salvage","anchorage:workshop_salvage").ok,"Salvage cannot be collected twice")
	_check(Values.equivalent(inventory_before,expedition.gameplay.snapshot().inventory),"Rejected salvage preserves inventory and journal")
	if not _go(expedition,"service_bypass"):
		return expedition
	_action(expedition,"salvage","anchorage:bypass_salvage")
	if not _go(expedition,"workshop") or not _go(expedition,"switchroom") or not _go(expedition,"coolant_gallery"):
		return expedition
	_action(expedition,"repair_coolant","anchorage:coolant_return")
	_check(not expedition.simulation.snapshot().pipes["anchorage:coolant_return"].damaged,"A carried sleeve seals the physical coolant leak")
	_check(expedition.gameplay.inventory.count("coolant_patch")==0,"Repair consumes exactly one carried sleeve")
	_check(not expedition.perform("repair_coolant","anchorage:coolant_return").ok,"Already sealed pipe cannot consume another part")
	if not _go(expedition,"switchroom"):
		return expedition
	_action(expedition,"diagnose","anchorage:generator")
	_action(expedition,"replace_fuse","anchorage:generator")
	_action(expedition,"reset_breaker","anchorage:service_bus")
	_action(expedition,"restore_ventilation","anchorage:ventilator")
	_wait(expedition,5.0)
	var running: Dictionary = expedition.simulation.snapshot()
	_check(float(running.machines["anchorage:generator"].output_w)>0.0,"Restored generator supplies actual electrical work")
	_check(float(running.machines["anchorage:coolant_pump"].power_fraction)>0.99,"Coolant pump receives allocated power")
	_check(not running.machines["anchorage:generator"].damaged,"Actual generator component repaired")
	if not _go(expedition,"coolant_gallery") or not _go(expedition,"archive"):
		return expedition
	var vault_id: String = str(expedition.world.roles.machine_vault)
	var vault_edge: Dictionary = {}
	for edge in expedition.exits():
		if edge.target_id==vault_id:
			vault_edge=edge
	_ok(expedition.set_hatch(str(vault_edge.connection_id),true),"Open vault pressure boundary")
	_walk_to(expedition,vault_id)
	_check(not expedition.travel(vault_id).ok,"Knowledge interlock blocks vault despite open pressure hatch")
	_action(expedition,"observe","anchorage:service_record")
	_action(expedition,"decipher","anchorage:service_record")
	_ok(expedition.travel(vault_id),"Understood service sequence unlocks actual traversal")
	_ok(expedition.set_hatch(str(vault_edge.connection_id),false),"Reseal archive after entry")
	_action(expedition,"authenticate_security")
	_wait(expedition,2.0)
	_check(expedition.gameplay.snapshot().autonomy.actors["anchorage:security"].authorized_player,"Local obsolete defence recognizes learned service access")
	_action(expedition,"salvage","anchorage:vault_salvage")
	_check(expedition.gameplay.inventory.count("ancient_coupler")==1,"Archaeology yields recoverable functional equipment")
	if not _go(expedition,"refuge"):
		return expedition
	_wait(expedition,100.0)
	var refuge: Dictionary = expedition.environment()
	findings["restored_refuge"] = {"pressure_pa":refuge.pressure_pa,"oxygen_partial_pa":refuge.oxygen_partial_pa,"temperature_k":refuge.temperature_k,"elapsed_s":expedition.elapsed_s}
	_check(float(refuge.pressure_pa)>=50000.0 and float(refuge.oxygen_partial_pa)>=16000.0,"Refuge actually becomes breathable")
	_check(float(refuge.temperature_k)>=275.0 and float(refuge.temperature_k)<=310.0,"Refuge has viable thermal conditions")
	_check(float(expedition.gameplay.status().safe_dwell_s)>=30.0,"Safe state remains continuous for30 seconds")
	_action(expedition,"establish_refuge","anchorage:refuge_slot")
	_check(expedition.gameplay.snapshot().safe_compartments.has(expedition.world.roles.refuge),"Persistent foothold is backed by physical conditions and resources")
	var placement: Dictionary = expedition.gameplay.snapshot().construction.placements.get("anchorage:refuge_slot",{})
	_check(placement.get("physics_domain")=="none","Construction requests attachment without inventing a second physics owner")
	var ledgers: Dictionary = expedition.simulation.balance()
	findings["campaign_ledger"] = ledgers
	findings["survivor"] = expedition.gameplay.snapshot().autonomy.actors["anchorage:survivor"].duplicate(true)
	findings["remaining_air_mol"] = expedition.simulation.snapshot().gas_sources["anchorage:air_reserve"].gas_mol
	_check(float(expedition.gameplay.survival.state.health)>0.0,"Normal exploration remains survivable with sensible reserves")
	return expedition

func _persistence(expedition: RefCounted) -> void:
	if not expedition.ready:
		return
	var path: String = "user://habitat-tests/expedition-%s.json" % str(Time.get_ticks_usec())
	expedition.queue_wait(12.35)
	var before_elapsed: float = expedition.elapsed_s
	var before_pending: float = expedition.pending_s
	if not _ok(expedition.save_to(path),"Atomic whole-expedition save at a nonzero queued-time boundary"):
		return
	var saved: Dictionary = expedition.snapshot()
	_check(absf(float(saved.streaming.clock_s)-before_elapsed)<0.000001,"Save reconciles streamed sectors to completed simulation time")
	_check(absf(float(saved.integration.pending_s)-before_pending)<0.000001,"Save retains unprocessed elapsed-time debt")
	var clone = Expedition.new()
	var encoded: Dictionary = Store.encode(saved,1)
	if not _ok(encoded,"Encode integrated authoritative snapshot"):
		return
	var decoded: Dictionary = Store.decode(encoded.text)
	if not _ok(decoded,"Decode integrated authoritative snapshot"):
		return
	if not _ok(clone.restore(decoded.payload),"Restore every authority transactionally from JSON numeric types"):
		return
	_wait(expedition,20.0)
	_wait(clone,20.0)
	var expected: Dictionary = clone.simulation.snapshot()
	for id in expected.compartments:
		var actual: Dictionary = expedition.simulation.compartment(id)
		_check(absf(float(actual.pressure_pa)-float(expected.compartments[id].pressure_pa))<0.0001,"Continuous/resumed pressure equivalence "+id)
		_check(absf(float(actual.temperature_k)-float(expected.compartments[id].temperature_k))<0.000001,"Continuous/resumed thermal equivalence "+id)
	_check(Values.equivalent(expedition.gameplay.snapshot().inventory,clone.gameplay.snapshot().inventory),"Resources survive JSON replay without duplication")
	_check(Values.equivalent(expedition.gameplay.snapshot().knowledge,clone.gameplay.snapshot().knowledge),"Operational knowledge survives JSON replay")
	_ok(expedition.load_from(path),"Reload atomic on-disk save")
	_check(absf(expedition.elapsed_s-before_elapsed)<0.000001 and absf(expedition.pending_s-before_pending)<0.000001,"Disk reload restores completed and pending time independently")
	_check(expedition.gameplay.snapshot().safe_compartments.has(expedition.world.roles.refuge),"Constructed refuge survives disk reload")
	var invalid: Dictionary = expedition.snapshot()
	invalid.player_entity.pose_m.position_xyz[0]=NAN
	var stable: Dictionary = expedition.snapshot()
	_check(not expedition.restore(invalid).ok,"Nonfinite player pose rejected before mutating live state")
	_check(Values.equivalent(stable,expedition.snapshot()),"Failed restore leaves the live expedition unchanged")
	invalid=expedition.snapshot()
	invalid.gameplay.time_s+=1.0
	_check(not expedition.restore(invalid).ok,"Contradictory completed simulation clocks rejected")
	invalid=expedition.snapshot()
	invalid.player_entity.physics_domain="2d"
	_check(not expedition.restore(invalid).ok,"Laboratory refuses to steal externally owned physics entities")
	invalid=expedition.snapshot()
	invalid.integration.pending_s=[]
	_check(not expedition.restore(invalid).ok,"Hostile queued-time type rejected without engine exception")
	for suffix in ["",".previous",".pending",".previous.pending"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(path+suffix)

func _ui() -> void:
	var packed: PackedScene = load("res://scenes/laboratories/habitat/habitat_lab.tscn") as PackedScene
	if not _check(packed!=null,"Playable laboratory scene loads"):
		return
	var scene: Control = packed.instantiate()
	root.add_child(scene)
	await process_frame
	_check(scene.model.ready,"Playable scene starts actual expedition model")
	_check(scene._profile.item_count==3,"Survival profiles remain accessible in the playable scene")
	_check(scene._speed.item_count==4,"Time controls are visible and accessible")
	_check(scene._actions.get_child_count()>0 and scene._exits.get_child_count()>0,"Actions and connected hatches are usable UI controls")
	scene._profile.item_selected.emit(1)
	_check(scene.model.status().difficulty=="standard","Visible difficulty control changes actual survival model")
	scene._speed.item_selected.emit(2)
	_check(scene.model.time_scale==5.0,"Visible time control changes actual scheduling rate")
	var key: InputEventKey = InputEventKey.new()
	key.pressed=true
	key.physical_keycode=KEY_TAB
	var chart_before: bool = scene.habitat_view.chart_mode
	scene._input(key)
	_check(scene.habitat_view.chart_mode!=chart_before,"Tab switches the actual district chart while controls can hold focus")
	key.physical_keycode=KEY_J
	scene._input(key)
	_check(scene._tabs.current_tab==2,"Journal hotkey reveals recorded operational knowledge")
	key.physical_keycode=KEY_ESCAPE
	var paused_before: bool = scene.model.paused
	scene._input(key)
	_check(scene.model.paused!=paused_before,"Pause hotkey controls the simulation authority")
	scene.queue_free()
	await process_frame

func _capture_campaign(expedition: RefCounted) -> void:
	var directory: String = ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--habitat-capture-dir="):
			directory=argument.trim_prefix("--habitat-capture-dir=")
	if directory.is_empty():
		return
	if not _check(DisplayServer.get_name()!="headless","Rendered campaign capture requires an actual display backend"):
		return
	DirAccess.make_dir_recursive_absolute(directory)
	var scene: Control = load("res://scenes/laboratories/habitat/habitat_lab.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var restored: Dictionary = scene.model.restore(expedition.snapshot())
	if not _ok(restored,"Rendered demonstration adopts the actual completed expedition"):
		scene.queue_free()
		return
	scene.model.paused=true
	scene._refresh()
	await process_frame
	await RenderingServer.frame_post_draw
	var result: Error = root.get_texture().get_image().save_png(directory.path_join("restored-refuge.png"))
	_check(result==OK,"Save actual restored-refuge render")
	scene.habitat_view.chart_mode=true
	scene.habitat_view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	result=root.get_texture().get_image().save_png(directory.path_join("district-chart.png"))
	_check(result==OK,"Save actual explored-district render")
	scene.queue_free()
	await process_frame

func _run() -> void:
	var expedition: RefCounted = _campaign()
	_persistence(expedition)
	await _ui()
	await _capture_campaign(expedition)
	print(JSON.stringify({"suite":"habitat_integrated_expedition","checks":checks,"failures":failures,"findings":findings,"evidence":"actual graph plus generated world plus gameplay plus filesystem; headless functionality only"}))
	quit(0 if failures.is_empty() else 1)
