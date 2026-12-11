extends SceneTree
const PHYSICS=preload("res://physics/expedition/expedition_physics.gd")
const GENERATOR=preload("res://core/world/orbital_generator.gd")
var game: Node
var checks: int=0
var failures: Array=[]
func _initialize() -> void: call_deferred("run")
func check(value: bool,label: String) -> void:
	checks+=1
	if not value: failures.append(label); push_error(label)
func ticks(n: int) -> void:
	for i in range(n):
		await physics_frame
		await process_frame
func run() -> void:
	game=PHYSICS.new()
	game.configure(GENERATOR.generate(31003),{"inventory_mass_kg":3.3})
	root.add_child(game)
	await ticks(10)
	var saved: Dictionary=game.capture_state()
	check(not saved.is_empty(),"pureJSON physical save")
	var validated: Dictionary=game.validate_state(saved,game.world)
	check(bool(validated.ok),"seated physical state validates: "+str(validated))
	var corrupt: Dictionary=saved.duplicate(true)
	corrupt.inventory_mass_kg=10.0
	check(not game.validate_state(corrupt,game.world).ok,"mass ledger corruption refused")
	corrupt=saved.duplicate(true)
	corrupt.actor.entity_id="duplicate:avatar"
	check(not game.validate_state(corrupt,game.world).ok,"foreign actor identity refused")
	var old_actor: Node=game.actor
	var result: Dictionary=game.restore_state(saved,game.world)
	check(bool(result.ok),"restore seated actor and spacecraft: "+str(result))
	await ticks(4)
	check(not is_instance_valid(old_actor),"replaced old actor retired")
	check(game.actor.generation>int(saved.actor.generation),"load generation fences previous commands")
	check(game.ship.occupant_id==game.PLAYER and game.actor.freeze,"saved occupancy remains exclusive")
	check(absf(game.ship.mass-2503.3)<0.02,"saved crew mass includes single inventory")
	check(game.ship.docked,"saved berth recreates physical joint")
	check(game.coordinator.active_authorities(game.PLAYER)==1,"one authority after load")
	check(game.toggle_dock().accepted,"restored dock releases")
	var flight_start: Vector3=game.ship.position
	game.inject_input({"translation":Vector3(0,0,-1),"rotation":Vector3.ZERO})
	await ticks(90)
	check(game.ship.position.distance_to(flight_start)>0.25,"restored live ship responds to physical thrust")
	game.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO,"brake":true})
	for i in range(240):
		await ticks(1)
		if game.ship.linear_velocity.length()<0.5: break
	var departure: Dictionary=game.exit_ship()
	check(bool(departure.accepted),"leave restored spacecraft: "+str(departure))
	await ticks(4)
	var tick: int=Engine.get_physics_frames()
	var request: Dictionary={"schema_version":1,"event_type":"inventory_mass_update_request","entity_id":game.PLAYER,"generation":0,"sequence":0,"tick":tick,"payload":{"inventory_mass_kg":3.3,"previous_inventory_mass_kg":3.3,"expected_physics_generation":game.actor.generation}}
	var context: Dictionary={"transaction_id":"test:inventory:1","tick":tick,"expected_actor_generation":game.actor.generation}
	var batch: Dictionary=game.apply_habitat_transaction([request],context)
	check(bool(batch.ok),"confirmed inventory transaction: "+str(batch))
	check(not game.apply_habitat_transaction([request],context).ok,"duplicate transaction refused")
	context.transaction_id="test:inventory:2"
	check(not game.apply_habitat_transaction([request],context).ok,"duplicate request sequence refused")
	request.sequence=1
	request.payload.expected_physics_generation=-1
	check(not game.apply_habitat_transaction([request],context).ok,"retired actor generation refused")
	print("ES_EXPEDITION_PHYSICAL_STATE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),"tick":Engine.get_physics_frames(),"hardware_acceptance":false}))
	quit(0 if failures.is_empty() else 1)
