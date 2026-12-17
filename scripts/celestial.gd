extends Node3D
## The world's big things: home planet (+atmosphere shell, clouds, launch complex), a moon, and the
## ringed gas giant. All positions are in "world" coords and shifted by the floating origin.

var home: MeshInstance3D
var clouds: MeshInstance3D
var shell: MeshInstance3D
var moon: MeshInstance3D
var giant_root: Node3D
var giant: MeshInstance3D
var giant_pos := Vector3.ZERO
var shell_mat: ShaderMaterial
var cloud_mat: ShaderMaterial
var mats_with_sun: Array[ShaderMaterial] = []

func _sh(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m

func _sphere(r: float, rad: int, rings: int) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = rad
	s.rings = rings
	return s

func build(game: Node) -> void:
	var R: float = game.PLANET_R
	var sun: Vector3 = game.SUN_DIR
	# ---- home planet ----
	home = MeshInstance3D.new()
	home.name = "Home"
	home.mesh = _sphere(R, 512, 256)
	home.material_override = _sh("res://shaders/planet.gdshader")
	home.position = game.PLANET_C0
	add_child(home)
	shell = MeshInstance3D.new()
	shell.mesh = _sphere(R * 1.17, 128, 64)
	shell_mat = _sh("res://shaders/atmosphere.gdshader")
	shell_mat.set_shader_parameter("sun_dir", sun)
	shell.material_override = shell_mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(shell)
	clouds = MeshInstance3D.new()
	clouds.mesh = _sphere(R + 1300.0, 256, 128)
	cloud_mat = _sh("res://shaders/clouds.gdshader")
	cloud_mat.set_shader_parameter("sun_dir", sun)
	clouds.material_override = cloud_mat
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(clouds)
	_build_pad()

	# ---- moon ----
	moon = MeshInstance3D.new()
	moon.mesh = _sphere(5000.0, 96, 48)
	moon.material_override = _sh("res://shaders/moon.gdshader")
	moon.position = game.PLANET_C0 + Vector3(90000, 120000, -70000)
	add_child(moon)

	# ---- the ringed giant ----
	giant_pos = game.GIANT_POS0
	giant_root = Node3D.new()
	giant_root.position = giant_pos
	giant_root.rotation = Vector3(deg_to_rad(18.0), 0.0, deg_to_rad(-24.0))
	add_child(giant_root)
	var GR: float = game.GIANT_R
	giant = MeshInstance3D.new()
	giant.mesh = _sphere(GR, 256, 128)
	giant.material_override = _sh("res://shaders/gasgiant.gdshader")
	giant_root.add_child(giant)
	var gshell := MeshInstance3D.new()
	gshell.mesh = _sphere(GR * 1.05, 96, 48)
	var gm := _sh("res://shaders/atmosphere.gdshader")
	gm.set_shader_parameter("sun_dir", sun)
	gm.set_shader_parameter("glow_color", Color(1.0, 0.75, 0.45))
	gm.set_shader_parameter("intensity", 1.4)
	gm.set_shader_parameter("power", 2.2)
	gshell.material_override = gm
	gshell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(gshell)
	var ring := MeshInstance3D.new()
	ring.mesh = _annulus(GR * 1.35, GR * 2.5, 192)
	ring.material_override = _sh("res://shaders/ring.gdshader")
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(ring)

func _annulus(r0: float, r1: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p00 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p01 := Vector3(cos(a0) * r1, 0, sin(a0) * r1)
		var p10 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var p11 := Vector3(cos(a1) * r1, 0, sin(a1) * r1)
		st.set_normal(Vector3.UP)
		for v in [[p00, 0.0], [p10, 0.0], [p01, 1.0], [p10, 0.0], [p11, 1.0], [p01, 1.0]]:
			st.set_uv(Vector2(v[1], 0))
			st.add_vertex(v[0])
	return st.commit()

func _mat(col: Color, metal := 0.0, rough := 0.6, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _build_pad() -> void:
	var pad := Node3D.new()
	pad.name = "LaunchComplex"
	home.add_child(pad)
	pad.position = Vector3(0, home.mesh.get_aabb().size.y * 0.5, 0)   # top pole of the planet mesh
	var cream := _mat(Color(0.93, 0.88, 0.76), 0.1, 0.7)
	var red := _mat(Color(0.8, 0.1, 0.12), 0.2, 0.5)
	var teal := _mat(Color(0.16, 0.62, 0.6), 0.2, 0.5)
	var chrome := _mat(Color(0.9, 0.93, 0.96), 1.0, 0.12)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 56.0
	cyl.bottom_radius = 58.0
	cyl.height = 2.4
	base.mesh = cyl
	base.material_override = cream
	base.position = Vector3(0, 0.0, 0)
	pad.add_child(base)
	var ringm := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 46.0
	rc.bottom_radius = 46.0
	rc.height = 2.5
	ringm.mesh = rc
	ringm.material_override = red
	pad.add_child(ringm)
	var inner := MeshInstance3D.new()
	var ic := CylinderMesh.new()
	ic.top_radius = 43.0
	ic.bottom_radius = 43.0
	ic.height = 2.55
	inner.mesh = ic
	inner.material_override = cream
	pad.add_child(inner)
	# starburst on the deck
	for k in 16:
		var a := TAU * k / 16.0
		var rr := 26.0 if k % 2 == 0 else 16.0
		var m := _box(pad, Vector3(2.4 if k % 2 == 0 else 1.6, 0.2, rr), Vector3(cos(a) * (rr * 0.5 + 6), 1.3, sin(a) * (rr * 0.5 + 6)), red if k % 2 == 0 else teal)
		m.rotation.y = -a + PI / 2.0
	# gantry tower
	var tower := Node3D.new()
	tower.position = Vector3(26, 1.2, 0)
	pad.add_child(tower)
	for sx in [-2.0, 2.0]:
		for sz in [-2.0, 2.0]:
			_box(tower, Vector3(0.7, 70, 0.7), Vector3(sx, 35, sz), chrome)
	for i in 14:
		var y := 5.0 + i * 5.0
		var m2 := red if i % 2 == 0 else cream
		_box(tower, Vector3(4.6, 0.5, 0.5), Vector3(0, y, 2), m2)
		_box(tower, Vector3(4.6, 0.5, 0.5), Vector3(0, y, -2), m2)
		_box(tower, Vector3(0.5, 0.5, 4.6), Vector3(2, y, 0), m2)
		_box(tower, Vector3(0.5, 0.5, 4.6), Vector3(-2, y, 0), m2)
	_box(tower, Vector3(14, 1.0, 1.2), Vector3(-8, 14, 0), cream)     # swing arm toward the ship
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.0
	sm.height = 6.0
	cap.mesh = sm
	cap.material_override = red
	cap.position = Vector3(0, 72, 0)
	tower.add_child(cap)
	# control saucer on a stalk
	var saucer := Node3D.new()
	saucer.position = Vector3(-60, 1.2, 28)
	pad.add_child(saucer)
	var stalk := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 2.5
	sc.bottom_radius = 4.0
	sc.height = 18.0
	stalk.mesh = sc
	stalk.material_override = chrome
	stalk.position.y = 9.0
	saucer.add_child(stalk)
	var disc := MeshInstance3D.new()
	var ds := SphereMesh.new()
	ds.radius = 14.0
	ds.height = 28.0
	disc.mesh = ds
	disc.scale = Vector3(1, 0.22, 1)
	disc.material_override = cream
	disc.position.y = 19.0
	saucer.add_child(disc)
	var win := MeshInstance3D.new()
	var wt := TorusMesh.new()
	wt.inner_radius = 12.6
	wt.outer_radius = 13.6
	win.mesh = wt
	win.material_override = _mat(Color(1.0, 0.85, 0.5), 0.0, 0.3, 2.0)
	win.position.y = 19.4
	win.scale = Vector3(1, 1.6, 1)
	saucer.add_child(win)
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 5.0
	dm.height = 10.0
	dome.mesh = dm
	dome.material_override = teal
	dome.position.y = 22.5
	saucer.add_child(dome)
	# fuel spheres
	for i in 3:
		var tank := Node3D.new()
		tank.position = Vector3(-30 + i * 16, 1.2, -52)
		pad.add_child(tank)
		var ts := MeshInstance3D.new()
		var tsm := SphereMesh.new()
		tsm.radius = 5.0
		tsm.height = 10.0
		ts.mesh = tsm
		ts.material_override = chrome
		ts.position.y = 9.0
		tank.add_child(ts)
		for lx in [-2.5, 2.5]:
			_box(tank, Vector3(0.6, 6, 0.6), Vector3(lx, 3, 0), red)
