extends Node3D
## Everything outside the windows: starry sky, the close-orbit moon beneath, the sun, and Saturnia with her rings.
## The station orbits the moon in the ring plane, so the sky (stars, sun, Saturnia) turns about the X axis once per
## orbit (Sim orbit period): Saturnia and the sun rise over the moon's limb and set again.
const SS = preload("res://scripts/sim/station_state.gd")

const MOON_R := 4000.0
const MOON_C := Vector3(0, -4650.0, 0)
const SAT_R := 9000.0
const SAT_DIST := 46000.0
const RING_ELEV := 21.0       ## degrees the station sits above the ring plane
const RING_ROLL := -24.0      ## tilt of the ring ellipse on screen

var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var sky_root: Node3D
var giant_root: Node3D
var ring_mat: ShaderMaterial
var giant_mat: ShaderMaterial
var psi := 0.0
var phase_offset := 0.0       ## shifts the orbit (captures)
var _sun0 := Vector3(0.6, -0.3, -0.7).normalized()   ## sky-frame sun: lights Saturnia as a gibbous disc
var sun_energy := 2.4
var derelict: Node3D

func build() -> void:
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("sun_dir", _sun0)
	sky_mat.set_shader_parameter("atmosphere", 0.0)
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.62)
	env.ambient_light_energy = 0.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.4
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 1.0)
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.05

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.5
	add_child(sun)

	# the moon below
	var mm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = MOON_R
	sm.height = MOON_R * 2.0
	sm.radial_segments = 192
	sm.rings = 96
	mm.mesh = sm
	var ms := ShaderMaterial.new()
	ms.shader = load("res://shaders/hab_moon.gdshader")
	mm.material_override = ms
	mm.position = MOON_C
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mm)

	sky_root = Node3D.new()
	add_child(sky_root)
	# Saturnia: starts low on the -Z horizon, climbing as the station swings round
	var w0 := Vector3(0.12, 0.2, -0.97).normalized()
	var c0 := Basis(Vector3.RIGHT, deg_to_rad(135.0)) * w0 * SAT_DIST
	giant_root = Node3D.new()
	giant_root.position = c0
	sky_root.add_child(giant_root)
	# ring axis: station sits RING_ELEV above the ring plane; ellipse rolled on screen (computed in world at t=0)
	var ch := w0
	var up_p := (Vector3.UP - ch * ch.dot(Vector3.UP)).normalized()
	var n_w := (up_p * cos(deg_to_rad(RING_ELEV)) - ch * sin(deg_to_rad(RING_ELEV))).normalized()
	n_w = n_w.rotated(ch, deg_to_rad(RING_ROLL))
	var n := Basis(Vector3.RIGHT, deg_to_rad(135.0)) * n_w
	var xb := n.cross(Vector3(0, 0, 1)).normalized()
	giant_root.basis = Basis(xb, n, xb.cross(n))
	var g := MeshInstance3D.new()
	var gs := SphereMesh.new()
	gs.radius = SAT_R
	gs.height = SAT_R * 2.0
	gs.radial_segments = 256
	gs.rings = 128
	g.mesh = gs
	giant_mat = _sh("res://shaders/gasgiant.gdshader")
	giant_mat.set_shader_parameter("planet_r", SAT_R)
	g.material_override = giant_mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(g)
	var shell := MeshInstance3D.new()
	var ss := SphereMesh.new()
	ss.radius = (SAT_R + 700.0) * 1.002
	ss.height = ss.radius * 2.0
	ss.radial_segments = 128
	ss.rings = 64
	shell.mesh = ss
	var am := _sh("res://shaders/atmosphere.gdshader")
	am.set_shader_parameter("planet_r", SAT_R)
	am.set_shader_parameter("atmo_r", SAT_R + 700.0)
	am.set_shader_parameter("scale_h", 200.0)
	am.set_shader_parameter("color_day", Color(1.0, 0.72, 0.42))
	am.set_shader_parameter("color_dusk", Color(1.0, 0.35, 0.25))
	am.set_shader_parameter("intensity", 0.9)
	shell.material_override = am
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(shell)
	var ring := MeshInstance3D.new()
	ring.mesh = _annulus(SAT_R * 1.35, SAT_R * 2.5, 256)
	ring_mat = _sh("res://shaders/ring.gdshader")
	ring_mat.set_shader_parameter("planet_r", SAT_R)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	giant_root.add_child(ring)
	_build_derelict()
	set_time(0.0)

func _sh(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m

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

func _build_derelict() -> void:
	derelict = Node3D.new()
	derelict.visible = false
	add_child(derelict)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.52, 0.5)
	m.metallic = 0.8
	m.roughness = 0.5
	for i in 5:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(14, 3, 3) * (1.0 + i * 0.3) if i == 0 else Vector3(4, 1, 6) * (1.0 + i * 0.2)
		mi.mesh = b
		mi.material_override = m
		mi.position = Vector3(i * 9 - 18, sin(i) * 3, cos(i * 2.0) * 4)
		mi.rotation = Vector3(i * 0.4, i * 0.9, 0)
		derelict.add_child(mi)
	derelict.position = Vector3(-900, 150, -400)

## Sun direction in world (toward the sun).
func sun_world() -> Vector3:
	return Basis(Vector3.RIGHT, psi) * _sun0

func set_time(sim_time: float) -> void:
	var p := fposmod(sim_time / SS.ORBIT_PERIOD + phase_offset, 1.0)
	psi = p * TAU - deg_to_rad(135.0)
	sky_root.rotation.x = psi
	env.sky_rotation = Vector3(psi, 0, 0)
	var sd := sun_world()
	sun.look_at_from_position(Vector3.ZERO, -sd, Vector3.UP if absf(sd.y) < 0.95 else Vector3.RIGHT)
	# eclipse: the moon covers the sun when it lies within the moon's disc around nadir
	var hidden := (-sd.y) > 0.494
	sun.visible = not hidden
	var l: Vector3 = (sky_root.basis * giant_root.basis).inverse() * sd
	giant_mat.set_shader_parameter("sun_local", l)
	ring_mat.set_shader_parameter("sun_local", l)
	if derelict.visible:
		derelict.rotation.y += 0.002
