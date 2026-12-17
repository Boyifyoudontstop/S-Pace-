extends RefCounted
## Builds the retro rocket procedurally: chrome fuselage (lathe), cherry nose, cream/teal bands,
## swept Googie fins with glowing pods, portholes, ring-gothic collars, engine flame.
## Model space: nose = -Z (Godot forward), length ~14.4 m.

const SEGS := 56
const PROFILE := [
	[0.0, 7.2], [0.25, 6.9], [0.7, 6.0], [1.15, 4.8], [1.5, 3.2], [1.72, 1.5], [1.8, 0.0],
	[1.78, -2.5], [1.65, -4.8], [1.35, -6.0], [1.55, -6.45], [1.25, -7.0],
]

static func radius_at(y: float) -> float:
	for i in PROFILE.size() - 1:
		var a: Array = PROFILE[i]
		var b: Array = PROFILE[i + 1]
		if y <= a[1] and y >= b[1]:
			var t: float = (y - b[1]) / maxf(a[1] - b[1], 0.0001)
			return lerpf(b[0], a[0], t)
	return 0.0

static func _lathe(y0: float, y1: float, steps: int, scale: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps + 1:
		var y: float = lerpf(y0, y1, float(i) / steps)
		var r: float = radius_at(y) * scale
		var dr: float = (radius_at(y + 0.05) - radius_at(y - 0.05)) / 0.1 * scale
		for j in SEGS + 1:
			var ph: float = TAU * float(j) / SEGS
			var c := cos(ph)
			var s := sin(ph)
			st.set_normal(Vector3(c, -dr, s).normalized())
			st.set_uv(Vector2(float(j) / SEGS, float(i) / steps))
			st.add_vertex(Vector3(r * c, y, r * s))
	for i in steps:
		for j in SEGS:
			var a := i * (SEGS + 1) + j
			var b := a + 1
			var c2 := a + SEGS + 1
			var d := c2 + 1
			st.add_index(a); st.add_index(c2); st.add_index(b)
			st.add_index(b); st.add_index(c2); st.add_index(d)
	return st.commit()

static func _prism(pts: Array, t: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in range(1, n - 1):
		# +Z face
		st.add_vertex(Vector3(pts[0].x, pts[0].y, t))
		st.add_vertex(Vector3(pts[i + 1].x, pts[i + 1].y, t))
		st.add_vertex(Vector3(pts[i].x, pts[i].y, t))
		# -Z face
		st.add_vertex(Vector3(pts[0].x, pts[0].y, -t))
		st.add_vertex(Vector3(pts[i].x, pts[i].y, -t))
		st.add_vertex(Vector3(pts[i + 1].x, pts[i + 1].y, -t))
	for i in n:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[(i + 1) % n]
		var A := Vector3(p.x, p.y, t)
		var B := Vector3(q.x, q.y, t)
		var C := Vector3(q.x, q.y, -t)
		var D := Vector3(p.x, p.y, -t)
		st.add_vertex(A); st.add_vertex(B); st.add_vertex(C)
		st.add_vertex(A); st.add_vertex(C); st.add_vertex(D)
	st.generate_normals()
	return st.commit()

static func _mat(col: Color, metal: float, rough: float, clearcoat := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.1
	return m

static func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m

static func _inst(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, nm := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if nm != "":
		mi.name = nm
	parent.add_child(mi)
	return mi

## Returns the visual root. Children named "Flame" (Node3D, scaled along -Z... see below) and "EngineLight".
static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "ShipVisual"
	var body := Node3D.new()           # built along +Y, then laid down so nose = -Z
	body.name = "Body"
	body.rotation.x = -PI / 2.0
	root.add_child(body)

	var chrome := _mat(Color(0.97, 0.97, 0.99), 0.55, 0.22)
	var cream := _mat(Color(0.96, 0.9, 0.76), 0.3, 0.32, 0.6)
	var cherry := _mat(Color(0.78, 0.08, 0.12), 0.4, 0.22, 1.0)
	var teal := _mat(Color(0.14, 0.62, 0.6), 0.5, 0.25, 0.8)
	var glass := _glow(Color(1.0, 0.82, 0.45), 1.8)
	var podglow := _glow(Color(0.45, 0.95, 0.85), 1.1)

	_inst(body, _lathe(7.2, -7.0, 90, 1.0), chrome, Vector3.ZERO, "Fuselage")
	_inst(body, _lathe(7.2, 4.3, 24, 1.012), cherry)               # cherry nose cone
	_inst(body, _lathe(1.1, 0.35, 8, 1.012), cream)                # cream band
	_inst(body, _lathe(-0.5, -1.0, 6, 1.012), teal)                # teal pinstripe
	_inst(body, _lathe(-4.4, -5.6, 10, 1.012), cherry)             # tail band

	# ray-gun gothic collars
	for y in [4.3, -1.6, -3.4]:
		var r := radius_at(y) * 1.012
		var tor := TorusMesh.new()
		tor.inner_radius = r - 0.07
		tor.outer_radius = r + 0.09
		tor.rings = 48
		tor.ring_segments = 10
		_inst(body, tor, chrome, Vector3(0, y, 0))

	# portholes (both sides)
	for y in [3.0, 1.9, -2.3]:
		for sgn in [-1.0, 1.0]:
			var r2 := radius_at(y)
			var holder := Node3D.new()
			holder.position = Vector3(sgn * r2 * 0.985, y, 0)
			holder.rotation.z = -sgn * PI / 2.0
			body.add_child(holder)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.33
			rim.outer_radius = 0.5
			rim.rings = 24
			rim.ring_segments = 8
			_inst(holder, rim, chrome)
			var disc := CylinderMesh.new()
			disc.top_radius = 0.36
			disc.bottom_radius = 0.36
			disc.height = 0.12
			_inst(holder, disc, glass, Vector3(0, 0.02, 0))

	# swept fins
	var fin_pts := [Vector2(1.5, -1.6), Vector2(4.0, -6.0), Vector2(4.4, -7.7), Vector2(1.5, -6.9)]
	var fin_mesh := _prism(fin_pts, 0.1)
	var pod := SphereMesh.new()
	pod.radius = 0.3
	pod.height = 1.1
	for k in 4:
		var pivot := Node3D.new()
		pivot.rotation.y = k * PI / 2.0 + PI / 4.0
		body.add_child(pivot)
		_inst(pivot, fin_mesh, cherry)
		var p := _inst(pivot, pod, podglow, Vector3(4.3, -7.2, 0))
		p.scale = Vector3(1.0, 1.0, 1.0)
		var trim := _prism([Vector2(1.5, -2.0), Vector2(3.6, -5.9), Vector2(3.7, -6.1), Vector2(1.5, -2.4)], 0.13)
		_inst(pivot, trim, cream)

	# engine nozzle glow ring
	var ring := TorusMesh.new()
	ring.inner_radius = 0.95
	ring.outer_radius = 1.2
	ring.rings = 32
	ring.ring_segments = 8
	_inst(body, ring, podglow, Vector3(0, -6.95, 0))

	# flame (cone pointing away from the nose)
	var flame := Node3D.new()
	flame.name = "Flame"
	flame.position = Vector3(0, -7.0, 0)
	body.add_child(flame)
	var outer := CylinderMesh.new()
	outer.top_radius = 1.05
	outer.bottom_radius = 0.0
	outer.height = 1.0
	outer.radial_segments = 24
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.albedo_color = Color(1.0, 0.5, 0.15, 0.55)
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var o := _inst(flame, outer, fm, Vector3(0, -0.5, 0), "Outer")
	var inner := CylinderMesh.new()
	inner.top_radius = 0.6
	inner.bottom_radius = 0.0
	inner.height = 0.7
	inner.radial_segments = 24
	var im := fm.duplicate() as StandardMaterial3D
	im.albedo_color = Color(1.0, 0.92, 0.7, 0.8)
	_inst(flame, inner, im, Vector3(0, -0.35, 0), "Inner")
	var light := OmniLight3D.new()
	light.name = "EngineLight"
	light.light_color = Color(1.0, 0.65, 0.3)
	light.omni_range = 60.0
	light.light_energy = 0.0
	light.position = Vector3(0, -9.0, 0)
	body.add_child(light)
	return root
