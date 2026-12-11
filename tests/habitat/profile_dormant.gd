extends SceneTree
const Sim = preload("res://simulation/habitat/habitat_simulation.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var results: Array = []
	for count in [10, 1000, 10000]:
		var rooms: Array = []
		for index in range(count):
			rooms.append({"id": "profile:room:%d" % index, "volume_m3": 100.0, "temperature_k": 293.15, "gas_mol": {"O2": 800.0, "N2": 3200.0}})
		var sim = Sim.new()
		var result: Dictionary = sim.load_graph({"schema_version": 1, "graph_id": "profile:dormant", "compartments": rooms, "connections": []})
		if not result.ok or not sim.configure_infrastructure({}).ok:
			print(JSON.stringify(result)); quit(1); return
		sim.advance(1.0)
		var trials: Array = []
		for trial in range(3):
			var start: int = Time.get_ticks_usec()
			sim.advance(5.0)
			trials.append(float(Time.get_ticks_usec() - start) / 1000.0 / 50.0)
		results.append({"compartments": count, "links": 0, "machines": 0, "fires": 0, "steps_per_trial": 50, "ms_per_0_1s_step": trials, "mass_residual_kg": sim.balance().mass_residual_kg, "energy_residual_j": sim.balance().energy_residual_j})
	print(JSON.stringify({"scope": "model-only shared Linux executor headless; no rendered frame or owner hardware qualification", "results": results}))
	quit(0)
