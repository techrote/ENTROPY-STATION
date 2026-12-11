extends Node
## Original procedural sound, observing completed state only. No audio fixtures
## can move bodies, energize machinery, consume oxygen, or advance game clocks.
const SAMPLE_RATE: int = 16000
var volume: float = 0.35
var targets: Dictionary = {"machinery": 0.0, "thrust": 0.0, "suit": 0.0, "warning": 0.0}
var levels: Dictionary = {"machinery": 0.0, "thrust": 0.0, "suit": 0.0, "warning": 0.0}
var players: Dictionary = {}
var completed_time: float = 0.0

func _ready() -> void:
	# Headless scientific runs still inspect the computed targets without opening
	# an audio device. Ordinary gameplay uses four small immutable PCM loops.
	if DisplayServer.get_name() == "headless": return
	for name: String in targets:
		var player := AudioStreamPlayer.new()
		player.stream = _loop(name)
		player.volume_db = -96.0
		add_child(player)
		players[name] = player
		player.play()

func submit_state(physical: Dictionary, habitat: Dictionary) -> void:
	var location: Dictionary = physical.get("location", {})
	var status: Dictionary = habitat.get("status", {})
	var survival: Dictionary = status.get("survival", {})
	var compartment: String = str(habitat.get("current_sector_id", ""))
	var power: float = 0.0
	if bool(location.get("is_interior", false)):
		for machine: Dictionary in habitat.get("simulation", {}).get("machines", {}).values():
			if str(machine.get("compartment_id", "")) != compartment: continue
			power = maxf(power, clampf(float(machine.get("power_fraction", 0.0)), 0.0, 1.0))
			if float(machine.get("generation_w", 0.0)) > 0.0:
				power = maxf(power, clampf(float(machine.get("output_w", 0.0)) / float(machine.generation_w), 0.0, 1.0))
	var pressure: float = maxf(0.0, float(status.get("environment", {}).get("pressure_pa", 0.0)))
	# Atmospheric machinery is silent through vacuum. Ship vibration is heard
	# only through the occupied hull, not as airborne sound during exterior EVA.
	targets.machinery = power * clampf(pressure / 60000.0, 0.0, 1.0) * 0.42
	var thrust: float = 0.0
	if bool(location.get("aboard", false)):
		for actuation: Dictionary in physical.get("ship", {}).get("thrusters", {}).get("actuations", []):
			var force: Vector3 = actuation.get("force_n", Vector3.ZERO)
			thrust += force.length()
	targets.thrust = clampf(thrust / 22000.0, 0.0, 1.0) * 0.62
	targets.suit = 0.06 if float(survival.get("battery_j", 0.0)) > 0.0 and float(survival.get("oxygen_mol", 0.0)) > 0.0 else 0.0
	completed_time = float(status.get("time_s", habitat.get("elapsed_s", 0.0)))
	var unsafe: bool = float(survival.get("oxygen_mol", 8.0)) < 1.2 or float(survival.get("health", 100.0)) < 25.0
	targets.warning = 0.18 if unsafe and fmod(completed_time, 2.0) < 0.22 else 0.0

func _process(delta: float) -> void:
	for name: String in targets:
		levels[name] = lerpf(float(levels[name]), float(targets[name]), 1.0 - exp(-delta * 9.0))
		if players.has(name): players[name].volume_db = linear_to_db(maxf(0.00001, float(levels[name]) * volume))

func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)

func snapshot() -> Dictionary:
	return {"volume": volume, "targets": targets.duplicate(), "completed_time_s": completed_time,
		"physical_authority": false, "procedural_source": "original_es004_pcm", "spatial_vacuum_audio": false}

static func _loop(kind: String) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(SAMPLE_RATE * 2)
	var noise_state: int = 1709
	var filtered: float = 0.0
	for i in range(SAMPLE_RATE):
		var t: float = float(i) / float(SAMPLE_RATE)
		noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
		var noise: float = float(noise_state) / 1073741824.0 - 1.0
		filtered = lerpf(filtered, noise, 0.04)
		var sample: float = 0.0
		match kind:
			"machinery": sample = sin(TAU * 55.0 * t) * 0.40 + sin(TAU * 110.0 * t) * 0.16 + sin(TAU * 165.0 * t) * 0.06
			"thrust": sample = filtered * 2.0 + sin(TAU * 80.0 * t) * 0.12
			"suit": sample = filtered * 1.5
			"warning": sample = sin(TAU * 660.0 * t) * 0.35 + sin(TAU * 880.0 * t) * 0.12
		data.encode_s16(i * 2, int(clampf(sample, -0.95, 0.95) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = SAMPLE_RATE
	stream.data = data
	return stream
