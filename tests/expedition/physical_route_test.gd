extends SceneTree
const PHYSICS = preload("res://physics/expedition/expedition_physics.gd")
const GENERATOR = preload("res://core/world/orbital_generator.gd")
var checks: int=0
var failures: Array=[]
var game: Node

func _initialize() -> void:
	call_deferred("run")

func check(value: bool,label: String) -> bool:
	checks+=1
	if not value: failures.append(label); push_error(label)
	return value

func ticks(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame

func fly_to(target: Vector3,maximum: int=1800) -> bool:
	for i in range(maximum):
		var error: Vector3=target-game.actor_position_m()
		var velocity: Vector3=game.actor.linear_velocity
		if error.length()<0.18 and velocity.length()<0.35:
			game.inject_input({"move":Vector3.ZERO,"brake":true})
			return true
		var desired: Vector3=error.limit_length(1.6)
		var local: Vector3=game.actor.global_basis.transposed()*desired/float(game.actor.session.profile.eva_speed_m_s)
		game.inject_input({"move":local,"rotate":Vector3.ZERO})
		await ticks(1)
	return false

func run() -> void:
	game=PHYSICS.new()
	game.configure(GENERATOR.generate(31003))
	root.add_child(game)
	await ticks(8)
	check(game.initialized,"actual dual Rapier initialization")
	check(game.actor is RigidBody3D,"real volumetric astronaut")
	check(game.actor.entity_id=="player:explorer","one canonical gameplay identity")
	check(game.ship.occupant_id==game.PLAYER,"starts aboard through physical crew transaction")
	check(game.ship.docked,"departure uses actual constraint")
	check(game.coordinator.active_authorities(game.PLAYER)==1,"single actor authority")
	check(bool(game.toggle_dock().get("accepted",false)),"release physical berth")
	game.inject_input({"translation":Vector3.ZERO,"rotation":Vector3.ZERO})
	game.set_guidance(true)
	var tick: int=Engine.get_physics_frames()
	while not game.ship.docked and Engine.get_physics_frames()-tick<1800:
		await ticks(1)
	if not check(game.ship.docked and game.ship.global_position.z<-25,"actual flight and destination docking"):
		finish(); return
	await ticks(20)
	check(game.spacecraft_runtime_snapshot().thrusters.actuations.is_empty(),"secured vessel publishes actual zero thruster actuation")
	check(bool(game.exit_ship().get("accepted",false)),"physical EVA disembark")
	check(bool(game.toggle_tether().get("accepted",false)),"physical tether on exterior")
	game.actor.release_tether()
	if not check(await fly_to(game.EXTERIOR_HATCH),"actual EVA thrusters reach registered airlock"):
		finish(); return
	await ticks(30)
	var old: Node=game.actor
	check(bool(game.interact().get("accepted",false)),"airlock handoff queued")
	await ticks(8)
	if not check(game.actor is RigidBody2D,"actual 3D to2D ownership handoff"):
		print(game.events); finish(); return
	check(not is_instance_valid(old),"retired exterior owner")
	check(game.coordinator.active_authorities(game.PLAYER)==1,"one owner after boarding station")
	check(game.actor.generation==1,"transfer increments physical generation")
	check(game.location_snapshot().sector_id=="anchorage:dock","real body classified in habitat dock")
	print("ES_EXPEDITION_PHYSICAL_POSITION ",game.actor_position_m())
	finish()

func finish() -> void:
	print("ES_EXPEDITION_PHYSICAL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actual_tick":Engine.get_physics_frames(),"source_scene":"physics/expedition/expedition_physics.gd","backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),"hardware_acceptance":false}))
	quit(0 if failures.is_empty() else 1)
