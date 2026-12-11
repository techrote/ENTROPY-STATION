extends RefCounted
## Called by the actual exported main scene, without script/path overrides.
static func run(lab: Node) -> void:
    var tree: SceneTree = lab.get_tree()
    for i in range(16):
        await tree.physics_frame
        await tree.process_frame
    var requested_support: bool = OS.get_cmdline_user_args().has("--es-reciprocal-support")
    var active_support: bool = is_instance_valid(lab.actor) and bool(lab.actor.reciprocal_dynamic_support)
    var result := {"suite":"export","checks":7,"failures":0,
        "reciprocal_support_requested":requested_support,"reciprocal_support_active":active_support,
        "backend_2d":PhysicsServer2D.get_class(),"backend_3d":PhysicsServer3D.get_class(),
        "rapier_version_2d":str(PhysicsServer2D.call("get_version")) if PhysicsServer2D.has_method("get_version") else "MISSING",
        "rapier_version_3d":str(PhysicsServer3D.call("get_version")) if PhysicsServer3D.has_method("get_version") else "MISSING",
        "engine":Engine.get_version_info().string,"is_exported":not OS.has_feature("editor"),
        "scene_initialized":lab.initialized,"actor_authorities":lab.coordinator.active_authorities(lab.PLAYER),
        "physical_dock":lab.ship.docked,"source_scene":"res://scenes/laboratories/physical/expedition.tscn"}
    for condition in [result.backend_2d=="RapierPhysicsServer2D",result.backend_3d=="RapierPhysicsServer3D",
        result.is_exported,result.scene_initialized,result.actor_authorities==1,result.physical_dock,
        result.reciprocal_support_requested==result.reciprocal_support_active]:
        if not condition: result.failures+=1
    print("ES_EXPORTED_RESULT ",JSON.stringify(result))
    tree.quit(0 if result.failures==0 else 1)
