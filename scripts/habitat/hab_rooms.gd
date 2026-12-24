extends RefCounted
## Contents of the eight module rooms. Everything in room-local coordinates (x across, z deep, y up).
const HT = preload("res://scripts/habitat/hab_theme.gd")
const HB = preload("res://scripts/habitat/hab_build.gd")

static func _node(h: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	h.add_child(n)
	return n

static func B(h: Node3D, x: float, y: float, z: float, sx: float, sy: float, sz: float, mat: Material) -> MeshInstance3D:
	return HB.box(h, Vector3(x, y, z), Vector3(sx, sy, sz), mat)

static func starburst(h: Node3D, pos: Vector3, rot_y: float, r: float) -> void:
	var n := _node(h, pos, rot_y)
	for i in 16:
		var a := TAU * i / 16.0
		var l := r if i % 2 == 0 else r * 0.62
		var b := HB.box(n, Vector3(cos(a), sin(a), 0) * l * 0.55, Vector3(l * 0.9, 0.035, 0.03), HT.m("brass"), 0.0, false)
		b.rotation.z = a
	HB.sph(n, Vector3.ZERO, r * 0.16, HT.m("cherry"))

static func console(h: Node3D, pos: Vector3, rot_y: float, w: float) -> Node3D:
	var n := _node(h, pos, rot_y)
	HB.box(n, Vector3(0, 0.45, 0), Vector3(w, 0.9, 0.7), HT.m("bake"))
	HB.box(n, Vector3(0, 0.05, 0.02), Vector3(w + 0.05, 0.1, 0.74), HT.m("chrome"))
	var top := HB.box(n, Vector3(0, 1.0, 0.06), Vector3(w, 0.1, 0.55), HT.m("teal_s"))
	top.rotation.x = 0.45
	var sc := HB.box(n, Vector3(0, 1.07, 0.04), Vector3(w * 0.5, 0.02, 0.28), HT.glow(Color(0.35, 1.0, 0.8), 1.6), 0.0, false)
	sc.rotation.x = 0.45
	for i in 3:
		HB.cyl(n, Vector3(-w * 0.3 + i * 0.16, 1.05, 0.3), 0.04, 0.05, HT.m("cream_s"), Vector3(0.45, 0, 0))
	HB.sph(n, Vector3(w * 0.38, 1.1, 0.3), 0.04, HT.glow(HT.CHERRY, 2.0))
	return n

static func build_all(S: Node3D) -> void:
	_quarters(S, S.rooms[0])
	_command(S, S.rooms[1])
	_hydro(S, S.rooms[2])
	_fab(S, S.rooms[3])
	_airlock(S, S.rooms[4])
	_power(S, S.rooms[5])
	_shield(S, S.rooms[6])
	_life(S, S.rooms[7])

# ------------------------------------------------------------------ 0 quarters
static func _quarters(S: Node3D, h: Node3D) -> void:
	B(h, -3.3, 0.3, 2.2, 1.9, 0.5, 3.0, HT.m("teal_s"))
	B(h, -3.3, 0.62, 2.2, 1.8, 0.2, 2.9, HT.m("cream_s"))
	B(h, -3.3, 0.78, 1.5, 1.6, 0.12, 1.7, HT.m("cherry"))
	B(h, -3.3, 0.78, 0.95, 1.1, 0.14, 0.55, HT.m("white"))
	B(h, -4.3, 1.4, 2.2, 0.12, 1.4, 3.0, HT.m("chrome"))
	S.add_block(0, -4.5, -2.2, 0.6, 3.8)
	S.add_interactable("bunk", S.rpos(0, Vector3(-2.6, 1.1, 2.3)), "Crew bunk: journal and ship's log", 0)
	B(h, 3.9, 1.1, 1.6, 0.8, 2.2, 1.2, HT.m("steel"))
	B(h, 3.5, 1.1, 1.6, 0.03, 2.0, 1.1, HT.m("chrome"))
	B(h, 3.7, 0.4, 5.5, 1.1, 0.8, 2.2, HT.m("bake"))
	B(h, 3.7, 0.82, 5.5, 1.2, 0.06, 2.3, HT.m("cream_s"))
	S.add_block(0, 3.0, 4.5, 0.9, 2.4)
	S.add_block(0, 3.1, 4.5, 4.3, 6.8)
	HB.cyl(h, Vector3(3.7, 1.2, 6.2), 0.03, 0.6, HT.m("chrome"))
	HB.cyl(h, Vector3(3.6, 1.55, 6.2), 0.16, 0.2, HT.glow(HT.AMBER, 1.5), Vector3(0, 0, 0.5), 0.05)
	var ll := HB.omni(h, Vector3(3.2, 1.6, 6.2), Color(1.0, 0.75, 0.45), 0.5, 4.0)
	S.lights.append({"n": ll, "e": 0.5})
	HB.cyl(h, Vector3(0, 0.01, 4.2), 1.8, 0.02, HT.m("cherry"))
	HB.cyl(h, Vector3(0, 0.02, 4.2), 1.3, 0.02, HT.m("cream_s"))
	var wp := _node(h, Vector3(-3.0, 2.0, 7.95), PI)
	B(wp, 0, 0, 0, 1.6, 1.1, 0.04, HT.m("chrome"))
	B(wp, 0, 0, 0.03, 1.45, 0.95, 0.03, HT.m("teal_s"))
	HB.label(wp, "SEE THE\nFUTURE!", Vector3(0, 0.1, 0.06), 0.16, HT.CREAM, Vector3.ZERO, true)
	starburst(h, Vector3(2.4, 2.1, 7.92), PI, 0.5)
	S.dial(_node(h, Vector3(0, 2.4, 7.95), PI), Vector3.ZERO, 0.28, "temp", "TEMP", true)

# ------------------------------------------------------------------ 1 command
static func _command(S: Node3D, h: Node3D) -> void:
	B(h, 0, 1.25, 7.45, 3.6, 2.5, 0.9, HT.m("teal"))
	var f := _node(h, Vector3(0, 1.0, 6.98), PI)
	HB.box(f, Vector3(0, 0.55, 0.0), Vector3(3.3, 1.1, 0.04), HT.m("black"), 0.0, false)
	for i in 2:
		var piv := _node(f, Vector3(-0.7 + i * 1.4, 0.65, 0.06))
		HB.cyl(piv, Vector3.ZERO, 0.38, 0.05, HT.m("chrome"), Vector3(PI / 2, 0, 0))
		for j in 3:
			var a := TAU * j / 3.0
			HB.cyl(piv, Vector3(cos(a), sin(a), 0.02) * 0.22, 0.09, 0.07, HT.m("black"), Vector3(PI / 2, 0, 0))
		S.spinners.append({"n": piv, "axis": Vector3(0, 0, 1), "speed": 1.2 if i == 0 else -0.9, "key": ""})
	for i in 12:
		var lm := HT.glow(Color(0.2, 1.0, 0.6) if i % 3 else Color(1.0, 0.2, 0.2), 1.6)
		HB.box(f, Vector3(-1.4 + i * 0.25, 0.1, 0.05), Vector3(0.12, 0.12, 0.04), lm, 0.0, false)
	HB.label(f, "STATION  COMPUTER", Vector3(0, -0.15, 0.05), 0.11, HT.CREAM, Vector3.ZERO, true)
	S.add_interactable("mainframe", S.rpos(1, Vector3(0, 1.3, 6.4)), "Station computer: build, upgrade, repair", 1)
	S.add_block(1, -1.9, 1.9, 6.6, 7.9)
	starburst(h, Vector3(0, 3.0, 7.9), PI, 0.5)
	var rn := _node(h, Vector3(-3.8, 0, 3.3), PI / 2)
	B(rn, 0, 0.55, 0, 2.4, 1.1, 0.9, HT.m("bake"))
	B(rn, 0, 1.45, 0.25, 2.2, 0.9, 0.4, HT.m("bake"))
	S.dial(rn, Vector3(-0.55, 1.45, 0.47), 0.3, "radio", "TUNE", true)
	for i in 6:
		B(rn, 0.5, 1.2 + i * 0.1, 0.47, 0.8, 0.04, 0.03, HT.m("brass"))
	for i in 3:
		HB.cyl(rn, Vector3(-0.9 + i * 0.35, 1.13, 0.2), 0.07, 0.08, HT.m("cream_s"))
	HB.cyl(rn, Vector3(0.9, 1.35, 0.1), 0.02, 0.5, HT.m("chrome"))
	HB.sph(rn, Vector3(0.9, 1.62, 0.1), 0.08, HT.m("chrome"))
	S.add_block(1, -4.5, -3.0, 1.9, 4.7)
	S.add_interactable("radio", S.rpos(1, Vector3(-3.0, 1.3, 3.3)), "Radio set", 1)
	HB.cyl(h, Vector3(0, 0.01, 3.6), 1.9, 0.02, HT.m("cherry"))
	HB.cyl(h, Vector3(0, 0.02, 3.6), 1.5, 0.02, HT.m("cream_s"))
	HB.cyl(h, Vector3(0, 0.03, 3.6), 1.0, 0.02, HT.m("teal_s"))
	HB.cyl(h, Vector3(0, 0.3, 3.6), 0.08, 0.6, HT.m("chrome"))
	HB.cyl(h, Vector3(0, 0.62, 3.6), 0.42, 0.14, HT.m("cherry"))
	B(h, 0, 1.0, 3.95, 0.8, 0.7, 0.12, HT.m("cherry"))
	S.add_block(1, -0.5, 0.5, 3.1, 4.1)
	S.machine("comms_array", h, func(n: Node3D):
		var r := _node(n, Vector3(3.9, 0, 4.2), -PI / 2)
		B(r, 0, 1.1, 0, 2.0, 2.2, 0.7, HT.m("steel"))
		for i in 4:
			B(r, 0, 0.5 + i * 0.45, 0.37, 1.8, 0.3, 0.04, HT.m("black"))
			HB.sph(r, Vector3(0.7, 0.5 + i * 0.45, 0.4), 0.04, HT.glow(HT.AMBER, 2.0))
		HB.label(r, "TRANSMITTER", Vector3(0, 2.0, 0.38), 0.1, HT.CREAM, Vector3.ZERO, true))
	S.add_block(1, 3.4, 4.5, 3.0, 5.5)
	S.dial(_node(h, Vector3(2.5, 2.3, 7.95), PI), Vector3.ZERO, 0.3, "hull", "HULL", true)

# ------------------------------------------------------------------ 2 hydroponics
static func _trough(parent: Node3D, pos: Vector3, rot_y: float) -> Node3D:
	var t := _node(parent, pos, rot_y)
	B(t, 0, 0.45, 0, 1.0, 0.9, 1.1, HT.m("teal_s"))
	B(t, 0, 0.92, 0, 0.9, 0.06, 1.0, HT.m("chrome"))
	B(t, 0, 0.94, 0, 0.8, 0.02, 0.9, HT.glow(Color(0.2, 0.7, 0.9), 0.6))
	return t

static func _hydro(S: Node3D, h: Node3D) -> void:
	var spots: Array = []
	for i in 4:
		spots.append([Vector3(-3.0, 0, 1.6 + i * 1.5), PI / 2])
	for i in 4:
		spots.append([Vector3(3.0, 0, 1.6 + i * 1.5), -PI / 2])
	for i in 4:
		spots.append([Vector3(-2.25 + i * 1.5, 0, 7.0), PI])
	S.add_block(2, -4.5, -2.3, 0.8, 7.5)
	S.add_block(2, 2.3, 4.5, 0.8, 7.5)
	S.add_block(2, -3.0, 3.0, 6.3, 7.9)
	S.machine("hydroponics", h, func(n: Node3D):
		for i in 4:
			_trough(n, spots[i][0], spots[i][1])
		var c := _node(n, Vector3(0, 0, 3.2))
		B(c, 0, 0.55, 0, 0.9, 1.1, 0.6, HT.m("bake"))
		B(c, 0, 1.2, 0.0, 0.8, 0.5, 0.06, HT.glow(Color(0.4, 1.0, 0.7), 1.2)))
	for i in range(4, 12):
		var t := _trough(h, spots[i][0], spots[i][1])
		t.visible = false
		S.machines["trough_%d" % i] = {"built": t, "ghost": Node3D.new()}
	for i in 12:
		var pn := _node(h, spots[i][0] + Vector3(0, 0.95, 0), spots[i][1])
		S.plots.append({"node": pn, "sig": "x"})
		S.add_interactable("hydro", S.rpos(2, spots[i][0] + Vector3(0, 1.0, 0)), "Hydroponics trough %d" % (i + 1), 2, {"vis": pn, "plot": i})
	S.add_interactable("hydro", S.rpos(2, Vector3(0, 1.2, 3.2)), "Hydroponics console", 2)
	for x in [-3.0, 3.0]:
		B(h, x, 2.7, 3.8, 1.2, 0.14, 6.4, HT.m("steel"))
		var gm := HT.glow(Color(0.7, 0.3, 0.85), 0.8)
		S.strips.append({"m": gm, "e": 0.8})
		B(h, x, 2.6, 3.8, 0.9, 0.04, 6.2, gm).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gl := HB.omni(h, Vector3(x * 0.6, 2.3, 3.8), Color(0.8, 0.4, 0.95), 0.9, 6.5)
		S.lights.append({"n": gl, "e": 0.9})
	var gm2 := HT.glow(Color(0.7, 0.3, 0.85), 0.8)
	S.strips.append({"m": gm2, "e": 0.8})
	B(h, 0, 2.7, 7.0, 5.0, 0.14, 1.2, HT.m("steel"))
	B(h, 0, 2.6, 7.0, 4.8, 0.04, 0.9, gm2).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	S.dial(_node(h, Vector3(0, 2.3, 7.95), PI), Vector3.ZERO, 0.28, "water", "WATER", true)

## Rebuild the plant visuals of one plot for crop/stage (stage -1 = empty).
static func plant_visual(n: Node3D, crop: String, stage: int) -> void:
	for c in n.get_children():
		c.queue_free()
	if stage < 0:
		return
	var s := 0.35 + 0.22 * stage
	match crop:
		"algae":
			for i in 5 + stage * 3:
				var a := i * 2.4
				var r := 0.06 + 0.05 * s * (0.5 + 0.5 * sin(i * 3.1))
				var m := HT.glow(Color(0.2, 0.95, 0.6) if i % 2 else Color(0.1, 0.75, 0.8), 0.7 + stage * 0.2)
				var rr := 0.3 * (i % 3) / 2.0
				HB.sph(n, Vector3(cos(a) * rr, -0.02 + 0.05 * (i % 2), sin(a) * rr), r + 0.03, m)
		"lettuce":
			var cnt := 4 + stage * 3
			for i in cnt:
				var a := TAU * i / cnt
				var leaf := HB.sph(n, Vector3(cos(a), 0, sin(a)) * 0.24 * s + Vector3(0, 0.08 * s, 0), 0.12 * s + 0.03, HT.m("leaf"))
				leaf.rotation = Vector3(0.5 * cos(a), 0, 0.5 * sin(a))
				leaf.scale = Vector3(1.4, 0.45, 1.0)
		"potato":
			var cnt2 := 5 + stage * 2
			for i in cnt2:
				var a := TAU * i / cnt2
				var lf := HB.sph(n, Vector3(cos(a), 0, sin(a)) * 0.2 * s + Vector3(0, 0.15 * s, 0), 0.1 * s + 0.03, HT.m("leaf"), 1.5)
				lf.rotation = Vector3(0.4 * cos(a), 0, 0.4 * sin(a))
			if stage >= 3:
				for i in 4:
					HB.sph(n, Vector3(cos(i * 1.7) * 0.22, 0.05, sin(i * 1.7) * 0.22), 0.09, HT.glow(Color(0.95, 0.75, 0.35), 0.5), 0.8)
	if stage >= 3 and crop != "algae":
		HB.sph(n, Vector3(0, 0.38, 0), 0.05, HT.glow(Color(1.0, 0.95, 0.4), 3.0))

# ------------------------------------------------------------------ 3 fabrication
static func _fab(S: Node3D, h: Node3D) -> void:
	S.machine("fabricator", h, func(n: Node3D):
		B(n, 0, 0.45, 3.5, 3.0, 0.9, 1.5, HT.m("steel"))
		B(n, 0, 0.92, 3.5, 3.1, 0.06, 1.6, HT.m("teal_s"))
		HB.sph(n, Vector3(0.0, 0.95, 3.5), 0.7, HT.glow(HT.AMBER, 0.6), 0.9)
		var arm := _node(n, Vector3(0, 3.2, 3.5))
		HB.cyl(arm, Vector3(0, -0.15, 0), 0.3, 0.3, HT.m("chrome"))
		var up := _node(arm, Vector3(0, -0.3, 0))
		B(up, 0, -0.6, 0, 0.16, 1.2, 0.16, HT.m("cream_s"))
		var fa := _node(up, Vector3(0, -1.2, 0))
		HB.sph(fa, Vector3.ZERO, 0.12, HT.m("chrome"))
		B(fa, 0.0, -0.45, 0.0, 0.12, 0.9, 0.12, HT.m("cream_s"))
		fa.rotation.z = 0.5
		B(fa, 0.0, -0.95, 0.0, 0.3, 0.1, 0.1, HT.m("chrome"))
		if S.fab_arm == null:
			S.fab_arm = arm
		HB.label(n, "FABRICATOR", Vector3(0, 1.45, 2.7), 0.1, HT.CREAM, Vector3.ZERO, true))
	S.add_block(3, -1.7, 1.7, 2.6, 4.4)
	S.add_interactable("fab", S.rpos(3, Vector3(0, 1.1, 2.3)), "Fabricator bench: craft and experiment", 3)
	S.machine("refinery", h, func(n: Node3D):
		var r := _node(n, Vector3(3.5, 0, 5.8), -PI / 2)
		B(r, 0, 1.0, 0, 1.8, 2.0, 1.4, HT.m("steel"))
		HB.cyl(r, Vector3(0, 1.0, 0.72), 0.5, 0.1, HT.glow(Color(1.0, 0.45, 0.1), 3.0), Vector3(PI / 2, 0, 0))
		HB.cyl(r, Vector3(0.5, 2.6, -0.2), 0.18, 1.4, HT.m("chrome"))
		for i in 3:
			HB.cyl(r, Vector3(-0.8 + i * 0.1, 0.5 + i * 0.5, -0.74), 0.07, 1.0, HT.m("brass"), Vector3(0, 0, PI / 2))
		HB.label(r, "REFINERY", Vector3(0, 2.1, 0.73), 0.1, HT.CREAM, Vector3.ZERO, true))
	S.add_block(3, 2.6, 4.5, 4.7, 7.0)
	S.add_interactable("refinery", S.rpos(3, Vector3(2.9, 1.2, 5.8)), "Refinery: melt and smelt", 3)
	for i in 3:
		B(h, -4.2, 0.4 + i * 0.7, 3.0, 0.5, 0.06, 4.6, HT.m("chrome"))
		for j in 4:
			B(h, -4.2, 0.62 + i * 0.7, 1.4 + j * 1.1, 0.4, 0.34, 0.8, HT.m("cream_s") if (i + j) % 2 else HT.m("teal_s"))
	S.add_block(3, -4.5, -3.8, 0.6, 5.6)
	S.dial(_node(h, Vector3(-1.5, 2.4, 7.95), PI), Vector3.ZERO, 0.28, "power", "POWER", true)

# ------------------------------------------------------------------ 4 airlock
static func _airlock(S: Node3D, h: Node3D) -> void:
	S.airlock = _node(h, Vector3(0, 1.5, 10.0), PI)
	var hatch := _node(h, Vector3(0, 1.5, 7.9), PI)
	HB.torus(hatch, Vector3.ZERO, 0.95, 1.25, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	HB.cyl(hatch, Vector3(0, 0, -0.05), 0.98, 0.1, HT.m("cream_s"), Vector3(PI / 2, 0, 0))
	var wheel := _node(hatch, Vector3(0, 0, 0.1))
	HB.torus(wheel, Vector3.ZERO, 0.36, 0.42, HT.m("cherry"), Vector3(PI / 2, 0, 0))
	for i in 4:
		HB.box(wheel, Vector3.ZERO, Vector3(0.9, 0.06, 0.06), HT.m("cherry"), 0.0, false).rotation.z = i * PI / 4
	S.spinners.append({"n": wheel, "axis": Vector3(0, 0, 1), "speed": 0.1, "key": ""})
	B(h, 0, 0.02, 6.6, 3.0, 0.03, 2.0, HT.m("black"))
	for i in 6:
		B(h, -1.25 + i * 0.5, 0.04, 6.6, 0.22, 0.02, 2.0, HT.glow(Color(1.0, 0.8, 0.1), 0.5))
	S.add_interactable("airlock", S.rpos(4, Vector3(0, 1.3, 6.6)), "Airlock hatch: EVA mining pod", 4)
	for side in [-1, 1]:
		for i in 3:
			var z := 1.5 + i * 1.8
			var sd: float = float(side)
			# recessed suit alcove: dark back panel, steel posts, shelf and plinth, chrome trim
			B(h, 4.46 * sd, 1.2, z, 0.04, 2.4, 1.3, HT.m("dark"))
			for pz in [-0.62, 0.62]:
				B(h, 4.17 * sd, 1.2, z + pz, 0.54, 2.4, 0.1, HT.m("steel"))
			B(h, 4.17 * sd, 2.35, z, 0.54, 0.1, 1.34, HT.m("steel"))
			B(h, 4.17 * sd, 0.1, z, 0.54, 0.2, 1.34, HT.m("steel"))
			B(h, 3.9 * sd, 2.31, z, 0.04, 0.06, 1.2, HT.m("chrome"))
			var sx: float = 4.1 * sd
			B(h, sx + sd * 0.17, 1.5, z, 0.22, 0.62, 0.46, HT.m("steel"))
			HB.cyl(h, Vector3(sx, 1.52, z), 0.2, 0.72, HT.m("white"))
			HB.cyl(h, Vector3(sx, 1.15, z), 0.205, 0.07, HT.m("cherry"))
			B(h, sx - sd * 0.17, 1.55, z, 0.05, 0.26, 0.3, HT.m("teal_s"))
			for lz in [-0.11, 0.11]:
				HB.cyl(h, Vector3(sx, 0.67, z + lz), 0.09, 0.9, HT.m("white"))
				B(h, sx - sd * 0.04, 0.27, z + lz, 0.28, 0.14, 0.17, HT.m("rubber"))
			for az in [-0.29, 0.29]:
				HB.cyl(h, Vector3(sx, 1.42, z + az), 0.07, 0.7, HT.m("white"))
				HB.sph(h, Vector3(sx, 1.05, z + az), 0.075, HT.m("rubber"))
			HB.cyl(h, Vector3(sx, 1.9, z), 0.09, 0.1, HT.m("steel"))
			HB.sph(h, Vector3(sx, 2.04, z), 0.2, HT.m("white"))
			HB.sph(h, Vector3(sx - sd * 0.09, 2.04, z), 0.15, HT.m("brass"), 0.9)
	S.add_block(4, -4.5, -3.5, 0.7, 7.0)
	S.add_block(4, 3.5, 4.5, 0.7, 7.0)
	HB.label(h, "AIRLOCK 1", Vector3(0, 3.0, 7.85), 0.2, HT.CHERRY, Vector3(0, PI, 0), true)

# ------------------------------------------------------------------ 5 power
const BREAKERS := [["solar_array", "SOLAR"], ["reactor", "PILE"], ["battery", "BANK"], ["co2_scrubber", "CO2"], ["electrolysis", "ELEC"],
	["hydroponics", "GROW"], ["refinery", "REFN"], ["fabricator", "FAB"], ["shield_generator", "SHLD"], ["comms_array", "COMM"]]

static func _power(S: Node3D, h: Node3D) -> void:
	var bn := _node(h, Vector3(-4.45, 0, 3.5), PI / 2)
	B(bn, 0, 1.55, 0.0, 4.0, 2.6, 0.18, HT.m("steel"))
	B(bn, 0, 1.55, 0.1, 3.8, 2.4, 0.04, HT.m("bake"))
	for i in BREAKERS.size():
		var col := i % 5
		var row := i / 5
		var lx := -1.4 + col * 0.7
		var ly := 1.0 + row * 0.8
		S.lever(bn, Vector3(lx, ly, 0.14), BREAKERS[i][0], BREAKERS[i][1])
		S.add_interactable("lever", S.rpos(5, Vector3(-4.2, ly, 3.5 - lx)), "%s breaker" % BREAKERS[i][1], 5, {"mod": BREAKERS[i][0]})
	var dn := _node(h, Vector3(-4.3, 2.7, 3.5), PI / 2)
	S.dial(dn, Vector3(-1.2, 0.0, 0), 0.32, "power", "CHARGE", true)
	S.dial(dn, Vector3(0, 0.0, 0), 0.32, "gen", "OUTPUT", true)
	S.dial(dn, Vector3(1.2, 0.0, 0), 0.32, "use", "DRAW", false)
	S.add_block(5, -4.5, -3.8, 1.4, 5.7)
	console(h, Vector3(4.1, 0, 3.4), -PI / 2, 1.8)
	S.add_interactable("power_panel", S.rpos(5, Vector3(3.6, 1.2, 3.4)), "Power console: repairs and load", 5)
	S.add_block(5, 3.4, 4.5, 2.4, 4.4)
	S.machine("reactor", h, func(n: Node3D):
		HB.cyl(n, Vector3(0.5, 1.3, 6.5), 0.95, 2.6, HT.m("steel"))
		for i in 3:
			HB.torus(n, Vector3(0.5, 0.7 + i * 0.7, 6.5), 0.93, 1.0, HT.glow(Color(0.3, 1.0, 0.5), 2.0))
		HB.cyl(n, Vector3(0.5, 2.7, 6.5), 0.5, 0.2, HT.m("chrome"))
		HB.label(n, "ATOMIC PILE", Vector3(0.5, 1.6, 5.5), 0.12, HT.CREAM, Vector3(0, PI, 0), true))
	S.add_block(5, -0.6, 1.7, 5.4, 7.6)
	S.machine("battery", h, func(n: Node3D):
		for i in 5:
			B(n, 3.6, 0.6, 5.2 + i * 0.5, 1.4, 1.2, 0.42, HT.m("cream_s"))
			B(n, 3.6, 1.25, 5.2 + i * 0.5, 1.2, 0.1, 0.3, HT.m("cherry")))
	S.add_block(5, 2.8, 4.5, 4.9, 7.6)
	S.add_interactable("power_panel", S.rpos(5, Vector3(2.7, 1.3, 6.2)), "Battery bank", 5)

# ------------------------------------------------------------------ 6 shield
static func _shield(S: Node3D, h: Node3D) -> void:
	S.machine("shield_generator", h, func(n: Node3D):
		HB.cyl(n, Vector3(0, 0.3, 5.0), 1.0, 0.6, HT.m("steel"))
		HB.cyl(n, Vector3(0, 1.8, 5.0), 0.35, 3.0, HT.m("chrome"), Vector3.ZERO, 0.25)
		HB.sph(n, Vector3(0, 3.1, 5.0), 0.32, HT.glow(Color(0.3, 0.7, 1.0), 3.0))
		for i in 3:
			var piv := _node(n, Vector3(0, 1.2 + i * 0.7, 5.0))
			HB.torus(piv, Vector3.ZERO, 0.7 + i * 0.1, 0.76 + i * 0.1, HT.glow(Color(0.3, 0.75, 1.0), 2.5))
			piv.rotation = Vector3(0.3 * i, 0, 0.2 * i)
			if n == S.machines.get("shield_generator", {}).get("built", null) or S.shield_rings.size() < 3:
				S.shield_rings.append(piv))
	S.add_block(6, -1.2, 1.2, 3.8, 6.2)
	console(h, Vector3(-3.4, 0, 3.0), PI / 2, 1.8)
	S.add_interactable("shield_toggle", S.rpos(6, Vector3(-3.0, 1.2, 3.0)), "Shield switch", 6)
	S.add_interactable("shield_panel", S.rpos(6, Vector3(0, 1.4, 4.0)), "Shield generator", 6)
	S.add_block(6, -4.5, -2.9, 2.0, 4.0)
	S.dial(_node(h, Vector3(-4.45, 2.0, 5.5), PI / 2), Vector3.ZERO, 0.3, "shield", "SHIELD", true)
	for i in 3:
		HB.cyl(h, Vector3(4.3, 1.0 + i * 0.7, 4.0), 0.3, 0.4, HT.m("chrome"), Vector3(0, 0, PI / 2))
		HB.sph(h, Vector3(3.9, 1.0 + i * 0.7, 4.0), 0.15, HT.glow(Color(0.3, 0.7, 1.0), 2.0))
	S.add_block(6, 3.7, 4.5, 3.4, 4.6)

# ------------------------------------------------------------------ 7 life support
static func _life(S: Node3D, h: Node3D) -> void:
	for i in 3:
		var x := -2.6 + i * 2.6
		HB.cyl(h, Vector3(x, 1.5, 7.0), 0.8, 3.0, HT.m("cream_s"))
		for y in [0.5, 1.5, 2.5]:
			HB.cyl(h, Vector3(x, y, 7.0), 0.83, 0.15, HT.m("teal_s"))
		HB.sph(h, Vector3(x, 3.0, 7.0), 0.8, HT.m("cream_s"), 0.4)
	S.add_block(7, -3.6, 3.6, 6.1, 7.9)
	HB.cyl(h, Vector3(0, 2.4, 5.9), 0.07, 8.0, HT.m("brass"), Vector3(0, 0, PI / 2))
	S.machine("co2_scrubber", h, func(n: Node3D):
		B(n, -4.0, 1.0, 3.3, 0.8, 2.0, 2.4, HT.m("steel"))
		for i in 3:
			HB.cyl(n, Vector3(-3.5, 1.1, 2.5 + i * 0.8), 0.28, 1.6, HT.m("teal_s"))
		HB.label(n, "CO2", Vector3(-3.58, 2.3, 3.3), 0.12, HT.CREAM, Vector3(0, PI / 2, 0), true))
	S.add_block(7, -4.5, -3.0, 2.0, 4.6)
	S.machine("electrolysis", h, func(n: Node3D):
		var e := _node(n, Vector3(4.0, 0, 3.3), -PI / 2)
		B(e, 0, 1.0, 0, 1.6, 2.0, 0.8, HT.m("steel"))
		HB.cyl(e, Vector3(-0.3, 1.2, 0.45), 0.2, 1.4, HT.glow(Color(0.3, 0.7, 1.0), 1.0))
		HB.cyl(e, Vector3(0.3, 1.2, 0.45), 0.2, 1.4, HT.glow(Color(0.5, 0.9, 1.0), 1.0))
		HB.label(e, "ELECTROLYSIS", Vector3(0, 2.15, 0.42), 0.09, HT.CREAM, Vector3.ZERO, true))
	S.add_block(7, 3.2, 4.5, 2.3, 4.4)
	var dn := _node(h, Vector3(0, 2.0, 7.95), PI)
	S.dial(dn, Vector3(-0.8, 0, 0), 0.3, "o2", "OXYGEN", true)
	S.dial(dn, Vector3(0.8, 0, 0), 0.3, "co2", "CO2", false)
	console(h, Vector3(0, 0, 4.9), PI, 1.8)
	S.add_interactable("life_panel", S.rpos(7, Vector3(0, 1.2, 4.2)), "Life support console", 7)
	S.add_block(7, -1.0, 1.0, 4.4, 5.5)
