extends RefCounted
## Mesh helpers: metre-UV boxes, arc slabs, round window plates, labels, lights.
const HT = preload("res://scripts/habitat/hab_theme.gd")
static var _box_cache := {}

static func _quad(st: SurfaceTool, p: Array, uv: Array, nrm: Array) -> void:
	var n: Vector3 = (nrm[0] + nrm[1] + nrm[2] + nrm[3]).normalized()
	var order := [0, 1, 2, 0, 2, 3]
	var gn: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	if gn.dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_normal(nrm[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var pts := [a, b, c]
	var uvs := [ua, ub, uc]
	var o := [0, 1, 2]
	if (b - a).cross(c - a).dot(n) > 0.0:
		o = [0, 2, 1]
	for i in o:
		st.set_normal(n)
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])

static func box_mesh(sz: Vector3) -> ArrayMesh:
	var key := "%.3f,%.3f,%.3f" % [sz.x, sz.y, sz.z]
	if _box_cache.has(key):
		return _box_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := sz * 0.5
	var faces := [[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
		[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
		[Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]
	for f in faces:
		var n: Vector3 = f[0]
		var uh: Vector3 = (f[1] as Vector3) * h
		var vh: Vector3 = (f[2] as Vector3) * h
		var c: Vector3 = n * h
		var w: float = absf(uh.x + uh.y + uh.z) * 2.0
		var hg: float = absf(vh.x + vh.y + vh.z) * 2.0
		_quad(st, [c - uh - vh, c + uh - vh, c + uh + vh, c - uh + vh], [Vector2(0, 0), Vector2(w, 0), Vector2(w, hg), Vector2(0, hg)], [n, n, n, n])
	var mesh := st.commit()
	_box_cache[key] = mesh
	return mesh

static func box(parent: Node, pos: Vector3, size: Vector3, mat: Material, rot_y := 0.0, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh(size)
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func cyl(parent: Node, pos: Vector3, r: float, h: float, mat: Material, rot := Vector3.ZERO, r2 := -1.0, seg := 24) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r if r2 < 0.0 else r2
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func sph(parent: Node, pos: Vector3, r: float, mat: Material, sy := 1.0) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3(1, sy, 1)
	parent.add_child(mi)
	return mi

static func torus(parent: Node, pos: Vector3, r_in: float, r_out: float, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 32
	tm.ring_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func P(r: float, a: float, y: float) -> Vector3:
	return Vector3(cos(a) * r, y, sin(a) * r)

## Closed slab between two radii, two heights and two angles. UVs in metres.
static func arc_slab(parent: Node, r0: float, r1: float, y0: float, y1: float, a0: float, a1: float, mat: Material, step_deg := 4.0, shadow := true) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(1, int(ceil(rad_to_deg(absf(a1 - a0)) / step_deg)))
	var rm := (r0 + r1) * 0.5
	for j in n:
		var t0: float = lerpf(a0, a1, float(j) / n)
		var t1: float = lerpf(a0, a1, float(j + 1) / n)
		var n0 := Vector3(cos(t0), 0, sin(t0))
		var n1 := Vector3(cos(t1), 0, sin(t1))
		_quad(st, [P(r1, t0, y0), P(r1, t1, y0), P(r1, t1, y1), P(r1, t0, y1)],
			[Vector2(t0 * r1, y0), Vector2(t1 * r1, y0), Vector2(t1 * r1, y1), Vector2(t0 * r1, y1)], [n0, n1, n1, n0])
		_quad(st, [P(r0, t0, y0), P(r0, t1, y0), P(r0, t1, y1), P(r0, t0, y1)],
			[Vector2(t0 * r0, y0), Vector2(t1 * r0, y0), Vector2(t1 * r0, y1), Vector2(t0 * r0, y1)], [-n0, -n1, -n1, -n0])
		_quad(st, [P(r0, t0, y1), P(r1, t0, y1), P(r1, t1, y1), P(r0, t1, y1)],
			[Vector2(t0 * rm, r0), Vector2(t0 * rm, r1), Vector2(t1 * rm, r1), Vector2(t1 * rm, r0)], [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		_quad(st, [P(r0, t0, y0), P(r1, t0, y0), P(r1, t1, y0), P(r0, t1, y0)],
			[Vector2(t0 * rm, r0), Vector2(t0 * rm, r1), Vector2(t1 * rm, r1), Vector2(t0 * rm, r0)], [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])
	for e in [a0, a1]:
		var tn := Vector3(-sin(e), 0, cos(e)) * (-1.0 if e == a0 else 1.0)
		_quad(st, [P(r0, e, y0), P(r1, e, y0), P(r1, e, y1), P(r0, e, y1)],
			[Vector2(r0, y0), Vector2(r1, y0), Vector2(r1, y1), Vector2(r0, y1)], [tn, tn, tn, tn])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Arc wall with rectangular openings. windows: [{a, hw, ys, ye}] (angles in rad, sorted).
static func arc_wall(parent: Node, r0: float, r1: float, y0: float, y1: float, a0: float, a1: float, mat: Material, windows: Array = []) -> void:
	var cur := a0
	for w in windows:
		var wa: float = w["a"]
		var hw: float = w["hw"]
		if wa - hw > cur + 0.001:
			arc_slab(parent, r0, r1, y0, y1, cur, wa - hw, mat)
		if float(w["ys"]) > y0:
			arc_slab(parent, r0, r1, y0, float(w["ys"]), wa - hw, wa + hw, mat)
		if float(w["ye"]) < y1:
			arc_slab(parent, r0, r1, float(w["ye"]), y1, wa - hw, wa + hw, mat)
		cur = wa + hw
	if a1 > cur + 0.001:
		arc_slab(parent, r0, r1, y0, y1, cur, a1, mat)

## Flat annulus plate in the XY plane facing +Z (used to turn square openings into round portholes).
static func plate_mesh(r_in: float, r_out: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var c0 := Vector3(cos(a0), sin(a0), 0)
		var c1 := Vector3(cos(a1), sin(a1), 0)
		var z := Vector3(0, 0, thick)
		_quad(st, [c0 * r_in + z, c0 * r_out + z, c1 * r_out + z, c1 * r_in + z], [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		_quad(st, [c0 * r_in, c0 * r_in + z, c1 * r_in + z, c1 * r_in], [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], [-c0, -c0, -c1, -c1])
		_quad(st, [c0 * r_out, c0 * r_out + z, c1 * r_out + z, c1 * r_out], [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], [c0, c0, c1, c1])
	return st.commit()

## Round porthole trim at `pos`, facing along `facing` (into the room). Covers a square opening of half-size r_hole*1.05.
static func porthole(parent: Node, pos: Vector3, facing: Vector3, r_hole := 0.5) -> void:
	var holder := Node3D.new()
	holder.position = pos
	var up := Vector3.UP
	var zb := facing.normalized()
	var xb := up.cross(zb).normalized()
	holder.basis = Basis(xb, zb.cross(xb), zb)
	parent.add_child(holder)
	var pm := MeshInstance3D.new()
	pm.mesh = plate_mesh(r_hole * 0.9, r_hole * 1.75, 0.07)
	pm.material_override = HT.m("teal_s")
	holder.add_child(pm)
	torus(holder, Vector3(0, 0, 0.06), r_hole * 0.82, r_hole * 1.0, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	for k in 8:
		var a := TAU * k / 8.0 + 0.2
		cyl(holder, Vector3(cos(a), sin(a), 0) * r_hole * 1.38 + Vector3(0, 0, 0.08), 0.03, 0.04, HT.m("chrome"), Vector3(PI / 2, 0, 0), -1.0, 8)

static func label(parent: Node, text: String, pos: Vector3, size := 0.12, col := HT.INK, rot := Vector3.ZERO, emissive := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = HT.font()
	l.pixel_size = 0.002 * size / 0.12
	l.font_size = 64
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation = rot
	l.shaded = not emissive
	l.double_sided = false
	parent.add_child(l)
	return l

static func omni(parent: Node, pos: Vector3, col: Color, energy: float, rng: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadow
	parent.add_child(l)
	return l
