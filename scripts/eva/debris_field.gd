extends Node3D
## The ring debris field around Station Tomorrow. Near chunks are individual nodes (minable, tumbling,
## drifting); far ones are MultiMeshes plus a few huge distant moonlets for scale. Deterministic from a
## seed so every co-op player sees the same field. Local frame = giant ring plane (XZ), Y = ring normal.
const Pod = preload("res://scripts/eva/pod_builder.gd")
const SD = preload("res://scripts/sim/sim_data.gd")

const WEIGHTS := {"ice_chunk": 0.34, "iron_rock": 0.2, "carbon_rock": 0.14, "silicate_dust": 0.08,
	"wreck_hull": 0.1, "wreck_electronics": 0.05, "comet_core": 0.04}

var chunks: Array = []
var rock_meshes: Array = []
var mats := {}
var rng := RandomNumberGenerator.new()
var far_root: Node3D

static func rock_mesh(seed_: int, rough: float) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.9
	n.fractal_octaves = 3
	var t := (1.0 + sqrt(5.0)) / 2.0
	var vs: Array[Vector3] = []
	for v in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		vs.append(Vector3(v[0], v[1], v[2]).normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array[Vector3] = []
	for f in faces:
		tris.append_array([vs[f[0]], vs[f[1]], vs[f[2]]])
	for _s in 2:
		var nt: Array[Vector3] = []
		for i in range(0, tris.size(), 3):
			var a := tris[i]
			var b := tris[i + 1]
			var c := tris[i + 2]
			var ab := ((a + b) * 0.5).normalized()
			var bc := ((b + c) * 0.5).normalized()
			var ca := ((c + a) * 0.5).normalized()
			nt.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
		tris = nt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, tris.size(), 3):
		for k in [2, 1, 0]:   # Godot front faces are clockwise
			var v: Vector3 = tris[i + k]
			var d := 1.0 + n.get_noise_3dv(v * 1.6) * rough + n.get_noise_3dv(v * 5.0) * rough * 0.25
			st.add_vertex(v * d)
	st.generate_normals()
	return st.commit()

func _tex() -> NoiseTexture2D:
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.04
	nz.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = nz
	t.seamless = true
	t.width = 256
	t.height = 256
	return t

func _rmat(c: Color, rough: float, metal: float, emis := Color.BLACK, e := 0.0) -> StandardMaterial3D:
	var m := Pod.mat(c, metal, rough, emis, e)
	m.albedo_texture = _tex()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.12
	return m

## Zone index (0 shallows, 1 mid ring, 2 deep) for a distance from the station, from data/eva.json.
static func zone_of(r: float) -> int:
	var zs: Array = SD.eva().get("zones", [])
	for i in zs.size():
		if r < float(zs[i]["max"]):
			return i
	return maxi(0, zs.size() - 1)

func build(seed_: int, near: int, spawn: Vector3, fwd: Vector3) -> void:
	rng.seed = seed_
	for i in 8:
		rock_meshes.append(rock_mesh(seed_ + i * 31, 0.28 if i < 5 else 0.18))
	mats = {
		"ice_chunk": _rmat(Color(0.78, 0.92, 1.0), 0.22, 0.0, Color(0.12, 0.22, 0.32), 0.5),
		"iron_rock": _rmat(Color(0.55, 0.42, 0.35), 0.85, 0.35),
		"carbon_rock": _rmat(Color(0.22, 0.22, 0.25), 0.9, 0.1, Color(0.02, 0.02, 0.04), 0.4),
		"silicate_dust": _rmat(Color(0.85, 0.76, 0.58), 0.6, 0.0, Color(0.15, 0.12, 0.08), 0.3),
		"comet_core": _rmat(Color(0.9, 0.95, 1.0), 0.3, 0.0, Color(0.3, 0.7, 0.9), 1.0),
	}
	for i in near:
		var id := "ice_chunk"
		var p: Vector3
		if i < 7:   # starter chunks right in front of the player
			p = spawn + fwd * rng.randf_range(30.0, 85.0) + Vector3(rng.randf_range(-18, 18), rng.randf_range(-10, 10), rng.randf_range(-18, 18))
			id = "ice_chunk" if i < 4 else ("iron_rock" if i < 6 else "wreck_hull")
		else:
			var r := 90.0 + 1000.0 * pow(rng.randf(), 0.9)
			var a := rng.randf() * TAU
			p = Vector3(cos(a) * r, rng.randfn(0, 30.0 + r * 0.04), sin(a) * r)
			id = _pick_type(zone_of(r))
		_add_chunk(i, id, p, spawn)
	var n := near
	# oxygen caches: a few near home, more scattered out along the ring (the lifeline of deep trips)
	for k in 12:
		var cp: Vector3
		if k == 0:
			cp = spawn + fwd * 38.0 + Vector3(5, 3, 4)
		else:
			var r2 := 120.0 + 900.0 * rng.randf()
			var a2 := rng.randf() * TAU
			cp = Vector3(cos(a2) * r2, rng.randfn(0, 40), sin(a2) * r2)
		_add_cache(n, cp)
		n += 1
	_add_derelict_satellite(n, Vector3(180, 25, -260))
	_build_far()

func _pick_type(zone: int) -> String:
	var w: Dictionary = SD.eva()["zones"][zone]["weights"]
	var tot := 0.0
	for k in w:
		tot += float(w[k])
	var r := rng.randf() * tot
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "ice_chunk"

## Which blueprint a wreck holds: tier follows the zone (deeper = rarer), picked from data/recipes.json "bp" entries.
func _pick_blueprint(zone: int) -> String:
	var pool: Array = []
	var rt: Dictionary = SD.recipes_table().get("recipes", {})
	for id in rt:
		var bp: Dictionary = rt[id].get("bp", {})
		if bp.is_empty():
			continue
		var tier: int = int(bp["tier"])
		if tier <= zone + 1:
			pool.append([id, 3.0 if tier == zone + 1 else 1.0])
	if pool.is_empty():
		return ""
	var tot := 0.0
	for e in pool:
		tot += float(e[1])
	var r := rng.randf() * tot
	for e in pool:
		r -= float(e[1])
		if r <= 0.0:
			return str(e[0])
	return str(pool[0][0])

func _add_cache(i: int, p: Vector3) -> void:
	var root := Node3D.new()
	var steel := Pod.mat(Color(0.7, 0.74, 0.78), 0.9, 0.25)
	var teal := Pod.mat(Color(0.2, 0.8, 0.75), 0.2, 0.4, Color(0.3, 1.0, 0.9), 2.5)
	Pod.part(root, Pod.cyl(0.35, 0.35, 1.3), steel, Vector3.ZERO, Vector3(90, 0, 0))
	Pod.part(root, Pod.sphere(0.35), steel, Vector3(0, 0, 0.65))
	Pod.part(root, Pod.sphere(0.35), steel, Vector3(0, 0, -0.65))
	var band := TorusMesh.new()
	band.inner_radius = 0.3
	band.outer_radius = 0.38
	Pod.part(root, band, teal, Vector3.ZERO, Vector3(90, 0, 0))
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 1.0, 0.9)
	l.light_energy = 1.2
	l.omni_range = 9.0
	root.add_child(l)
	root.position = p
	root.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	add_child(root)
	chunks.append({"i": i, "id": "o2_cache", "node": root, "base": p, "vel": Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)),
		"axis": Vector3(0.3, 1, 0.2).normalized(), "spin": 0.3, "rad": 1.1, "scale0": Vector3.ONE, "units": 0, "prog": 0.0, "alive": true,
		"name": "Oxygen Canister Cache", "shake": 0.0, "zone": zone_of(p.length())})

func _add_chunk(i: int, id: String, p: Vector3, _spawn: Vector3) -> void:
	var rad := rng.randf_range(2.2, 6.5)
	if rng.randf() < 0.12:
		rad = rng.randf_range(9.0, 16.0)
	var node: Node3D
	var nm := ""
	if id == "deep_vault":
		node = _build_vault()
		rad = 3.6
		nm = "Sealed Vault"
	elif id == "wreck_hull" or id == "wreck_electronics":
		node = _build_wreck(id == "wreck_electronics")
		rad = 4.0
		nm = "Wrecked Hull Plate" if id == "wreck_hull" else "Wrecked Control Bay"
		node.scale = Vector3.ONE * rng.randf_range(0.8, 1.5)
		rad *= node.scale.x
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = rock_meshes[rng.randi() % rock_meshes.size()]
		mi.material_override = mats[id]
		mi.scale = Vector3(rad, rad * rng.randf_range(0.6, 1.0), rad * rng.randf_range(0.7, 1.2))
		node = mi
	node.position = p
	node.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	add_child(node)
	var ax := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	chunks.append({"i": i, "id": id, "node": node, "base": p,
		"vel": Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.2), rng.randf_range(-1, 1)) * 0.8,
		"axis": ax, "spin": rng.randf_range(0.02, 0.18), "rad": rad, "scale0": node.scale,
		"units": 1 if rad < 4.0 else (2 if rad < 8.0 else 3), "prog": 0.0, "alive": true,
		"name": nm, "shake": 0.0, "zone": zone_of(p.length()),
		"bp": _pick_blueprint(zone_of(p.length())) if (id.begins_with("wreck") or id == "deep_vault") else ""})

func _build_vault() -> Node3D:
	var root := Node3D.new()
	var steel := Pod.mat(Color(0.35, 0.37, 0.42), 0.9, 0.35)
	var cherry := Pod.mat(Color(0.7, 0.1, 0.12), 0.4, 0.5)
	var glow := Pod.mat(Color(0.3, 1.0, 0.9), 0, 0.4, Color(0.3, 1.0, 0.9), 4.0)
	var bx := BoxMesh.new()
	bx.size = Vector3(4.4, 3.0, 3.4)
	Pod.part(root, bx, steel)
	for k in 3:
		var sb := BoxMesh.new()
		sb.size = Vector3(4.5, 0.25, 3.5)
		Pod.part(root, sb, cherry, Vector3(0, -1.0 + k * 1.0, 0))
	Pod.part(root, Pod.sphere(0.5), glow, Vector3(0, 0, -1.8))
	var l := OmniLight3D.new()
	l.light_color = Color(0.3, 1.0, 0.9)
	l.light_energy = 2.5
	l.omni_range = 40.0
	root.add_child(l)
	return root

func _build_wreck(electronics: bool) -> Node3D:
	var root := Node3D.new()
	var cream := Pod.mat(Color(0.85, 0.8, 0.68), 0.6, 0.45)
	var cherry := Pod.mat(Color(0.7, 0.1, 0.12), 0.4, 0.5)
	var steel := Pod.mat(Color(0.45, 0.47, 0.5), 0.85, 0.4)
	if electronics:
		var bx := BoxMesh.new()
		bx.size = Vector3(3.4, 2.2, 2.6)
		Pod.part(root, bx, steel)
		for k in 5:
			var glow := Pod.mat(Color(1, 0.7, 0.3), 0, 0.5, Color(1.0, 0.65, 0.2) if k % 2 == 0 else Color(0.3, 1.0, 0.9), 2.5)
			Pod.part(root, Pod.cyl(0.14, 0.14, 1.8), glow, Vector3(-1.2 + k * 0.6, 1.2, 0.0), Vector3(90, 0, 0))
		var dish := SphereMesh.new()
		dish.radius = 1.4
		dish.height = 1.4
		Pod.part(root, dish, cream, Vector3(0, 0.4, -1.9), Vector3(-70, 0, 0))
	else:
		for k in 4:
			var bx := BoxMesh.new()
			bx.size = Vector3(rng.randf_range(3.0, 5.5), 0.22, rng.randf_range(2.0, 3.5))
			Pod.part(root, bx, cream if k % 2 == 0 else cherry, Vector3(rng.randf_range(-2, 2), rng.randf_range(-1, 1), rng.randf_range(-2, 2)),
				Vector3(rng.randf_range(-25, 25), rng.randf_range(0, 360), rng.randf_range(-25, 25)))
		Pod.between(root, Vector3(-3, -1, 0), Vector3(2.5, 1.5, 1), 0.12, steel)
		Pod.between(root, Vector3(0, 1.5, -2), Vector3(1, -1, 2.5), 0.1, steel)
	return root

func _add_derelict_satellite(i: int, p: Vector3) -> void:
	var root := Node3D.new()
	var chrome := Pod.mat(Color(0.8, 0.82, 0.86), 1.0, 0.15)
	Pod.part(root, Pod.sphere(3.2), chrome)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		var d := Vector3(cos(a) * 0.7, 0.3 + (k % 2) * 0.3, sin(a) * 0.7).normalized()
		Pod.between(root, d * 3.0, d * 18.0, 0.07, chrome)
		Pod.part(root, Pod.sphere(0.2), Pod.mat(Color(0.9, 0.1, 0.15)), d * 18.0)
	Pod.part(root, Pod.sphere(0.5), Pod.mat(Color(0.2, 0.9, 0.8), 0, 0.4, Color(0.2, 1, 0.9), 3.0), Vector3(0, 3.1, 0))
	root.position = p
	add_child(root)
	chunks.append({"i": i, "id": "wreck_electronics", "node": root, "base": p, "vel": Vector3(0.1, 0, 0.05), "axis": Vector3(0.3, 1, 0.2).normalized(),
		"spin": 0.05, "rad": 5.5, "scale0": Vector3.ONE, "units": 3, "prog": 0.0, "alive": true,
		"name": "Derelict Satellite", "shake": 0.0, "zone": 1, "bp": _pick_blueprint(1)})

func _build_far() -> void:
	far_root = Node3D.new()
	add_child(far_root)
	var fm := StandardMaterial3D.new()
	fm.vertex_color_use_as_albedo = true
	fm.roughness = 0.8
	fm.emission_enabled = true
	fm.emission = Color(0.1, 0.12, 0.16)
	for v in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = rock_meshes[5 + v]
		mm.instance_count = 600
		for i in 600:
			var r := 150.0 + 4200.0 * pow(rng.randf(), 0.6)
			var a := rng.randf() * TAU
			var s := rng.randf_range(1.2, 6.0) * (1.0 + 4.0 * pow(rng.randf(), 6.0))
			var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.6, 1.0), s))
			mm.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, rng.randfn(0, 1) * (30.0 + r * 0.03), sin(a) * r)))
			var k := rng.randf()
			mm.set_instance_color(i, Color(0.75, 0.88, 1.0) if k < 0.45 else (Color(0.5, 0.4, 0.34) if k < 0.8 else Color(0.2, 0.2, 0.23)))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = fm
		inst.custom_aabb = AABB(Vector3(-6000, -800, -6000), Vector3(12000, 1600, 12000))
		far_root.add_child(inst)
	for i in 10:   # distant moonlets
		var a := rng.randf() * TAU
		var r := rng.randf_range(2500.0, 7000.0)
		var mi := MeshInstance3D.new()
		mi.mesh = rock_meshes[i % 5]
		mi.material_override = mats["ice_chunk" if i % 2 == 0 else "iron_rock"]
		var s := rng.randf_range(50.0, 130.0)
		mi.scale = Vector3(s, s * 0.7, s * 0.9)
		mi.position = Vector3(cos(a) * r, rng.randf_range(-200, 200), sin(a) * r)
		far_root.add_child(mi)

func make_pebble(id: String, rad: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = rock_meshes[rng.randi() % 5]
	mi.material_override = mats[id]
	mi.scale = Vector3.ONE * rad
	return mi

func update(t: float, dt: float) -> void:
	far_root.rotation.y = t * 0.0003
	for c in chunks:
		if not c["alive"]:
			continue
		var n: Node3D = c["node"]
		var sh: float = c["shake"]
		c["shake"] = maxf(0.0, sh - dt * 2.0)
		n.position = c["base"] + c["vel"] * t + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * sh * 0.5
		n.rotate(c["axis"], c["spin"] * dt)
		n.scale = (c["scale0"] as Vector3) * lerpf(1.0, 0.4, c["prog"])

func remove_chunk(c: Dictionary) -> void:
	c["alive"] = false
	(c["node"] as Node3D).visible = false
