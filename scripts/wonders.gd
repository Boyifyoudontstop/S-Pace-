extends Node3D
## Moments of wonder: a comet hanging in the sky beside the route, and occasional shooting stars.
## Lives under the floating-origin World so positions shift with everything else.

var game: Node
var comet: Node3D
var _stars: Array = []
var _mats: Array = []
var _next := 3.0
var _t := 0.0

func build(g: Node) -> void:
	game = g
	_build_comet()
	for i in 5:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(10.0, 10.0, 1.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1, 1, 1, 0)
		bm.material = m
		mi.mesh = bm
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 5000.0
		add_child(mi)
		_stars.append({"n": mi, "m": m, "life": 0.0, "vel": Vector3.ZERO, "len": 1.0})

func _build_comet() -> void:
	comet = Node3D.new()
	comet.name = "Comet"
	comet.position = Vector3(-110000, 150000, -330000)
	add_child(comet)
	var away: Vector3 = -game.sun_dir()
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1100.0
	sm.height = 2200.0
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.albedo_color = Color(1.0, 0.98, 0.9)
	hm.emission_enabled = true
	hm.emission = Color(1.0, 0.97, 0.88)
	hm.emission_energy_multiplier = 3.0
	sm.material = hm
	head.mesh = sm
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	comet.add_child(head)
	var coma := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 5200.0
	cs.height = 10400.0
	var cmat := ShaderMaterial.new()
	cmat.shader = load("res://shaders/comet_tail.gdshader")
	cmat.set_shader_parameter("tint", Color(0.6, 0.95, 1.0))
	cmat.set_shader_parameter("strength", 1.6)
	cmat.set_shader_parameter("coma", 1.0)
	_mats.append(cmat)
	cs.material = cmat
	coma.mesh = cs
	coma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	comet.add_child(coma)
	# two tails: straight blue ion tail, slightly curved golden dust tail
	for spec in [[Color(0.45, 0.8, 1.0), 170000.0, 9000.0, 0.0, 1.3], [Color(1.0, 0.82, 0.5), 120000.0, 15000.0, 0.16, 1.0]]:
		var tail := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 900.0
		cyl.bottom_radius = spec[2]
		cyl.height = spec[1]
		cyl.radial_segments = 24
		var tm := ShaderMaterial.new()
		tm.shader = load("res://shaders/comet_tail.gdshader")
		tm.set_shader_parameter("tint", spec[0])
		tm.set_shader_parameter("strength", spec[4])
		tm.set_shader_parameter("height", spec[1])
		_mats.append(tm)
		cyl.material = tm
		tail.mesh = cyl
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dir: Vector3 = away.rotated(Vector3.UP, spec[3])
		var yy := -dir
		var xx := yy.cross(Vector3.UP if absf(yy.y) < 0.95 else Vector3.RIGHT).normalized()
		tail.basis = Basis(xx, yy, xx.cross(yy))
		tail.position = dir * (spec[1] * 0.5)
		comet.add_child(tail)

func _process(delta: float) -> void:
	if game == null or game.ship == null:
		return
	_t += delta
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("vis", 1.0 - game.atmosphere)
	comet.visible = game.atmosphere < 0.9
	var space: float = smoothstep(4000.0, 12000.0, game.altitude)
	var sp: Vector3 = game.ship.global_position
	if space > 0.5 and _t >= _next:
		_t = 0.0
		_next = randf_range(3.5, 9.0)
		_spawn(sp)
	for s in _stars:
		if s["life"] > 0.0:
			s["life"] -= delta
			var n: MeshInstance3D = s["n"]
			n.position += s["vel"] * delta
			var f: float = clampf(s["life"] / 0.8, 0.0, 1.0)
			(s["m"] as StandardMaterial3D).albedo_color.a = sin(f * PI) * 0.95
			if s["life"] <= 0.0:
				n.visible = false

func _spawn(sp: Vector3) -> void:
	for s in _stars:
		if s["life"] <= 0.0:
			var dir := Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)).normalized()
			var n: MeshInstance3D = s["n"]
			var p := sp + dir * 7000.0
			var tang := dir.cross(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))).normalized()
			var v: Vector3 = tang * randf_range(4000.0, 7000.0)
			n.position = p
			n.look_at(p + v, dir if absf(dir.dot(v.normalized())) < 0.9 else Vector3.UP)
			n.scale = Vector3(1, 1, randf_range(60.0, 110.0))
			s["vel"] = v
			s["life"] = 0.8
			n.visible = true
			return
