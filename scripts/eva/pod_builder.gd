extends RefCounted
## The 1950s mining pod: a cream-and-cherry bubble-canopy egg with two grabber arms, a nose laser,
## a swept tail and a starburst antenna. Model space: nose = -Z, about 3.6 m long.

static func mat(c: Color, metal := 0.0, rough := 0.4, emis := Color.BLACK, e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if e > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = e
	return m

static func part(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 32
	s.rings = 16
	return s

static func cyl(r0: float, r1: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = 20
	return c

## A cylinder from point a to point b.
static func between(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = cyl(r, r, 1.0)
	mi.material_override = m
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y * (b - a).length(), z), (a + b) * 0.5)
	parent.add_child(mi)
	return mi

static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "EvaPod"
	var cream := mat(Color(0.93, 0.89, 0.78), 0.55, 0.28)
	var cherry := mat(Color(0.86, 0.1, 0.15), 0.35, 0.35)
	var steel := mat(Color(0.7, 0.74, 0.78), 0.9, 0.22)
	var dark := mat(Color(0.12, 0.14, 0.17), 0.6, 0.5)
	var teal := mat(Color(0.2, 0.75, 0.7), 0.3, 0.3, Color(0.2, 0.9, 0.8), 0.6)
	var hot := mat(Color(1, 0.6, 0.3), 0.0, 0.5, Color(1.0, 0.45, 0.2), 3.0)
	part(root, sphere(1.0), cream, Vector3(0, 0, 0.1), Vector3.ZERO, Vector3(1.25, 1.0, 1.75))
	var band := TorusMesh.new()
	band.inner_radius = 1.0
	band.outer_radius = 1.07
	part(root, band, cherry, Vector3(0, -0.02, 0.1), Vector3.ZERO, Vector3(1.255, 1.0, 1.77))
	part(root, cyl(0.2, 0.62, 0.95), steel, Vector3(0, 0, 1.95), Vector3(90, 0, 0))
	var nozzle := part(root, sphere(0.26), mat(Color(1, 0.6, 0.3), 0.0, 0.5, Color(1.0, 0.45, 0.2), 1.2), Vector3(0, 0, 2.5), Vector3.ZERO, Vector3(1, 1, 0.5))
	nozzle.name = "Nozzle"
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.9, 1.0, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.04
	glass.metallic = 0.1
	glass.emission_enabled = true
	glass.emission = Color(0.2, 0.55, 0.65)
	glass.emission_energy_multiplier = 0.25
	part(root, sphere(0.88), glass, Vector3(0, 0.38, -0.5), Vector3.ZERO, Vector3(1.0, 0.92, 1.18))
	var frame := TorusMesh.new()
	frame.inner_radius = 0.86
	frame.outer_radius = 0.93
	part(root, frame, cherry, Vector3(0, 0.38, -0.5), Vector3.ZERO, Vector3(1.0, 1.0, 1.18))
	part(root, frame, steel, Vector3(0, 0.38, -0.5), Vector3(90, 0, 0), Vector3(1.0, 1.0, 0.92))
	part(root, sphere(0.2), cream, Vector3(0, 0.55, -0.35))
	part(root, sphere(0.15), dark, Vector3(0, 0.56, -0.5), Vector3.ZERO, Vector3(1.0, 0.7, 0.6))
	part(root, cyl(0.17, 0.2, 0.42), teal, Vector3(0, 0.2, -0.28))
	for sgn in [-1.0, 1.0]:
		var sh := Vector3(1.05 * sgn, -0.25, -0.5)
		var el := Vector3(1.5 * sgn, -0.55, -1.25)
		var wr := Vector3(1.35 * sgn, -0.4, -2.2)
		part(root, sphere(0.14), steel, sh)
		between(root, sh, el, 0.07, steel)
		part(root, sphere(0.1), cherry, el)
		between(root, el, wr, 0.055, steel)
		part(root, sphere(0.075), cherry, wr)
		for k in [-1.0, 1.0]:
			var tp := wr + Vector3(0.14 * k * sgn, -0.05, -0.38)
			between(root, wr, tp, 0.03, dark)
			part(root, sphere(0.04), hot, tp)
	part(root, cyl(0.03, 0.2, 0.6), cherry, Vector3(0, -0.35, -1.95), Vector3(-90, 0, 0))
	var tip := part(root, sphere(0.09), hot, Vector3(0, -0.35, -2.28))
	tip.name = "LaserTip"
	var lamp := SpotLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, -0.1, -1.8)
	lamp.spot_range = 90.0
	lamp.spot_angle = 38.0
	lamp.light_energy = 2.4
	lamp.light_color = Color(1.0, 0.95, 0.85)
	root.add_child(lamp)
	for a in [0.0, 120.0, 240.0]:
		var fin := Node3D.new()
		fin.rotation_degrees = Vector3(0, 0, a + 90.0)
		root.add_child(fin)
		var bx := BoxMesh.new()
		bx.size = Vector3(0.08, 0.9, 0.95)
		part(fin, bx, cherry, Vector3(0, 0.9, 1.25), Vector3(-24, 0, 0))
		part(fin, sphere(0.09), teal, Vector3(0, 1.38, 1.5))
	between(root, Vector3(0, 0.95, 0.6), Vector3(0, 1.45, 0.85), 0.03, steel)
	var star := Node3D.new()
	star.position = Vector3(0, 1.5, 0.87)
	root.add_child(star)
	part(star, sphere(0.07), hot)
	for k in 8:
		var d := Vector3(cos(TAU * k / 8.0), sin(TAU * k / 8.0), 0.0)
		between(star, d * 0.07, d * (0.3 if k % 2 == 0 else 0.2), 0.012, steel)
	var eng := OmniLight3D.new()
	eng.name = "EngineLight"
	eng.position = Vector3(0, 0, 3.0)
	eng.light_color = Color(1.0, 0.6, 0.35)
	eng.omni_range = 18.0
	eng.light_energy = 0.0
	root.add_child(eng)
	return root

## Engine glow 0..1 (nozzle + light); also used for remote pods.
static func set_thrust(pod: Node3D, f: float) -> void:
	var n := pod.get_node_or_null("Nozzle") as MeshInstance3D
	if n:
		n.scale = Vector3(1.0 + 0.3 * f, 1.0 + 0.3 * f, 0.5 + 2.4 * f)
		(n.material_override as StandardMaterial3D).emission_energy_multiplier = 1.2 + 6.0 * f
	var l := pod.get_node_or_null("EngineLight") as OmniLight3D
	if l:
		l.light_energy = 6.0 * f
