extends SceneTree
## Every integrated new-game vessel completes actual thrust-driven approach.
const PHYSICS=preload("res://physics/expedition/expedition_physics.gd")
const GENERATOR=preload("res://core/world/orbital_generator.gd")
var checks: int=0
var failures: Array=[]
var rows: Array=[]
var game: Node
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
	for id: String in PHYSICS.VESSELS:
		if not OS.get_cmdline_user_args().is_empty() and id not in OS.get_cmdline_user_args(): continue
		print("ES_EXPEDITION_VESSEL_PROGRESS ",id)
		game=PHYSICS.new()
		check(bool(game.configure(GENERATOR.generate(31003),{"vessel_id":id,"inventory_mass_kg":3.3}).ok),id+" selected through newgame configuration")
		root.add_child(game)
		print("ES_EXPEDITION_VESSEL_PHASE ",id," initialized")
		await ticks(8)
		print("ES_EXPEDITION_VESSEL_PHASE ",id," departure settled")
		check(game.initialized and game.ship.model.definition.vessel_id==id,id+" actual selected physical body")
		check(game.ship.occupant_id==game.PLAYER and game.actor.freeze,id+" actual exclusive crew boarding")
		check(game.ship.docked,id+" initial physical berth")
		var original_ship: Node=game.ship
		var before_mass: float=game.ship.mass
		var request: Dictionary={"request_id":"test:occupied:"+id,"entity_id":game.SHIP_ID,"expected_generation":game.ship.generation,
			"source_domain":"3d","destination_domain":"2d","target_sector_id":game.INTERIOR,"requested_tick":Engine.get_physics_frames()+1,"capture_policy":"reject"}
		game.coordinator.request_transfer(request)
		await ticks(3)
		print("ES_EXPEDITION_VESSEL_PHASE ",id," forbidden transfer completed")
		var receipts: Array=game.coordinator.receipts()
		check(not receipts.is_empty() and not bool(receipts[-1].accepted),id+" occupied/docked transfer rejected")
		check(game.ship==original_ship and is_instance_valid(original_ship) and game.ship.occupant_id==game.PLAYER and absf(game.ship.mass-before_mass)<0.00001,id+" failed transfer retains owner and crew mass")
		check(bool(game.toggle_dock().get("accepted",false)),id+" releases real berth")
		game.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO})
		game.set_guidance(true)
		var start: int=Engine.get_physics_frames()
		while not game.ship.docked and Engine.get_physics_frames()-start<2400:
			await ticks(1)
			if (Engine.get_physics_frames()-start)%300==0:
				print("ES_EXPEDITION_VESSEL_FLIGHT ",id," ",Engine.get_physics_frames()-start," ",game.ship.position," ",game.ship.linear_velocity)
		var docked: bool=game.ship.docked and game.ship.position.z<-25
		check(docked,id+" actual station approach and dock")
		if docked:
			await ticks(20)
			check(game.spacecraft_runtime_snapshot().thrusters.actuations.is_empty(),id+" actual zero actuation while secured")
			check(bool(game.exit_ship().get("accepted",false)),id+" actual clear EVA departure")
		var row: Dictionary={"vessel_id":id,"travel_m":game.ship.position.length(),"ticks":Engine.get_physics_frames()-start,"docked":docked,
			"mass_kg":game.ship.mass,"energy_j":game.ship.model.energy_j,"single_actor_authority":game.coordinator.active_authorities(game.PLAYER)==1}
		rows.append(row)
		print("ES_EXPEDITION_VESSEL_RESULT ",JSON.stringify(row))
		game.free()
		await ticks(3)
	print("ES_EXPEDITION_PHYSICAL_VESSELS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"vessels":rows,
		"backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),"hardware_acceptance":false}))
	quit(0 if failures.is_empty() else 1)
