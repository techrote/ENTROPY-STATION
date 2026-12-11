extends SceneTree
## Declared initial-state fixture for cross-authority atomic mass/assembly checks.
## This is not the flight/walk expedition witness (physical_route_test.gd).
const PHYSICS=preload("res://physics/expedition/expedition_physics.gd")
const GENERATOR=preload("res://core/world/orbital_generator.gd")
const ACTOR2=preload("res://gameplay/actors/astronaut_2d.gd")
const CONSTRUCTION=preload("res://gameplay/construction/habitat_construction.gd")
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
func envelope(kind: String,id: String,sequence: int,payload: Dictionary) -> Dictionary:
	payload["expected_physics_generation"]=game.actor.generation
	return {"schema_version":1,"event_type":kind,"entity_id":id,"generation":0,"sequence":sequence,"tick":Engine.get_physics_frames(),"payload":payload}
func context(id: String) -> Dictionary:
	return {"transaction_id":id,"tick":Engine.get_physics_frames(),"expected_actor_generation":game.actor.generation}
func run() -> void:
	game=PHYSICS.new()
	game.configure(GENERATOR.generate(31003),{"start_aboard":false,"inventory_mass_kg":3.3})
	root.add_child(game)
	await ticks(8)
	var saved: Dictionary=game.capture_state()
	var room: Dictionary=game.interior_layout.rooms_by_id[game.world.roles.workshop]
	var initial=ACTOR2.new()
	initial.configure(game.PLAYER,Vector3(float(room.origin_m[0])+6.8,1.2,0))
	initial.sector_id=game.INTERIOR
	initial.inertia*=1.033
	initial.mass=103.3
	saved.actor=initial.snapshot()
	initial.free()
	saved.location.sector_id=game.world.roles.workshop
	saved.location.is_interior=true
	saved.location.physics_domain="2d"
	var fixture: Dictionary=game.restore_state(saved,game.world)
	if not check(bool(fixture.ok),"declared workshop initial fixture installs: "+str(fixture)):
		finish(); return
	await ticks(6)
	check(bool(game.toggle_grab().get("accepted",false)),"ordinary grip command reaches live resource container")
	check(game.actor.grip_state().get("entity_id")=="anchorage:workshop_salvage","nearest physical cache selected instead of remote lab crate")
	var before_source: float=game.source_bodies["anchorage:workshop_salvage"].mass
	var mass: Dictionary=envelope("inventory_mass_update_request",game.PLAYER,1,{"previous_inventory_mass_kg":3.3,"inventory_mass_kg":7.1,"action_id":"salvage","source_entity_id":"anchorage:workshop_salvage"})
	var got: Dictionary=game.apply_habitat_transaction([mass],context("transaction:pickup"))
	check(bool(got.ok),"pickup accepted only in physical reach: "+str(got))
	check(absf(game.actor.mass-107.1)<0.00001,"inventory mass installed on actual suit")
	check(absf(game.source_bodies["anchorage:workshop_salvage"].mass-1.0)<0.00001,"source contents mass removed from real container")
	check(absf(before_source+103.3-game.actor.mass-game.source_bodies["anchorage:workshop_salvage"].mass)<0.00001,"pickup total mass conserved")
	check(game.actor.grip_state().get("active",false),"contents recovery retains physical grip on emptied container")
	var native_before: PhysicsDirectBodyState2D=PhysicsServer2D.body_get_direct_state(game.actor.get_rid())
	var velocity_before: Vector2=native_before.linear_velocity
	var impulse:=Vector2(game.actor.mass*0.25*64.0,0)
	PhysicsServer2D.body_apply_central_impulse(game.actor.get_rid(),impulse)
	var native_after: PhysicsDirectBodyState2D=PhysicsServer2D.body_get_direct_state(game.actor.get_rid())
	var measured: float=(native_after.linear_velocity.x-velocity_before.x)/64.0
	check(absf(measured-0.25)<0.00001,"same-tick native inventory mass impulse response: "+str(measured))
	PhysicsServer2D.body_apply_central_impulse(game.actor.get_rid(),-impulse)
	var held_save: Dictionary=game.capture_state()
	check(bool(game.restore_state(held_save,game.world).ok),"gripped finite-resource container survives physical save replacement")
	check(game.actor.grip_state().get("entity_id")=="anchorage:workshop_salvage" and game.source_contents["anchorage:workshop_salvage"].is_empty(),"restored source retains one grip and empty contents")
	check(bool(game.toggle_grab().get("accepted",false)) and not game.actor.grip_state().get("active",false),"ordinary grip command releases restored physical cache")
	var builder=CONSTRUCTION.new()
	builder.setup(game.world)
	var placement: Dictionary=builder.commit_placement("storage","anchorage:workshop_slot","authorized:store")
	var build: Dictionary=envelope("construction_attachment_request",placement.entity.entity_id,2,placement.entity)
	mass=envelope("inventory_mass_update_request",game.PLAYER,3,{"previous_inventory_mass_kg":7.1,"inventory_mass_kg":5.5,"action_id":"construct"})
	got=game.apply_habitat_transaction([build,mass],context("transaction:build"))
	check(bool(got.ok),"paid physical attachment batch: "+str(got))
	check(game.placed_bodies.has(placement.entity.entity_id),"real construction body exists")
	check(game.placement_joints.has(placement.entity.entity_id),"construction has actual fixed mount joint")
	check(absf(game.actor.mass-105.5)<0.00001,"construction removed carried material mass")
	if game.placed_bodies.has(placement.entity.entity_id): check(absf(game.placed_bodies[placement.entity.entity_id].mass-1.6)<0.00001,"construction holds consumed material mass")
	var checkpoint: Dictionary=game.capture_state()
	check(bool(game.validate_state(checkpoint,game.world).ok),"constructed physical save validates")
	got=game.restore_state(checkpoint,game.world)
	check(bool(got.ok),"constructed physical save restores: "+str(got))
	check(game.coordinator.active_authorities(placement.entity.entity_id)==1,"one constructed identity after restore")
	check(game.source_claims.has("anchorage:workshop_salvage") and game.source_contents["anchorage:workshop_salvage"].is_empty(),"claimed sources stay empty after load")
	var placed_body: Node=game.placed_bodies[placement.entity.entity_id]
	var placed_joint: Node=game.placement_joints[placement.entity.entity_id].joint
	var invalid: Dictionary=game.capture_state()
	invalid.source_contents["anchorage:workshop_salvage"]={"fuse":1}
	check(not game.restore_state(invalid,game.world).ok,"restored claim cannot recreate source contents")
	check(game.placed_bodies[placement.entity.entity_id]==placed_body and game.placement_joints[placement.entity.entity_id].joint==placed_joint,"failed source restore preserves existing construction constraint")
	mass=envelope("inventory_mass_update_request",game.PLAYER,4,{"previous_inventory_mass_kg":5.5,"inventory_mass_kg":9.3,"action_id":"salvage","source_entity_id":"anchorage:workshop_salvage"})
	check(not game.apply_habitat_transaction([mass],context("transaction:duplicate-source")).ok,"source cannot be harvested twice after restore")
	finish()
func finish() -> void:
	print("ES_EXPEDITION_PHYSICAL_TRANSACTION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence_class":"declared_initial_state_native_transaction_fixture","backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class()}))
	quit(0 if failures.is_empty() else 1)
