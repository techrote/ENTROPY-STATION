extends Node2D
## Bounded, ephemeral presentation particles. No gameplay RNG, bodies or receipts.
const LIMITS := {"high":144,"medium":80,"low":28}
const SMALL_LIMITS := {"high":36,"medium":20,"low":8}
var quality := "high"
var small_pool := false
var _particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _emitted: Dictionary = {}
var _peak := 0

func _init() -> void:
	_rng.seed = 0xE7007

func set_quality(value: String) -> void:
	quality = value if LIMITS.has(value) else "high"
	while _particles.size()>_capacity():_particles.pop_back()

func _capacity() -> int:
	return int(SMALL_LIMITS[quality] if small_pool else LIMITS[quality])

func emission_scale() -> float:
	return 0.25 if quality=="low" else (0.55 if quality=="medium" else 1.0)

func clear_ephemeral() -> void:
	_particles.clear()
	queue_redraw()

func emit_particles(kind: String, origin: Vector2, direction: Vector2, strength: float, count: int, inherited_velocity: Vector2=Vector2.ZERO, spatial_scale: float=1.0) -> void:
	if strength<=0.0 or count<=0:return
	for _index in mini(count,maxi(0,_capacity()-_particles.size())):
		var speed := _rng.randf_range(35,95)
		var lifetime := _rng.randf_range(0.65,1.25)
		var radius := _rng.randf_range(2.5,5.0)
		var tint := Color(0.64,0.79,0.8,0.14)
		var spread := 0.32
		var growth := 1.4
		var drag := 1.6
		match kind:
			"spark":
				speed=_rng.randf_range(75,235);lifetime=_rng.randf_range(0.14,0.5);radius=_rng.randf_range(1.0,2.0);tint=Color(1.0,0.66,0.27,0.85);spread=1.15;growth=0.0;drag=0.7
			"plasma":
				speed=_rng.randf_range(15,50);lifetime=_rng.randf_range(0.14,0.32);radius=_rng.randf_range(1.5,3.6);tint=Color(0.23,0.88,1.0,0.65);spread=0.45;growth=0.7;drag=0.4
			"smoke":
				speed=_rng.randf_range(12,26);lifetime=_rng.randf_range(1.1,2.0);radius=_rng.randf_range(4,9);tint=Color(0.16,0.2,0.21,0.22);spread=0.7;growth=2.1;drag=0.8
			"thrust":
				speed=_rng.randf_range(70,150);lifetime=_rng.randf_range(0.12,0.32);radius=_rng.randf_range(2,5);tint=Color(0.32,0.76,1.0,0.4);spread=0.16;growth=0.8;drag=1.8
		var axis := direction.normalized().rotated(_rng.randf_range(-spread,spread))
		_particles.append({"kind":kind,"position":origin,"velocity":axis*speed*maxf(0.25,strength)*spatial_scale+inherited_velocity,"age":0.0,"life":lifetime,"radius":radius*spatial_scale,"colour":tint,"growth":growth,"drag":drag})
		_emitted[kind]=int(_emitted.get(kind,0))+1
	_peak=maxi(_peak,_particles.size())
	queue_redraw()

func diagnostics() -> Dictionary:
	return {"active":_particles.size(),"capacity":_capacity(),"peak":_peak,"emitted":_emitted.duplicate(),"quality":quality,"rng_scope":"private RandomNumberGenerator; no global random calls","authority":"ephemeral presentation only"}

func _process(delta: float) -> void:
	for index in range(_particles.size()-1,-1,-1):
		var particle: Dictionary = _particles[index]
		particle.age=float(particle.age)+delta
		if float(particle.age)>=float(particle.life):
			_particles.remove_at(index);continue
		particle.position+=particle.velocity*delta
		particle.velocity*=exp(-float(particle.drag)*delta)
	queue_redraw()

func _draw() -> void:
	for particle in _particles:
		var fraction := float(particle.age)/float(particle.life)
		var colour: Color = particle.colour
		colour.a*=pow(1.0-fraction,1.5)
		var point: Vector2 = particle.position
		var radius: float = float(particle.radius)*(1.0+fraction*float(particle.growth))
		if String(particle.kind)=="spark":
			draw_line(point,point-Vector2(particle.velocity)*0.025,colour,maxf(1.0,radius),true)
		else:
			draw_circle(point,radius,Color(colour,colour.a*0.35),true,-1.0,true)
			draw_circle(point,radius*0.5,colour,true,-1.0,true)
