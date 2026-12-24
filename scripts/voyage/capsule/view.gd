extends Node3D
## All the capsules in the region. `me` is the crew member at this computer; their capsule is world.capsule.
const SHIP = preload("res://scripts/voyage/capsule/ship.gd")
const SH = preload("res://scripts/voyage/capsule/shape.gd")
var world: Node3D
var ships := {}        ## crew id -> ship
var me := "1"

func setup(world_: Node3D) -> void:
	world = world_
	Voyage.event.connect(_on_event)
	Voyage.state_loaded.connect(_on_loaded)
	_add(me)
	world.capsule = ships[me]

## Co-op calls this once it knows which crew member sits at this computer.
func set_me(id: String) -> void:
	if id == me:
		return
	for s in ships.values():
		s.queue_free()
		remove_child(s)
	ships.clear()
	me = id
	_add(me)
	world.capsule = ships[me]
	_on_loaded()

func _add(id: String) -> void:
	var s := SHIP.new()
	s.name = "Ship" + id
	add_child(s)
	var order: Array = Voyage.s.get("crew", {}).keys()
	s.setup(world, id, maxi(0, order.find(id)) + 1, id == me)
	ships[id] = s

func _match() -> void:
	var want: Dictionary = Voyage.s.get("sys", {}).get("capsule", {}).get("ships", {})
	for id in want:
		if not ships.has(id):
			_add(id)
			ships[id].place()
	for id in ships.keys():
		if id != me and not want.has(id):
			ships[id].queue_free()
			ships.erase(id)

func _on_loaded() -> void:
	_match()
	for s in ships.values():
		s.place()

func load_region(_def: Dictionary, _seed: int) -> void:
	_on_loaded()

func update(delta: float) -> void:
	_match()
	for s in ships.values():
		s.refresh(delta)

func pressurised(pos: Vector3) -> bool:
	for s in ships.values():
		if s.pressurised(pos):
			return true
	return false

## How warm the cabin round this place is on the dial (50 is right), or -1000 if it is in no capsule.
func cabin_warmth(pos: Vector3) -> float:
	for s in ships.values():
		if s.holds(pos):
			return s.cabin_warmth(pos)
	return -1000.0

func _on_event(e: Dictionary) -> void:
	var s: Node3D = ships.get(str(e.get("ship", "")))
	if s == null:
		return
	match str(e["type"]):
		"capsule_hatch":
			var p := int(e["port"])
			var at: Vector3 = SHIP.port_local(p).origin
			s.play("door", at, -4.0)
			var rush := float(e["rush"])
			if e["open"] and rush > 0.05:
				s.play("hiss", at, linear_to_db(rush) + 2.0)
				_puff(s, p, rush)
				var pl: Variant = world.player
				if is_instance_valid(pl) and s.holds(pl.global_position) and pl.get("aboard") != true and pl.has_method("push"):
					pl.push((s.to_global(at) - pl.global_position).normalized() * 1.6 * rush)
				world.noise(s.to_global(at), 0.8 * rush, "air")
		"capsule_undock":
			s.cast_off(int(e["port"]))
			s.play("clunk", SHIP.port_local(int(e["port"])).origin, 0.0)
		"capsule_fit", "capsule_patch":
			s.play("clunk", Vector3.ZERO, -2.0)
		"capsule_fault":
			s.play("spark", Vector3.ZERO, 0.0)

## The cabin's air going out as a cloud of ice crystals.
func _puff(s: Node3D, port: int, rush: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 2.6
	p.one_shot = true
	p.explosiveness = 0.75
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.FORWARD
	m.spread = 16.0
	m.gravity = Vector3.ZERO
	m.initial_velocity_min = 2.0 * rush
	m.initial_velocity_max = 6.0 * rush
	m.scale_min = 0.4
	m.scale_max = 1.6
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.45
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.022, 0.022)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.85, 0.94, 1.0, 0.7)
	mat.albedo_texture = _speck()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.5, 0.6)
	mat.emission_energy_multiplier = 0.25
	q.material = mat
	p.draw_pass_1 = q
	p.transform = SHIP.port_local(port)
	p.finished.connect(p.queue_free)
	s.add_child(p)
	p.emitting = true

static var _dot: GradientTexture2D
static func _speck() -> Texture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.width = 32
		_dot.height = 32
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.gradient = Gradient.new()
		_dot.gradient.set_color(0, Color.WHITE)
		_dot.gradient.set_color(1, Color(1, 1, 1, 0))
	return _dot
