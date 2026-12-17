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
var giant_mat: ShaderMaterial
var ring_mat: ShaderMaterial
var home_mat: ShaderMaterial
var gshell_mat: ShaderMaterial
const Spaceport = preload("res://scripts/spaceport.gd")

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
	home_mat = _sh("res://shaders/planet.gdshader")
	home.material_override = home_mat
	home_mat.set_shader_parameter("sun_dir", sun)
	home.position = game.PLANET_C0
	add_child(home)
	shell = MeshInstance3D.new()
	shell.mesh = _sphere((R + 9500.0) * 1.002, 160, 80)
	shell_mat = _sh("res://shaders/atmosphere.gdshader")
	shell_mat.set_shader_parameter("sun_dir", sun)
	shell_mat.set_shader_parameter("planet_r", R)
	shell_mat.set_shader_parameter("atmo_r", R + 9500.0)
	shell_mat.set_shader_parameter("scale_h", 1700.0)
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
	giant_mat = _sh("res://shaders/gasgiant.gdshader")
	giant_mat.set_shader_parameter("planet_r", GR)
	giant.material_override = giant_mat
	giant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(giant)
	var gshell := MeshInstance3D.new()
	gshell.mesh = _sphere((GR + 9000.0) * 1.002, 128, 64)
	var gm := _sh("res://shaders/atmosphere.gdshader")
	gm.set_shader_parameter("sun_dir", sun)
	gm.set_shader_parameter("planet_r", GR)
	gm.set_shader_parameter("atmo_r", GR + 9000.0)
	gm.set_shader_parameter("scale_h", 2600.0)
	gm.set_shader_parameter("color_day", Color(1.0, 0.72, 0.42))
	gm.set_shader_parameter("color_dusk", Color(1.0, 0.35, 0.25))
	gm.set_shader_parameter("intensity", 0.9)
	gshell_mat = gm
	gshell.material_override = gm
	gshell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(gshell)
	var ring := MeshInstance3D.new()
	ring.mesh = _annulus(GR * 1.35, GR * 2.5, 192)
	ring_mat = _sh("res://shaders/ring.gdshader")
	ring_mat.set_shader_parameter("planet_r", GR)
	ring.material_override = ring_mat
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

func _build_pad() -> void:
	var pad := Node3D.new()
	pad.name = "LaunchComplex"
	home.add_child(pad)
	pad.position = Vector3(0, home.mesh.get_aabb().size.y * 0.5, 0)   # top pole of the planet mesh
	Spaceport.build(pad)

## Per-frame: keep sun-dependent shader params in each body's local frame.
func update_sun(sun: Vector3, atmo := 0.0) -> void:
	var dim := 1.0 - 0.92 * atmo
	giant_root.visible = atmo < 0.6
	giant_mat.set_shader_parameter("dim", dim)
	ring_mat.set_shader_parameter("dim", dim)
	gshell_mat.set_shader_parameter("visibility", dim)
	var s := sun.normalized()
	var l := giant_root.global_basis.inverse() * s
	giant_mat.set_shader_parameter("sun_local", l)
	ring_mat.set_shader_parameter("sun_local", l)
	home_mat.set_shader_parameter("sun_dir", s)
	shell_mat.set_shader_parameter("sun_dir", s)
	cloud_mat.set_shader_parameter("sun_dir", s)
	gshell_mat.set_shader_parameter("sun_dir", s)
