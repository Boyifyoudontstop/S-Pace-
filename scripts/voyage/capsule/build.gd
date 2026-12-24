extends RefCounted
## Puts the capsule together: the bell, its mounts and everything screwed to the inside. Returns the parts that move or glow.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const HB = preload("res://scripts/habitat/hab_build.gd")
const SH = preload("res://scripts/voyage/capsule/shape.gd")
const FT = preload("res://scripts/voyage/capsule/fits.gd")
const RP = preload("res://scripts/voyage/capsule/repairs.gd")
const HULL = preload("res://scripts/voyage/capsule/hull.gdshader")
const GLASS = preload("res://scripts/voyage/capsule/glass.gdshader")
const DIAL = preload("res://scripts/voyage/capsule/dial.gdshader")
const SCOPE = preload("res://scripts/voyage/capsule/scope.gdshader")
const BEAM = preload("res://scripts/voyage/capsule/beam.gdshader")
const ICE = preload("res://scripts/voyage/capsule/ice.gdshader")
const EYE := Vector3(0, 0.50, -0.30)
static var _noise: Texture2D
static var _ice: SphereMesh

static func noise() -> Texture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.018
		n.fractal_octaves = 4
		var img := n.get_seamless_image(256, 256)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise

static func ice_mesh() -> Mesh:
	if _ice == null:
		_ice = SphereMesh.new()
		_ice.radius = 0.17
		_ice.height = 0.26
		_ice.radial_segments = 40
		_ice.rings = 24
	return _ice

static func ice_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ICE
	m.set_shader_parameter("noise", noise())
	return m

static func skin(a: String, b: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HULL
	m.set_shader_parameter("tex_a", HT.m(a).albedo_texture)
	m.set_shader_parameter("tex_b", HT.m(b).albedo_texture)
	m.set_shader_parameter("tex_n", HT.m(a).normal_texture)
	m.set_shader_parameter("noise", noise())
	return m

static func hole(h: Array) -> Vector4:
	var d := SH.dir(h[0])
	return Vector4(d.x, d.z, h[1], h[2])

static func beam(parent: Node, at: Vector3, to: Vector3, r0: float, r1: float, length: float, col: Color, power: float) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r0
	cm.bottom_radius = r1
	cm.height = length
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 28
	cm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var m := ShaderMaterial.new()
	m.shader = BEAM
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("power", power)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.basis = Basis(Quaternion(Vector3.DOWN, to.normalized()))
	mi.position = at + to.normalized() * length * 0.5
	parent.add_child(mi)
	return mi

static func _mesh(parent: Node, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi

## A holder looking out through an opening: its +Z is the way out, distances from the axis.
static func _opening(parent: Node, h: Array) -> Node3D:
	var n := Node3D.new()
	var z := SH.dir(h[0])
	n.basis = Basis(Vector3.UP.cross(z), Vector3.UP, z)
	n.position = Vector3(0, h[1], 0)
	parent.add_child(n)
	return n

## A place on the inside wall, +Z into the cabin.
static func wall(deg: float, y: float, off := 0.0) -> Transform3D:
	var z := -SH.dir(deg)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), SH.dir(deg) * (SH.radius_at(y) - SH.WALL - off) + Vector3(0, y, 0))

static func _at(parent: Node, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.transform = xf
	parent.add_child(n)
	return n

static func starburst(parent: Node, at: Vector3, r: float, mat: Material) -> void:
	for k in 8:
		var l := r if k % 2 == 0 else r * 0.6
		var b := HB.box(parent, at, Vector3(l * 2.0, r * 0.045, 0.008), mat, 0.0, false)
		b.rotation.z = PI * k / 8.0
	HB.sph(parent, at, r * 0.14, mat)

static func dial(parent: Node, at: Vector3, r: float, title: String, params: Dictionary = {}) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(r, r) * 2.0
	var m := ShaderMaterial.new()
	m.shader = DIAL
	for k in params:
		m.set_shader_parameter(k, params[k])
	var mi := _mesh(parent, q, m, at + Vector3(0, 0, 0.012))
	HB.torus(parent, at + Vector3(0, 0, 0.012), r * 0.96, r * 1.14, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	if title != "":
		HB.label(parent, title, at + Vector3(0, -r * 1.42, 0.012), 0.026, Color(0.80, 0.72, 0.52), Vector3.ZERO, false)
	return mi

static func build(ship: Node3D, number: int) -> Dictionary:
	var p := {}
	_outside(ship, p, number)
	_inside(ship, p)
	return p

static func _port(ship: Node3D, h: Array, turn: float) -> Dictionary:
	var o := _opening(ship, h)
	var r: float = h[2]
	_mesh(o, SH.collar(r, 1.50, 1.82), HT.m("steel"))
	_mesh(o, HB.plate_mesh(r, r + 0.10, 0.46), HT.m("cream_s"), Vector3(0, 0, 1.76))
	HB.torus(o, Vector3(0, 0, 2.225), r + 0.005, r + 0.125, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	HB.torus(o, Vector3(0, 0, 1.98), r + 0.07, r + 0.13, HT.m("cherry"), Vector3(PI / 2, 0, 0))
	HB.torus(o, Vector3(0, 0, 1.78), r + 0.05, r + 0.18, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	HB.torus(o, Vector3(0, 0, 1.52), r - 0.02, r + 0.06, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	var jewel := HT.glow(Color(0.2, 0.9, 0.6), 1.5)
	for k in 3:   # three guide horns and a jewel between each
		var a := TAU * k / 3.0 + PI / 6.0
		var g := HB.box(o, Vector3(cos(a), sin(a), 0) * (r + 0.15) + Vector3(0, 0, 2.16), Vector3(0.05, 0.16, 0.22), HT.m("chrome"))
		g.rotation.z = a
		var b := a + PI / 3.0
		HB.sph(o, Vector3(cos(b), sin(b), 0) * (r + 0.145) + Vector3(0, 0, 2.10), 0.026, jewel)
	# the door rolls aside round the wall, like a coin along a bowl
	var pivot := Node3D.new()
	o.add_child(pivot)
	var door := Node3D.new()
	door.position.z = 1.47
	pivot.add_child(door)
	HB.cyl(door, Vector3.ZERO, r + 0.035, 0.07, HT.m("teal_s"), Vector3(PI / 2, 0, 0), -1.0, 48)
	for side in [-1.0, 1.0]:
		HB.torus(door, Vector3(0, 0, 0.036 * side), r - 0.07, r - 0.02, HT.m("chrome"), Vector3(PI / 2, 0, 0))
		HB.torus(door, Vector3(0, 0, 0.09 * side), 0.13, 0.165, HT.m("cherry"), Vector3(PI / 2, 0, 0))
		HB.cyl(door, Vector3(0, 0, 0.06 * side), 0.03, 0.08, HT.m("chrome"), Vector3(PI / 2, 0, 0), -1.0, 12)
		for k in 3:
			HB.cyl(door, Vector3(0, 0, 0.09 * side), 0.012, 0.29, HT.m("chrome"), Vector3(0, 0, PI * k / 3.0), -1.0, 8)
		for k in 6:
			var a := TAU * k / 6.0
			var b := HB.box(door, Vector3(cos(a), sin(a), 0) * 0.40 + Vector3(0, 0, 0.040 * side), Vector3(0.36, 0.05, 0.02), HT.m("cream_s"))
			b.rotation.z = a
	return {"holder": o, "pivot": pivot, "door": door, "turn": turn, "jewel": jewel}

static func _outside(ship: Node3D, p: Dictionary, number: int) -> void:
	p["hull_mat"] = skin("cream", "teal")
	p["hull"] = _mesh(ship, SH.hull(), p["hull_mat"])
	_mesh(ship, SH.nose(), HT.m("cherry"))
	HB.torus(ship, Vector3(0, 1.84, 0), 0.56, 0.68, HT.m("chrome"))
	HB.torus(ship, Vector3(0, -1.29, 0), 1.93, 2.05, HT.m("chrome"))
	HB.torus(ship, Vector3(0, 1.16, 0), 1.43, 1.50, HT.m("chrome"))
	# aerial
	var mast := Vector3(-0.42, 1.95, 0.25)
	HB.cyl(ship, mast + Vector3(0, 0.45, 0), 0.012, 1.1, HT.m("chrome"), Vector3.ZERO, 0.006, 8)
	HB.sph(ship, mast + Vector3(0, 1.02, 0), 0.045, HT.m("cherry"))
	for k in 2:
		HB.torus(ship, mast + Vector3(0, 0.72 + 0.12 * k, 0), 0.10 - 0.03 * k, 0.115 - 0.03 * k, HT.m("chrome"))
	# window
	var w := _opening(ship, SH.WINDOW)
	var wr: float = SH.WINDOW[2]
	_mesh(w, SH.collar(wr, 1.48, 1.86), HT.m("teal_s"))
	HB.torus(w, Vector3(0, 0, 1.80), wr - 0.02, wr + 0.13, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	HB.torus(w, Vector3(0, 0, 1.53), wr - 0.03, wr + 0.05, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	for k in 12:
		var a := TAU * k / 12.0
		HB.sph(w, Vector3(cos(a), sin(a), 0) * (wr + 0.055) + Vector3(0, 0, 1.875), 0.020, HT.m("brass"))
	var g := QuadMesh.new()
	g.size = Vector2(wr, wr) * 2.0
	p["glass"] = ShaderMaterial.new()
	p["glass"].shader = GLASS
	p["glass"].set_shader_parameter("noise", noise())
	_mesh(w, g, p["glass"], Vector3(0, 0, 1.66)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ports
	p["ports"] = [_port(ship, SH.HATCH, 1.0), _port(ship, SH.SIDE_PORT, -1.0)]
	var blank := _opening(ship, SH.SIDE_PORT)
	p["blank"] = blank   # the sealed place where a second port could go
	HB.torus(blank, Vector3(0, 0, 1.79), 0.52, 0.56, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	starburst(blank, Vector3(0, 0, 1.87), 0.36, HT.m("cherry"))
	# number plate on the other flank
	var plate := _at(ship, SH.frame(180.0, 0.30, 0.03))
	starburst(plate, Vector3.ZERO, 0.34, HT.m("cherry"))
	HB.cyl(plate, Vector3(0, 0, 0.012), 0.15, 0.02, HT.m("cream_s"), Vector3(PI / 2, 0, 0))
	HB.label(plate, str(number), Vector3(0, -0.005, 0.03), 0.22, HT.TEAL_D)
	# hand rails beside the hatch
	for deg in [58.0, 122.0]:
		var rail := _at(ship, SH.frame(deg, -0.12, 0.09))
		HB.cyl(rail, Vector3.ZERO, 0.02, 0.85, HT.m("brass"), Vector3.ZERO, -1.0, 10)
		for y in [-0.38, 0.38]:
			HB.cyl(rail, Vector3(0, y, -0.05), 0.016, 0.11, HT.m("brass"), Vector3(PI / 2, 0, 0), -1.0, 8)
	# jets: [place, way the gas goes]
	p["jets"] = []
	for j in [[62.0, -1.28, Vector3.BACK, 1.5], [118.0, -1.28, Vector3.BACK, 1.5], [-62.0, -1.28, Vector3.FORWARD, 1.0], [-118.0, -1.28, Vector3.FORWARD, 1.0],
			[22.0, -1.28, Vector3.RIGHT, 1.0], [-22.0, -1.28, Vector3.RIGHT, 1.0], [158.0, -1.28, Vector3.LEFT, 1.0], [202.0, -1.28, Vector3.LEFT, 1.0],
			[30.0, 1.2, Vector3.UP, 1.0], [210.0, 1.2, Vector3.UP, 1.0], [135.0, -1.5, Vector3.DOWN, 1.0], [-45.0, -1.5, Vector3.DOWN, 1.0]]:
		var way: Vector3 = j[2]
		var at := SH.on_hull(j[0], j[1], 0.03)
		var c := HB.cyl(ship, at + way * 0.06, 0.09 * sqrt(j[3]), 0.16, HT.m("steel"), Vector3.ZERO, 0.045, 14)
		c.basis = Basis(Quaternion(Vector3.DOWN, way))
		var b := beam(ship, at + way * 0.12, way, 0.05, 0.26 * j[3], 1.5 * j[3], Color(0.75, 0.88, 1.0), 0.0)
		b.visible = false
		p["jets"].append({"way": way, "node": b, "mat": b.material_override})
	# the small lamp
	var lamp := _at(ship, Transform3D(Basis.IDENTITY, SH.on_hull(-90.0, 1.17, 0.17)))
	_lamp(lamp, 0.14)
	p["lamp_glow"] = HT.glow(Color(1.0, 0.86, 0.62), 0.0)
	HB.sph(lamp, Vector3(0, 0, -0.10), 0.11, p["lamp_glow"], 1.0)
	p["spot"] = _spot(lamp, Color(1.0, 0.88, 0.68), 70.0, 24.0)
	p["cone"] = beam(lamp, Vector3(0, 0, -0.16), Vector3(0, -0.06, -1), 0.12, 3.4, 9.0, Color(1.0, 0.86, 0.62), 0.05)
	# two little porch lights under the brow, so the bell can be seen by its own light
	p["porch"] = []
	p["porch_glow"] = HT.glow(Color(1.0, 0.72, 0.42), 1.0)
	for d in [[-122.0, 1.04], [-58.0, 1.04], [66.0, 0.98], [114.0, 0.98]]:
		var at := SH.on_hull(d[0], d[1], 0.05)
		HB.sph(ship, at, 0.045, p["porch_glow"], 0.8)
		HB.box(ship, at + Vector3(0, 0.05, 0), Vector3(0.14, 0.015, 0.14), HT.m("chrome"))
		p["porch"].append(HB.omni(ship, SH.on_hull(d[0], d[1], 0.38), Color(1.0, 0.74, 0.46), 0.5, 2.6))
	_fittings(ship, p)

static func _lamp(n: Node3D, r: float) -> void:
	HB.cyl(n, Vector3(0, 0, 0.0), r, 0.22, HT.m("chrome"), Vector3(PI / 2, 0, 0), r * 0.45)
	HB.torus(n, Vector3(0, 0, -0.11), r * 0.86, r * 1.12, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	HB.cyl(n, Vector3(0, -r * 0.8, 0.08), 0.03, r * 1.2, HT.m("steel"))
	# a peaked brow, like a car of the day
	var brow := HB.box(n, Vector3(0, r * 1.05, -0.13), Vector3(r * 1.7, 0.02, 0.18), HT.m("cherry"))
	brow.rotation.x = -0.15

static func _spot(n: Node3D, col: Color, far: float, deg: float) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.light_color = col
	s.spot_range = far
	s.spot_angle = deg
	s.spot_attenuation = 0.7
	s.spot_angle_attenuation = 0.8
	s.position = Vector3(0, 0, -0.3)
	s.rotation.x = -0.06
	s.shadow_enabled = true
	s.light_volumetric_fog_energy = 0.0
	n.add_child(s)
	return s

static func _fittings(ship: Node3D, p: Dictionary) -> void:
	var f := {}
	for id in FT.ALL:
		if id != "second_port":
			f[id] = Node3D.new()
			f[id].name = id
			ship.add_child(f[id])
	# quilt
	p["quilt_mat"] = skin("cream", "teal")
	p["quilt_mat"].set_shader_parameter("quilted", 1.0)
	p["quilt_mat"].set_shader_parameter("stripe_h", 0.0)
	_mesh(f["insulation_quilt"], SH.quilt(), p["quilt_mat"])
	for y in [-0.90, 1.34]:
		var r := SH.radius_at(y) + 0.05
		HB.torus(f["insulation_quilt"], Vector3(0, y, 0), r - 0.02, r + 0.07, HT.m("brass"))
	# fins: ten thin blades round the skirt, cherry along the edge
	for k in 14:
		var deg := 12.0 + 360.0 * k / 14.0
		if absf(wrapf(deg - 90.0, -180.0, 180.0)) < 30.0 or absf(wrapf(deg + 90.0, -180.0, 180.0)) < 16.0 or absf(wrapf(deg, -180.0, 180.0)) < 28.0:
			continue
		var fin := _at(f["radiator_fins"], _opening_xf(deg, -0.55))
		HB.box(fin, Vector3(0, 0, 2.12), Vector3(0.022, 0.95, 0.56), HT.m("white"))
		HB.box(fin, Vector3(0, 0, 2.41), Vector3(0.034, 0.97, 0.035), HT.m("cherry"))
		for y in [-0.3, 0.0, 0.3]:
			HB.cyl(fin, Vector3(0, y, 2.10), 0.02, 0.6, HT.m("brass"), Vector3(PI / 2, 0, 0), -1.0, 8)
	# petals: four long leaves held out from the shoulder
	for k in 4:
		var arm := _at(f["solar_petals"], _opening_xf(45.0 + 90.0 * k, 1.22))
		HB.cyl(arm, Vector3(0, 0.06, 1.62), 0.03, 0.5, HT.m("chrome"), Vector3(PI / 2, 0, 0), -1.0, 10)
		var leaf := Node3D.new()
		leaf.position = Vector3(0, 0.08, 1.85)
		leaf.rotation.x = -0.32
		arm.add_child(leaf)
		_mesh(leaf, _petal(), HT.m("solar"))
		var back := _mesh(leaf, _petal(), HT.m("cream_s"), Vector3(0, -0.015, 0))
		back.rotation.z = PI
		HB.box(leaf, Vector3(0, 0.0, 1.0), Vector3(0.05, 0.03, 2.0), HT.m("chrome"))
	# tanks: four fat spheres on the skirt, clear of the doors and the window
	for deg in [48.0, 132.0, 228.0, 312.0]:
		var t := _at(f["big_tanks"], _opening_xf(deg, -0.98))
		HB.sph(t, Vector3(0, 0, 2.25), 0.44, HT.m("teal_s"))
		HB.torus(t, Vector3(0, 0, 2.25), 0.42, 0.47, HT.m("chrome"))
		HB.cyl(t, Vector3(0, 0.45, 2.25), 0.07, 0.08, HT.m("brass"), Vector3.ZERO, -1.0, 12)
		HB.cyl(t, Vector3(0, 0.36, 1.98), 0.028, 0.5, HT.m("brass"), Vector3(PI / 2 - 0.4, 0, 0), -1.0, 8)
	# line reel
	var reel := _at(f["grapple_line"], _opening_xf(-90.0, -0.72))
	HB.cyl(reel, Vector3(0, 0, 2.04), 0.17, 0.24, HT.m("brass"), Vector3(0, 0, PI / 2))
	for x in [-0.14, 0.14]:
		HB.cyl(reel, Vector3(x, 0, 2.04), 0.23, 0.03, HT.m("cherry"), Vector3(0, 0, PI / 2))
	HB.cyl(reel, Vector3(0, 0.02, 2.24), 0.04, 0.2, HT.m("chrome"), Vector3(PI / 2, 0, 0), -1.0, 12)
	p["hook"] = Node3D.new()
	reel.add_child(p["hook"])
	p["hook"].position.z = 2.36
	for k in 3:
		var c := HB.box(p["hook"], Vector3(cos(TAU * k / 3.0), sin(TAU * k / 3.0), 0) * 0.06, Vector3(0.16, 0.025, 0.03), HT.m("steel"))
		c.rotation = Vector3(0, 0.6, TAU * k / 3.0)
	# arc lamp
	var arc := _at(f["arc_lamp"], Transform3D(Basis.IDENTITY, SH.on_hull(-62.0, 1.12, 0.12)))
	_lamp(arc, 0.25)
	p["arc_glow"] = HT.glow(Color(0.80, 0.90, 1.0), 0.0)
	HB.sph(arc, Vector3(0, 0, -0.08), 0.2, p["arc_glow"], 1.0)
	p["arc_spot"] = _spot(arc, Color(0.82, 0.91, 1.0), 190.0, 19.0)
	p["arc_cone"] = beam(arc, Vector3(0, 0, -0.18), Vector3(0, -0.05, -1), 0.2, 4.4, 15.0, Color(0.78, 0.88, 1.0), 0.05)
	p["fit"] = f
	# plates hammered over the dents, as the hull is mended
	p["plates"] = []
	for d in [[140.0, 0.15, 0.36], [215.0, 0.75, 0.30], [-35.0, -0.72, 0.34]]:
		var pl := _at(ship, SH.frame(d[0], d[1], -0.005))
		var b := HB.box(pl, Vector3.ZERO, Vector3(d[2], d[2] * 0.8, 0.03), HT.m("steel"))
		b.rotation.z = 0.2
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			HB.sph(b, Vector3(c.x * float(d[2]) * 0.42, c.y * float(d[2]) * 0.32, 0.015), 0.018, HT.m("brass"))
		p["plates"].append(pl)

static func _opening_xf(deg: float, y: float) -> Transform3D:
	var z := SH.dir(deg)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(0, y, 0))

static var _leaf: ArrayMesh
static func _petal() -> ArrayMesh:   # a leaf shape lying in XZ, 2.1 m long, face up
	if _leaf == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 14:
			var a := i / 14.0
			var b := (i + 1) / 14.0
			var wa := 0.10 + 0.42 * sin(PI * pow(a, 0.75))
			var wb := 0.10 + 0.42 * sin(PI * pow(b, 0.75))
			var u := Vector3.UP
			HB._quad(st, [Vector3(-wa, 0, a * 2.1), Vector3(wa, 0, a * 2.1), Vector3(wb, 0, b * 2.1), Vector3(-wb, 0, b * 2.1)],
				[Vector2(-wa, a * 2.1), Vector2(wa, a * 2.1), Vector2(wb, b * 2.1), Vector2(-wb, b * 2.1)], [u, u, u, u])
		_leaf = st.commit()
	return _leaf

static func _inside(ship: Node3D, p: Dictionary) -> void:
	p["liner_mat"] = skin("cream", "teal")
	p["liner_mat"].set_shader_parameter("split", -0.30)
	p["liner_mat"].set_shader_parameter("stripe_h", 0.02)
	p["liner_mat"].set_shader_parameter("wear", -0.7)
	_mesh(ship, SH.liner(), p["liner_mat"])
	_mesh(ship, SH.disc(1.84), HT.m("floor"), Vector3(0, SH.FLOOR, 0))
	# console under the window
	HB.arc_slab(ship, 1.30, 1.74, SH.FLOOR, -0.52, deg_to_rad(-132), deg_to_rad(-48), HT.m("dark"))
	var board := Node3D.new()
	board.position = Vector3(0, -0.36, -1.26)
	board.rotation.x = -0.72
	ship.add_child(board)
	p["board"] = board
	HB.box(board, Vector3(0, 0, -0.03), Vector3(1.50, 0.42, 0.06), HT.m("bake"))
	for y in [-0.215, 0.215]:
		HB.cyl(board, Vector3(0, y, 0.0), 0.014, 1.5, HT.m("chrome"), Vector3(0, 0, PI / 2), -1.0, 8)
	var cold := Color(0.25, 0.55, 0.95)
	p["dials"] = {
		"speed": dial(board, Vector3(-0.56, 0.03, 0), 0.105, "SPEED", {"low_band": Vector2(2, 2), "high_band": Vector2(0.48, 1.0), "high_col": Color(0.9, 0.55, 0.12)}),
		"propellant": dial(board, Vector3(-0.28, 0.03, 0), 0.105, "PROPELLANT", {"low_band": Vector2(0, 0.15), "high_band": Vector2(2, 2)}),
		"warmth": dial(board, Vector3(0.0, 0.03, 0), 0.105, "WARMTH", {"low_band": Vector2(0, 0.3), "low_col": cold, "high_band": Vector2(0.72, 1.0)}),
		"charge": dial(board, Vector3(0.28, 0.03, 0), 0.105, "CHARGE", {"low_band": Vector2(0, 0.15), "high_band": Vector2(2, 2)}),
		"air": dial(board, Vector3(0.56, 0.03, 0), 0.105, "CABIN AIR", {"low_band": Vector2(0, 0.3), "high_band": Vector2(2, 2)}),
	}
	# three jewels: assist, hatch, catch
	p["jewels"] = {}
	for j in [["assist", -0.42, Color(0.25, 0.9, 0.6)], ["hatch", -0.14, Color(1.0, 0.2, 0.15)], ["catch", 0.14, Color(1.0, 0.75, 0.3)], ["leak", 0.42, Color(1.0, 0.2, 0.15)]]:
		var m := HT.glow(j[2], 0.0)
		HB.sph(board, Vector3(j[1], 0.155, 0.012), 0.019, m)
		HB.torus(board, Vector3(j[1], 0.155, 0.008), 0.018, 0.028, HT.m("chrome"), Vector3(PI / 2, 0, 0))
		HB.label(board, str(j[0]).to_upper(), Vector3(j[1] + 0.035, 0.155, 0.005), 0.020, Color(0.80, 0.72, 0.52)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		p["jewels"][j[0]] = m
	# the two green glasses either side of the window
	p["scopes"] = {}
	for s in [["radio", -126.0, "RADIO"], ["dock", -54.0, "DOCKING"]]:
		var h := _at(ship, wall(s[1], 0.34, 0.15))
		h.look_at_from_position(h.position, EYE, Vector3.UP, true)
		HB.cyl(h, Vector3(0, 0, -0.07), 0.19, 0.14, HT.m("bake"), Vector3(PI / 2, 0, 0), 0.17)
		var q := QuadMesh.new()
		q.size = Vector2(0.29, 0.29)
		var m := ShaderMaterial.new()
		m.shader = SCOPE
		m.set_shader_parameter("docking", 1.0 if s[0] == "dock" else 0.0)
		_mesh(h, q, m, Vector3(0, 0, 0.014))
		HB.torus(h, Vector3(0, 0, 0.01), 0.138, 0.168, HT.m("chrome"), Vector3(PI / 2, 0, 0))
		HB.label(h, s[2], Vector3(0, 0.20, 0.0), 0.030, Color(0.16, 0.12, 0.08))
		var l := HB.label(h, "", Vector3(0, -0.205, 0.0), 0.026, Color(0.35, 1.0, 0.6), Vector3.ZERO, true)
		p["scopes"][s[0]] = {"mat": m, "text": l}
	# ring sight on the sill, in line with the eye and the nose of the lamp
	HB.torus(ship, Vector3(0, EYE.y, -1.50), 0.030, 0.034, HT.m("brass"), Vector3(PI / 2, 0, 0))
	HB.cyl(ship, Vector3(0, EYE.y - 0.36, -1.50), 0.004, 0.66, HT.m("brass"), Vector3.ZERO, -1.0, 6)
	# seat
	var seat := Node3D.new()
	ship.add_child(seat)
	p["seat"] = seat
	HB.cyl(seat, Vector3(0, -0.86, -0.24), 0.05, 0.66, HT.m("chrome"))
	HB.cyl(seat, Vector3(0, SH.FLOOR + 0.03, -0.24), 0.24, 0.06, HT.m("chrome"), Vector3.ZERO, 0.16)
	_pad(seat, Vector3(0, -0.46, -0.25), Vector3(0.52, 0.13, 0.50), Vector3.ZERO)
	_pad(seat, Vector3(0, -0.03, 0.06), Vector3(0.48, 0.80, 0.12), Vector3(0.12, 0, 0))
	_pad(seat, Vector3(0, 0.52, 0.11), Vector3(0.30, 0.17, 0.10), Vector3(0.12, 0, 0))
	for x in [-0.29, 0.29]:
		HB.box(seat, Vector3(x, -0.22, -0.18), Vector3(0.06, 0.035, 0.34), HT.m("bake"))
		HB.cyl(seat, Vector3(x, -0.34, -0.06), 0.014, 0.25, HT.m("chrome"), Vector3.ZERO, -1.0, 8)
	# control stick
	p["stick"] = Node3D.new()
	p["stick"].position = Vector3(0, -0.60, -0.82)
	ship.add_child(p["stick"])
	HB.cyl(p["stick"], Vector3(0, 0.12, 0), 0.012, 0.26, HT.m("chrome"), Vector3.ZERO, -1.0, 8)
	HB.sph(p["stick"], Vector3(0, 0.27, 0), 0.035, HT.m("cherry"))
	# bunk, rolled up on the wall
	var bunk := _at(ship, wall(196.0, 0.12, 0.20))
	HB.cyl(bunk, Vector3.ZERO, 0.15, 0.92, HT.m("cream_s"), Vector3(0, 0, PI / 2))
	for x in [-0.462, 0.462]:
		for r in [0.05, 0.09, 0.13]:
			HB.torus(bunk, Vector3(x, 0, 0), r - 0.006, r + 0.006, HT.m("teal_s"), Vector3(0, 0, PI / 2))
	for x in [-0.27, 0.27]:
		HB.torus(bunk, Vector3(x, 0, 0), 0.143, 0.165, HT.m("cherry"), Vector3(0, 0, PI / 2))
	# locker beneath
	var locker := _at(ship, wall(197.0, -0.78, 0.17))
	HB.box(locker, Vector3.ZERO, Vector3(0.72, 0.62, 0.36), HT.m("teal_s"))
	HB.box(locker, Vector3(0, 0, 0.185), Vector3(0.64, 0.54, 0.02), HT.m("cream_s"))
	starburst(locker, Vector3(0, 0.05, 0.20), 0.12, HT.m("cherry"))
	HB.cyl(locker, Vector3(0.24, -0.12, 0.21), 0.014, 0.14, HT.m("chrome"), Vector3.ZERO, -1.0, 8)
	# pipes up the wall
	for d in [-150.0, -147.0, -25.5]:
		var pipe := _at(ship, wall(d, -0.30, 0.05))
		HB.cyl(pipe, Vector3.ZERO, 0.022, 1.0, HT.m("brass"), Vector3.ZERO, -1.0, 10)
	# heater grille by the valve
	var grille := _at(ship, wall(-136.0, -0.90, 0.05))
	p["heater"] = HT.glow(Color(1.0, 0.35, 0.10), 0.0)
	HB.box(grille, Vector3(0, 0, -0.01), Vector3(0.36, 0.30, 0.02), p["heater"])
	for k in 6:
		HB.box(grille, Vector3(-0.15 + 0.06 * k, 0, 0.02), Vector3(0.022, 0.34, 0.03), HT.m("chrome"))
	# postcard of home, beside the window, and a mug that never stays put
	var card := _at(ship, wall(-117.0, 0.92, 0.02))
	card.rotation.x += 0.25
	var cm := StandardMaterial3D.new()
	cm.albedo_texture = _postcard()
	cm.roughness = 0.8
	var cq := QuadMesh.new()
	cq.size = Vector2(0.20, 0.14)
	_mesh(card, cq, cm, Vector3(0, 0, 0.012)).rotation.z = 0.08
	p["mug"] = Node3D.new()
	p["mug"].position = Vector3(0.72, 0.02, -0.72)
	ship.add_child(p["mug"])
	HB.cyl(p["mug"], Vector3.ZERO, 0.036, 0.085, HT.m("cherry"), Vector3.ZERO, 0.04)
	HB.cyl(p["mug"], Vector3(0, 0.041, 0), 0.034, 0.006, HT.m("black"))
	HB.torus(p["mug"], Vector3(0.05, 0, 0), 0.018, 0.028, HT.m("cherry"), Vector3(PI / 2, 0, 0))
	# light
	p["dome"] = HT.glow(Color(1.0, 0.78, 0.48), 1.5)
	HB.sph(ship, Vector3(0, 1.58, 0.1), 0.13, p["dome"], 0.45)
	HB.torus(ship, Vector3(0, 1.57, 0.1), 0.12, 0.17, HT.m("chrome"))
	p["cabin_light"] = HB.omni(ship, Vector3(0, 1.30, 0.15), Color(1.0, 0.76, 0.48), 0.6, 4.6)
	p["floor_light"] = HB.omni(ship, Vector3(-0.55, -0.45, 0.55), Color(1.0, 0.70, 0.42), 0.3, 2.2)
	p["dial_light"] = HB.omni(ship, Vector3(0, 0.02, -0.92), Color(1.0, 0.72, 0.40), 0.25, 1.3)
	p["scope_light"] = HB.omni(ship, Vector3(0, 0.45, -1.0), Color(0.30, 1.0, 0.60), 0.10, 1.6)
	# the four faults
	p["faults"] = {}
	for f in [["fan", RP.Fan, wall(172.0, 1.02, 0.11)], ["valve", RP.Valve, wall(-139.0, -0.42, 0.11)], ["cable", RP.Cable, wall(-37.0, -0.42, 0.05)]]:
		var n: Node3D = f[1].new()
		n.id = f[0]
		n.ship = ship
		n.transform = f[2]
		if f[0] == "fan":
			n.rotate_object_local(Vector3.RIGHT, 0.45)   # it hangs with the slope of the wall
		ship.add_child(n)
		n.build()
		p["faults"][f[0]] = n
	var gl: Node3D = RP.Glass.new()
	gl.id = "glass"
	gl.ship = ship
	gl.dial = p["dials"]["propellant"]
	gl.position = Vector3(-0.28, 0.03, 0.0)
	board.add_child(gl)
	gl.build()
	p["faults"]["glass"] = gl
	# the hand that does the mending: a work mitten
	var hand := Node3D.new()
	hand.visible = false
	ship.add_child(hand)
	var palm := HB.sph(hand, Vector3(0.0, -0.045, 0.02), 0.042, HT.m("cream_s"), 1.25)
	palm.scale.z = 0.6
	for k in 3:
		var fin := HB.sph(hand, Vector3(-0.024 + 0.024 * k, 0.012, 0.016), 0.015, HT.m("cream_s"), 2.2)
		fin.rotation.z = 0.12 * (1 - k)
	var th := HB.sph(hand, Vector3(0.045, -0.03, 0.016), 0.015, HT.m("cream_s"), 2.0)
	th.rotation.z = -0.8
	HB.torus(hand, Vector3(0, -0.10, 0.02), 0.028, 0.044, HT.m("cherry"))
	HB.cyl(hand, Vector3(0, -0.19, 0.035), 0.038, 0.17, HT.m("teal_s"), Vector3(0.12, 0, 0))
	# a little torch strapped to the wrist, for dark corners
	HB.omni(hand, Vector3(0.06, 0.12, 0.36), Color(1.0, 0.90, 0.72), 0.16, 1.2)
	p["hand"] = hand

static func _pad(parent: Node, at: Vector3, size: Vector3, rot: Vector3) -> void:
	var h := Node3D.new()
	h.position = at
	h.rotation = rot
	parent.add_child(h)
	HB.box(h, Vector3.ZERO, size - Vector3(0.04, 0.04, 0.04), HT.m("teal_s"))
	var along_y := size.y > size.x or size.y > size.z   # rolls of padding across
	var n := 5
	for k in n:
		var t := (float(k) + 0.5) / n - 0.5
		var len_ := size.x
		var c := CapsuleMesh.new()
		c.radius = (size.y if along_y else size.z) / n * 0.5
		c.height = len_
		var mi := _mesh(h, c, HT.m("teal_s"))
		mi.rotation.z = PI / 2
		if along_y:
			mi.position = Vector3(0, t * size.y, -size.z * 0.35)
		else:
			mi.position = Vector3(0, size.y * 0.30, t * size.z)

static var _card: ImageTexture
static func _postcard() -> ImageTexture:
	if _card == null:
		var img := Image.create(160, 112, false, Image.FORMAT_RGB8)
		for y in 112:
			for x in 160:
				var c := HT.CREAM
				if x > 5 and x < 154 and y > 5 and y < 106:
					c = Color(0.93, 0.55, 0.32).lerp(Color(0.20, 0.55, 0.62), clampf(1.0 - y / 80.0, 0.0, 1.0))   # evening sky
					if Vector2(x - 112, y - 62).length() < 17.0:
						c = Color(1.0, 0.86, 0.5)
					var hill := 74.0 + 9.0 * sin(x * 0.045) + 3.0 * sin(x * 0.13)
					if y > hill:
						c = Color(0.10, 0.36, 0.34)
					if y > 90.0 + 4.0 * sin(x * 0.05 + 2.0):
						c = Color(0.07, 0.24, 0.27)
					# a small house with one lit window
					if x > 40 and x < 62 and y > 64 and y < 82:
						c = HT.CREAM
					if y > 54 and y <= 64 and absf(x - 51.0) < (y - 53.0) * 1.4:
						c = HT.CHERRY
					if x > 47 and x < 54 and y > 69 and y < 76:
						c = HT.AMBER
				img.set_pixel(x, y, c)
		_card = ImageTexture.create_from_image(img)
	return _card

## Many small parts, few draws: everything under `root` that shares a theme material becomes one mesh. Subtrees in `stops` move or
## hide on their own and are left alone.
static func merge(root: Node3D, stops: Array) -> void:
	var by := {}
	var gone: Array[Node] = []
	_gather(root, Transform3D.IDENTITY, stops, by, gone)
	for mat in by:
		var st := SurfaceTool.new()
		for e in by[mat]:
			st.append_from(_indexed(e[0]), 0, e[1])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		root.add_child(mi)
	for n in gone:
		n.free()

static func _gather(n: Node, xf: Transform3D, stops: Array, by: Dictionary, gone: Array[Node]) -> void:
	for c in n.get_children():
		if not c is Node3D or stops.has(c):
			continue
		var here: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and c.get_child_count() == 0 and HT._mats.values().has(c.material_override):
			if not by.has(c.material_override):
				by[c.material_override] = []
			by[c.material_override].append([c.mesh, here])
			gone.append(c)
		else:
			_gather(c, here, stops, by, gone)

static var _index := {}
static func _indexed(m: Mesh) -> Mesh:   # append_from loses meshes without an index when others have one
	if (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as Variant) != null:
		return m
	if not _index.has(m):
		var st := SurfaceTool.new()
		st.create_from(m, 0)
		st.index()
		_index[m] = st.commit()
	return _index[m]
