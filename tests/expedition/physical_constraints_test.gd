extends SceneTree
## Declared initial EVA fixture; actual equipment constraints and save rollback.
const PHYSICS=preload("res://physics/expedition/expedition_physics.gd")
const GENERATOR=preload("res://core/world/orbital_generator.gd")
var game: Node
var checks: int=0
var failures: Array=[]
func _initialize() -> void: call_deferred("run")
func check(value: bool,label: String) -> bool:
	checks+=1
	if not value: failures.append(label); push_error(label)
	return value
func ticks(n: int) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func run() -> void:
	game=PHYSICS.new()
	game.configure(GENERATOR.generate(31003),{"start_aboard":false})
	root.add_child(game)
	await ticks(8)
	var initial: Dictionary=game.capture_state()
	initial.actor.pose_m.position_xyz=[4,0,-29.0]
	check(bool(game.restore_state(initial,game.world).ok),"declared EVA initial fixture")
	await ticks(4)
	check(bool(game.toggle_tether().accepted),"actual finite-length tether attaches")
	check(bool(game.toggle_grab().accepted),"actual compliant grip attaches to physical cargo")
	game.actor.session.tether.spool_work_j=17.0 # Explicit pre-existing winch work fixture.
	var saved: Dictionary=game.capture_state()
	check(saved.tether.active and saved.grip.active,"both active constraints captured")
	check(bool(game.validate_state(saved,game.world).ok),"active-constraint state validates")
	var body: Node=game.actor
	var result: Dictionary=game.restore_state(saved,game.world)
	check(bool(result.ok),"active-constraint physical restore: "+str(result))
	check(not is_instance_valid(body),"old constrained body retired once")
	check(game.actor.session.tether.active and game.actor.session.tether.anchor_id=="anchor:salvage","same tether anchor restored")
	check(absf(game.actor.session.tether.spool_work_j-17)<0.00001,"winch work retained")
	check(game.actor.grip_state().active and game.actor.grip_state().entity_id=="cargo:survey_core","same physical cargo grip restored")
	check(game.coordinator.active_authorities(game.PLAYER)==1,"one actor owner after constrained restore")
	var good: Dictionary=game.capture_state()
	var old_actor: Node=game.actor
	var old_ship: Node=game.ship
	var bad: Dictionary=good.duplicate(true)
	bad.tether.anchor_id="retired:anchor"
	check(not bool(game.restore_state(bad,game.world).ok),"missing tether anchor fails before commit")
	check(game.actor==old_actor and game.ship==old_ship and game.actor.session.tether.active and game.actor.grip_state().active,"failed tether restore leaves live owners and constraints untouched")
	bad=good.duplicate(true)
	bad.cargo_3d.pose_m.position_xyz=[400,0,-29]
	check(not bool(game.restore_state(bad,game.world).ok),"out-of-bound saved grip rejected")
	check(game.actor==old_actor and game.actor.grip_state().active,"failed grip restore preserves actual grip")
	bad=good.duplicate(true)
	bad.ship.pose_m.position_xyz=[0,0,-40]
	check(not bool(game.restore_state(bad,game.world).ok),"saved berth outside dock admission rejected")
	check(game.ship==old_ship and game.ship.docked and game.actor==old_actor,"failed berth restore preserves existing native dock")
	var pending: Dictionary={"request_id":"constraint:pending","entity_id":game.PLAYER,"expected_generation":game.actor.generation,
		"source_domain":"3d","destination_domain":"2d","target_sector_id":game.INTERIOR,"requested_tick":Engine.get_physics_frames()+1,"capture_policy":"reject"}
	check(bool(game.coordinator.request_transfer(pending).accepted),"constrained transfer intention queued for admission")
	check(not bool(game.validate_state(game.capture_state(),game.world).ok),"save refuses an interrupted ownership transaction")
	await ticks(3)
	var receipts: Array=game.coordinator.receipts()
	check(not receipts.is_empty() and not bool(receipts[-1].accepted),"active tether/grip transfer refused at physical admission")
	check(game.actor==old_actor and game.actor.session.tether.active and game.actor.grip_state().active,"failed dimensional transfer retains owner and equipment")
	print("ES_EXPEDITION_PHYSICAL_CONSTRAINT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence_class":"declared_initial_state_native_constraint_and_recovery_fixture","backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class()}))
	quit(0 if failures.is_empty() else 1)
