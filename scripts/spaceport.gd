extends RefCounted
## The launch country: terraced desert ground with mesas on the horizon, a 1950s Googie spaceport
## (gantry, control saucer, needle tower, radar dish, hangars, arch, distant skyline, road).
## Everything is parented under the pad node, whose local origin is the pad centre, +Y = up.

const R := 60000.0
const SUN_H := Vector2(0.55, 0.78)
## Horizontal direction (x,z) from the rocket toward the hero camera: three-quarter lit from the sun side.
static func cam_dir() -> Vector2:
	return SUN_H.normalized().rotated(deg_to_rad(36.0))

static var _n1: FastNoiseLite
static var _n2: FastNoiseLite
static var _n3: FastNoiseLite

static func _init_noise() -> void:
	if _n1 != null:
		return
	_n1 = FastNoiseLite.new()
	_n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n1.seed = 7
	_n1.frequency = 0.00042
	_n2 = FastNoiseLite.new()
	_n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n2.seed = 21
	_n2.frequency = 0.0015
	_n3 = FastNoiseLite.new()
	_n3.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n3.seed = 5
	_n3.frequency = 0.012

static func hills(x: float, z: float) -> float:
	_init_noise()
	var r := Vector2(x, z).length()
	var m := smoothstep(1000.0, 2000.0, r) * (1.0 - smoothstep(5800.0, 7000.0, r))
	if m <= 0.0:
		return 0.0
	var n := _n1.get_noise_2d(x, z)
	var mesa := smoothstep(0.05, 0.2, n)
	var top := 0.7 + 0.3 * _n2.get_noise_2d(x * 2.0 + 90.0, z * 2.0)
	var h := mesa * (520.0 * top)
	h += 60.0 * (_n2.get_noise_2d(x, z) * 0.5 + 0.5) * smoothstep(-0.2, 0.2, -n + 0.1)
	h += 5.0 * _n3.get_noise_2d(x, z)
	# terraced mesa flanks
	return m * h

static func ground_y(x: float, z: float) -> float:
	return -(x * x + z * z) / (2.0 * R) + hills(x, z)

static func _mat(col: Color, metal := 0.0, rough := 0.6, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, seg := 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _sph(parent: Node3D, r: float, pos: Vector3, mat: Material, sc := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 32
	s.rings = 16
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	mi.scale = sc
	parent.add_child(mi)
	return mi

static func _strut(parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r0
	c.height = a.distance_to(b)
	c.radial_segments = 8
	mi.mesh = c
	mi.material_override = mat
	var y := (b - a).normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	parent.add_child(mi)
	return mi

static func _terrain_mesh() -> ArrayMesh:
	var rings := 150
	var segs := 384
	var rmax := 7000.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	for i in rings + 1:
		var rad := rmax * pow(float(i) / rings, 2.0)
		for j in segs + 1:
			var a := TAU * float(j) / segs
			var x := cos(a) * rad
			var z := sin(a) * rad
			var y := ground_y(x, z)
			if i == rings:
				y -= 4.0
			verts.append(Vector3(x, y, z))
			var e := 6.0 + rad * 0.01
			var dx := ground_y(x + e, z) - ground_y(x - e, z)
			var dz := ground_y(x, z + e) - ground_y(x, z - e)
			norms.append(Vector3(-dx, 2.0 * e, -dz).normalized())
	for i in rings:
		for j in segs:
			var a := i * (segs + 1) + j
			var b := a + 1
			var c := a + segs + 1
			var d := c + 1
			for k in [a, b, c, b, d, c]:
				st.set_normal(norms[k])
				st.add_vertex(verts[k])
	return st.commit()

static func build(pad: Node3D) -> void:
	var cream := _mat(Color(0.95, 0.9, 0.78), 0.1, 0.55)
	var red := _mat(Color(0.82, 0.1, 0.12), 0.2, 0.4)
	var teal := _mat(Color(0.14, 0.62, 0.6), 0.2, 0.4)
	var chrome := _mat(Color(0.88, 0.9, 0.93), 0.5, 0.42)
	var glass := _mat(Color(1.0, 0.82, 0.5), 0.0, 0.3, 1.4)
	var asphalt := _mat(Color(0.2, 0.2, 0.22), 0.0, 0.85)

	# ---- ground ----
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = _terrain_mesh()
	var tm := ShaderMaterial.new()
	tm.shader = load("res://shaders/terrain.gdshader")
	ground.material_override = tm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(ground)

	var cd := cam_dir()
	var V := -cd
	var Rt := Vector2(-V.y, V.x)
	var loc := func(fwd: float, right: float) -> Vector2: return V * fwd + Rt * right
	var put := func(node: Node3D, fwd: float, right: float, lift := 0.0) -> void:
		var p: Vector2 = loc.call(fwd, right)
		node.position = Vector3(p.x, ground_y(p.x, p.y) + lift, p.y)
		pad.add_child(node)

	# ---- launch pad ----
	var base := _cyl(pad, 56.0, 58.0, 2.4, Vector3.ZERO, cream, Vector3.ZERO, 64)
	base.name = "PadBase"
	_cyl(pad, 46.0, 46.0, 2.5, Vector3.ZERO, red, Vector3.ZERO, 64)
	_cyl(pad, 43.0, 43.0, 2.55, Vector3.ZERO, cream, Vector3.ZERO, 64)
	_cyl(pad, 8.0, 9.0, 2.7, Vector3.ZERO, _mat(Color(0.12, 0.12, 0.14), 0.3, 0.6), Vector3.ZERO, 32)   # flame trench cap
	for k in 16:
		var a := TAU * k / 16.0
		var rr := 26.0 if k % 2 == 0 else 16.0
		var m := _box(pad, Vector3(2.4 if k % 2 == 0 else 1.6, 0.2, rr), Vector3(cos(a) * (rr * 0.5 + 8), 1.3, sin(a) * (rr * 0.5 + 8)), red if k % 2 == 0 else teal)
		m.rotation.y = -a + PI / 2.0

	# ---- gantry (right of the rocket, arm reaching in) ----
	var tower := Node3D.new()
	var gp: Vector2 = loc.call(1.0, 24.0)
	tower.position = Vector3(gp.x, 1.2, gp.y)
	var dirt := Vector2(gp.x, gp.y).normalized()
	tower.rotation.y = atan2(-dirt.y, dirt.x)
	pad.add_child(tower)
	for sx in [-2.0, 2.0]:
		for sz in [-2.0, 2.0]:
			_box(tower, Vector3(0.7, 70, 0.7), Vector3(sx, 35, sz), cream)
	for i in 14:
		var y := 5.0 + i * 5.0
		var m2 := red if i % 2 == 0 else cream
		_box(tower, Vector3(4.6, 0.5, 0.5), Vector3(0, y, 2), m2)
		_box(tower, Vector3(4.6, 0.5, 0.5), Vector3(0, y, -2), m2)
		_box(tower, Vector3(0.5, 0.5, 4.6), Vector3(2, y, 0), m2)
		_box(tower, Vector3(0.5, 0.5, 4.6), Vector3(-2, y, 0), m2)
	_box(tower, Vector3(15, 1.0, 1.4), Vector3(-9.5, 14, 0), cream)
	_box(tower, Vector3(15, 0.3, 0.3), Vector3(-9.5, 15.2, 0.7), red)
	_sph(tower, 3.0, Vector3(0, 72, 0), red)
	_cyl(tower, 0.15, 0.15, 14.0, Vector3(0, 80, 0), chrome)
	_sph(tower, 0.6, Vector3(0, 87.5, 0), _mat(Color(1, 0.2, 0.15), 0.0, 0.3, 3.0))

	# ---- control saucer on stilts (left, midground) ----
	var saucer := Node3D.new()
	put.call(saucer, 70.0, -70.0)
	for k in 3:
		var a := TAU * k / 3.0
		_cyl(saucer, 0.7, 1.2, 22.0, Vector3(cos(a) * 5.0, 11.0, sin(a) * 5.0), chrome, Vector3(sin(a) * 0.12, 0, -cos(a) * 0.12))
	_sph(saucer, 17.0, Vector3(0, 23.0, 0), cream, Vector3(1, 0.2, 1))
	var win := MeshInstance3D.new()
	var wt := TorusMesh.new()
	wt.inner_radius = 15.2
	wt.outer_radius = 16.6
	win.mesh = wt
	win.material_override = glass
	win.position.y = 23.4
	win.scale = Vector3(1, 1.4, 1)
	saucer.add_child(win)
	_sph(saucer, 6.0, Vector3(0, 27.0, 0), teal)
	_cyl(saucer, 0.12, 0.12, 12.0, Vector3(0, 36.0, 0), chrome)
	var ring_fin := MeshInstance3D.new()
	var rt := TorusMesh.new()
	rt.inner_radius = 8.0
	rt.outer_radius = 8.4
	ring_fin.mesh = rt
	ring_fin.material_override = red
	ring_fin.position.y = 32.0
	ring_fin.rotation.x = 0.35
	saucer.add_child(ring_fin)

	# ---- fuel spheres ----
	for i in 3:
		var tank := Node3D.new()
		put.call(tank, 40.0 + i * 8.0, 48.0 + i * 15.0)
		_sph(tank, 6.0, Vector3(0, 10.0, 0), chrome)
		for lx in [-3.0, 3.0]:
			for lz in [-3.0, 3.0]:
				_box(tank, Vector3(0.6, 7, 0.6), Vector3(lx, 3.5, lz), red)

	# ---- needle tower with observation disc ----
	var needle := Node3D.new()
	put.call(needle, 330.0, -95.0)
	for k in 3:
		var a := TAU * k / 3.0
		var c0 := Vector3(cos(a) * 16.0, 0, sin(a) * 16.0)
		var c1 := Vector3(cos(a) * 3.0, 90.0, sin(a) * 3.0)
		_strut(needle, c0, c1, 1.4, 1.0, chrome)
	_cyl(needle, 2.6, 3.0, 150.0, Vector3(0, 75, 0), cream)
	_sph(needle, 22.0, Vector3(0, 125.0, 0), cream, Vector3(1, 0.17, 1))
	_sph(needle, 19.0, Vector3(0, 121.0, 0), red, Vector3(1, 0.1, 1))
	var nw := MeshInstance3D.new()
	var nt := TorusMesh.new()
	nt.inner_radius = 19.0
	nt.outer_radius = 21.0
	nw.mesh = nt
	nw.material_override = glass
	nw.position.y = 125.0
	nw.scale = Vector3(1, 1.2, 1)
	needle.add_child(nw)
	_sph(needle, 9.0, Vector3(0, 131.0, 0), teal, Vector3(1, 0.7, 1))
	_cyl(needle, 0.15, 0.5, 40.0, Vector3(0, 154.0, 0), chrome)
	_sph(needle, 1.3, Vector3(0, 175.0, 0), _mat(Color(1, 0.2, 0.15), 0.0, 0.3, 3.0))

	# ---- radar dish ----
	var dish := Node3D.new()
	put.call(dish, 210.0, 120.0)
	_cyl(dish, 2.0, 3.0, 30.0, Vector3(0, 15, 0), cream)
	var yoke := Node3D.new()
	yoke.position = Vector3(0, 32.0, 0)
	yoke.rotation = Vector3(deg_to_rad(40.0), deg_to_rad(210.0), 0)
	dish.add_child(yoke)
	var bowl := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 26.0
	hs.height = 26.0
	hs.is_hemisphere = true
	hs.radial_segments = 48
	bowl.mesh = hs
	var bm := _mat(Color(0.94, 0.92, 0.85), 0.4, 0.4)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bowl.material_override = bm
	bowl.scale = Vector3(1, 0.35, 1)
	bowl.rotation.x = PI
	yoke.add_child(bowl)
	_cyl(yoke, 0.3, 0.3, 24.0, Vector3(0, 12.0, 0), chrome)
	_sph(yoke, 1.4, Vector3(0, 24.0, 0), red)

	# ---- hangars (half barrels) ----
	for i in 3:
		var hg := Node3D.new()
		put.call(hg, 200.0 + i * 30.0, -170.0 - i * 6.0)
		var barrel := _cyl(hg, 22.0, 22.0, 90.0, Vector3(0, 0, 0), cream, Vector3(0, 0, PI / 2.0), 32)
		barrel.rotation.y = deg_to_rad(15.0)
		_box(hg, Vector3(2.0, 12.0, 12.0), Vector3(0, 6, 46.0), teal)
		var stripe := _cyl(hg, 22.4, 22.4, 6.0, Vector3(0, 0, 0), red, Vector3(0, 0, PI / 2.0), 32)
		stripe.position.x = 0.0
		stripe.rotation.y = deg_to_rad(15.0)
		hg.rotation.y = deg_to_rad(-12.0)

	# ---- boomerang terminal ----
	var term := Node3D.new()
	put.call(term, 150.0, 200.0)
	term.rotation.y = deg_to_rad(20.0)
	_box(term, Vector3(110, 9, 28), Vector3(0, 4.5, 0), cream)
	_box(term, Vector3(112, 1.0, 30), Vector3(0, 8.6, 0), glass)
	_box(term, Vector3(130, 1.2, 46), Vector3(0, 17.0, 0), red, Vector3(0, 0, deg_to_rad(-4.0)))
	for k in 6:
		_box(term, Vector3(1.2, 16, 1.2), Vector3(-45 + k * 18.0, 8.5, 21.0), chrome, Vector3(deg_to_rad(-12.0), 0, 0))
	_sph(term, 7.0, Vector3(-30, 21, 0), teal, Vector3(1, 0.5, 1))

	# ---- monumental arch over the road ----
	var arch := Node3D.new()
	put.call(arch, 430.0, 25.0)
	var at := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 58.0
	tor.outer_radius = 62.0
	tor.rings = 96
	tor.ring_segments = 12
	at.mesh = tor
	at.material_override = red
	at.rotation.x = PI / 2.0
	at.rotation.y = 0.0
	at.position.y = 0.0
	arch.add_child(at)
	arch.rotation.y = atan2(V.x, V.y) + PI / 2.0
	_sph(arch, 5.0, Vector3(0, 61.0, 0), chrome)
	var at2 := MeshInstance3D.new()
	var tor2 := TorusMesh.new()
	tor2.inner_radius = 44.0
	tor2.outer_radius = 45.5
	tor2.rings = 96
	tor2.ring_segments = 8
	at2.mesh = tor2
	at2.material_override = teal
	at2.rotation.x = PI / 2.0
	arch.add_child(at2)

	# ---- distant skyline of slim towers with discs ----
	var rng := RandomNumberGenerator.new()
	rng.seed = 1953
	for i in 11:
		var tw := Node3D.new()
		var f := rng.randf_range(600.0, 1400.0)
		var rgt := rng.randf_range(-900.0, 900.0)
		put.call(tw, f, rgt)
		var h := rng.randf_range(60.0, 170.0)
		var mat := cream if i % 3 != 0 else teal
		_cyl(tw, 1.6, 3.0, h, Vector3(0, h * 0.5, 0), mat, Vector3.ZERO, 10)
		_sph(tw, rng.randf_range(9.0, 18.0), Vector3(0, h * 0.8, 0), mat if i % 2 else red, Vector3(1, 0.18, 1))
		_cyl(tw, 0.1, 0.3, 20.0, Vector3(0, h + 8.0, 0), chrome, Vector3.ZERO, 6)
		if i % 4 == 0:
			_sph(tw, 5.0, Vector3(0, h * 0.97, 0), teal, Vector3(1, 0.8, 1))

	# ---- the road to the pad, light poles ----
	var seg_len := 40.0
	for i in 22:
		var d := 70.0 + i * seg_len
		var p: Vector2 = loc.call(d, 0.0)
		var rd := _box(pad, Vector3(16.0, 0.6, seg_len + 1.0), Vector3(p.x, ground_y(p.x, p.y) - 0.15, p.y), asphalt)
		rd.rotation.y = atan2(V.x, V.y)
		var dp: Vector2 = loc.call(d, 0.0)
		_box(pad, Vector3(0.5, 0.05, 14.0), Vector3(dp.x, ground_y(dp.x, dp.y) + 0.17, dp.y), cream).rotation.y = atan2(V.x, V.y)
		if i % 2 == 0:
			for sgn in [-1.0, 1.0]:
				var lp: Vector2 = loc.call(d, 11.0 * sgn)
				var pole := Node3D.new()
				pole.position = Vector3(lp.x, ground_y(lp.x, lp.y), lp.y)
				pad.add_child(pole)
				_cyl(pole, 0.12, 0.18, 9.0, Vector3(0, 4.5, 0), chrome, Vector3.ZERO, 6)
				_sph(pole, 0.7, Vector3(0, 9.3, 0), glass)

	# ---- a few windsocks / beacons near the apron ----
	for i in 2:
		var bp := Node3D.new()
		put.call(bp, 30.0, -90.0 - i * 40.0)
		_cyl(bp, 0.1, 0.15, 8.0, Vector3(0, 4.0, 0), chrome, Vector3.ZERO, 6)
		_cyl(bp, 0.1, 0.9, 3.5, Vector3(1.8, 8.0, 0), red, Vector3(0, 0, PI / 2.0 - 0.2), 8)
