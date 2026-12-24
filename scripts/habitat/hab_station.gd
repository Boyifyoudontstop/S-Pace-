extends Node3D
## The interior of Station Tomorrow: ring corridor, eight module rooms, spoke, spire and cupola.
## Walkability is analytic (no physics): see floor_at(). Interactables are registered here for the habitat to use.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const HB = preload("res://scripts/habitat/hab_build.gd")
const Rooms = preload("res://scripts/habitat/hab_rooms.gd")

const R0 := 12.5
const RI := 12.8
const RO := 17.2
const R1 := 17.5
const H := 3.3
const SPOKE_A := 0.3926991   # 22.5 deg
const CUP_Y := 5.0
const ROOM_NAMES := ["CREW QUARTERS", "COMMAND DECK", "HYDROPONICS", "FABRICATION", "AIRLOCK", "POWER ROOM", "SHIELD ARRAY", "LIFE SUPPORT"]
const ROOM_IDS := ["quarters", "command", "hydro", "fab", "airlock", "power", "shield", "life"]

var rooms: Array = []                # holders (Node3D) per slot
var room_xf: Array = []              # Transform3D per slot
var interactables: Array = []        # {id, pos, name, room}
var blocks: Array = []               # {room, x0, x1, z0, z1} room-local obstacles
var lights: Array = []               # {n: OmniLight3D, e: float}
var strips: Array = []               # {m: StandardMaterial3D, e: float}
var emerg: Array = []                # OmniLight3D red emergency lamps
var alarm_beacons: Array = []        # Node3D spinning cherry beacons
var needles: Array = []              # {n: Node3D, key: String, v: float}
var spinners: Array = []             # {n: Node3D, axis: Vector3, speed: float, key: String}
var machines := {}                   # module id -> {built: Node3D, ghost: Node3D}
var plots: Array = []                # {node: Node3D, sig: String}
var lever_nodes := {}                # module id -> Node3D lever
var sparks: Array = []
var readings := {}
var power_level := 1.0
var alarm_on := false
var flash_t := 0.0
var shake := 0.0
var fab_arm: Node3D
var airlock: Node3D            ## exterior airlock position (EVA starts here)
var reactor_glow: StandardMaterial3D
var shield_rings: Array = []
var breach_node: Node3D
var cup_pos := Vector3(0, CUP_Y, 0)
var _dial_tex_cache := {}
var _probe: ReflectionProbe

static func ang(k: int) -> float:
	return k * PI / 4.0

func build() -> void:
	_ring()
	_spoke_and_spire()
	_cupola()
	for k in 8:
		var xf := _xf(P(R1, ang(k)), ang(k))
		room_xf.append(xf)
		var h := Node3D.new()
		h.transform = xf
		h.name = ROOM_IDS[k]
		add_child(h)
		rooms.append(h)
		_room_shell(k, h)
	Rooms.build_all(self)
	_exterior()
	_probe = ReflectionProbe.new()
	_probe.size = Vector3(70, 22, 70)
	_probe.position = Vector3(0, 3, 0)
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.interior = true
	_probe.intensity = 0.45
	_probe.max_distance = 80.0
	add_child(_probe)

func refresh_probe() -> void:
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE

static func P(r: float, a: float, y := 0.0) -> Vector3:
	return Vector3(cos(a) * r, y, sin(a) * r)

static func _xf(pos: Vector3, a: float) -> Transform3D:
	var z := Vector3(cos(a), 0, sin(a))
	var x := Vector3(sin(a), 0, -cos(a))
	return Transform3D(Basis(x, Vector3.UP, z), pos)

# ------------------------------------------------------------------ ring corridor
func _ring() -> void:
	var cream: Material = HT.m("cream")
	var teal: Material = HT.m("teal")
	HB.arc_slab(self, R0, R1, -0.3, 0.0, 0, TAU, HT.m("floor"), 3.0)
	HB.arc_slab(self, R0, R1, H, H + 0.3, 0, TAU, HT.m("cream"), 6.0)
	# cove light strip and ribs
	var sm := HT.glow(Color(1.0, 0.9, 0.7), 1.1)
	strips.append({"m": sm, "e": 1.1})
	var cove := HB.arc_slab(self, 14.5, 15.5, H - 0.05, H, 0, TAU, sm, 4.0, false)
	cove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 32:
		var a := TAU * (i + 0.5) / 32.0
		HB.box(self, P(15.0, a, H - 0.1), Vector3(4.4, 0.2, 0.22), HT.m("teal_s"), -a, false)
	# inner wall: spoke gap + windows
	var gap_i := 0.14
	var win_in: Array = []
	for k in 16:
		var a: float = k * PI / 8.0
		if absf(a - SPOKE_A) < 0.2 or absf(a - SPOKE_A - TAU) < 0.2:
			continue
		win_in.append({"a": a, "hw": 0.043, "ys": 1.375, "ye": 2.425})
	win_in.sort_custom(func(p, q): return p["a"] < q["a"])
	var a0 := SPOKE_A + gap_i
	var a1 := SPOKE_A + TAU - gap_i
	var shifted: Array = []
	for w in win_in:
		var wa: float = w["a"]
		if wa < a0:
			wa += TAU
		shifted.append({"a": wa, "hw": w["hw"], "ys": w["ys"], "ye": w["ye"]})
	shifted.sort_custom(func(p, q): return p["a"] < q["a"])
	HB.arc_slab(self, R0, RI, 0.0, 1.0, a0, a1, teal)
	HB.arc_wall(self, R0, RI, 1.0, H, a0, a1, cream, shifted)
	HB.arc_slab(self, RI, RI + 0.05, 0.98, 1.04, a0, a1, HT.m("chrome"), 4.0, false)
	for w in shifted:
		HB.porthole(self, P(RI, w["a"], 1.9), Vector3(cos(w["a"]), 0, sin(w["a"])), 0.5)
	# outer wall: door gaps + windows between rooms
	for k in 8:
		var s: float = ang(k) + 0.1
		var e: float = ang(k + 1) - 0.1
		var mid: float = ang(k) + PI / 8.0
		var wins: Array = []
		for off in [-0.2, 0.2]:
			wins.append({"a": mid + off, "hw": 0.03, "ys": 1.375, "ye": 2.425})
		HB.arc_slab(self, RO, R1, 0.0, 1.0, s, e, teal)
		HB.arc_wall(self, RO, R1, 1.0, H, s, e, cream, wins)
		HB.arc_slab(self, RO - 0.05, RO, 0.98, 1.04, s, e, HT.m("chrome"), 4.0, false)
		for w in wins:
			HB.porthole(self, P(RO, w["a"], 1.9), -Vector3(cos(w["a"]), 0, sin(w["a"])), 0.5)
		# corridor lamps
		var l := HB.omni(self, P(15.0, mid, 3.0), Color(1.0, 0.88, 0.7), 1.1, 9.0)
		lights.append({"n": l, "e": 1.1})
		var l2 := HB.omni(self, P(15.0, ang(k), 3.0), Color(1.0, 0.88, 0.7), 0.9, 8.0)
		lights.append({"n": l2, "e": 0.9})
	# emergency red lamps
	for k in 8:
		var a: float = ang(k) + PI / 8.0
		var pos := P(RO - 0.12, a + 0.0, 3.0)
		var mat := HT.glow(Color(1.0, 0.1, 0.08), 3.0)
		var lamp := HB.cyl(self, pos, 0.14, 0.12, mat)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var el := HB.omni(self, P(RO - 0.5, a, 2.6), Color(1.0, 0.12, 0.08), 0.0, 7.0)
		emerg.append(el)
		var beacon := Node3D.new()
		beacon.position = P(RO - 0.4, a, 3.1)
		add_child(beacon)
		alarm_beacons.append(beacon)
	# door frames and plaques
	for k in 8:
		var a: float = ang(k)
		var xf := _xf(P(RO - 0.05, a), a)
		var holder := Node3D.new()
		holder.transform = xf
		add_child(holder)
		for sx in [-1.7, 1.7]:
			HB.box(holder, Vector3(sx, H * 0.5, -0.1), Vector3(0.16, H, 0.5), HT.m("chrome"))
		HB.box(holder, Vector3(0, 2.95, -0.1), Vector3(3.5, 0.36, 0.5), HT.m("teal_s"))
		HB.box(holder, Vector3(0, 2.95, -0.37), Vector3(3.0, 0.24, 0.04), HT.m("cream_s"), 0.0, false)
		HB.label(holder, ROOM_NAMES[k], Vector3(0, 2.95, -0.40), 0.14, HT.INK, Vector3(0, PI, 0))
		# status lamp
		HB.sph(holder, Vector3(0, 3.18, -0.3), 0.07, HT.glow(Color(0.2, 1.0, 0.5), 1.5))

# ------------------------------------------------------------------ spoke, spire
func _spoke_and_spire() -> void:
	var a := SPOKE_A
	var h := Node3D.new()
	h.transform = _xf(Vector3.ZERO, a)
	add_child(h)
	var z0 := 4.2
	var z1 := R0 + 0.3
	var len := z1 - z0
	var zc := (z0 + z1) * 0.5
	HB.box(h, Vector3(0, -0.1525, zc), Vector3(3.4, 0.295, len), HT.m("floor"))
	HB.box(h, Vector3(0, H + 0.1525, zc), Vector3(3.8, 0.295, len), HT.m("cream_s"))
	for sx in [-1.7, 1.7]:
		HB.box(h, Vector3(sx * 1.0 + sx * 0.0 + (0.15 if sx > 0 else -0.15), 0.49, zc), Vector3(0.3, 1.02, len), HT.m("teal"))
		HB.box(h, Vector3(sx + (0.15 if sx > 0 else -0.15), 2.15, zc), Vector3(0.3, 2.3, len), HT.m("cream"))
		HB.box(h, Vector3(sx * 0.97, 1.02, zc), Vector3(0.06, 0.06, len), HT.m("chrome"), 0.0, false)
	var sm := HT.glow(Color(1.0, 0.9, 0.7), 1.1)
	strips.append({"m": sm, "e": 1.1})
	HB.box(h, Vector3(0, H - 0.02, zc), Vector3(0.5, 0.04, len - 0.5), sm, 0.0, false)
	for i in 3:
		var l := HB.omni(h, Vector3(0, 2.9, z0 + 1.5 + i * 3.0), Color(1.0, 0.88, 0.7), 0.9, 7.0)
		lights.append({"n": l, "e": 0.9})
	HB.label(h, "TO SPIRE: OBSERVATION CUPOLA", Vector3(0, 2.7, z1 - 0.2), 0.1, HT.CREAM, Vector3(0, PI, 0), true)
	# spire base chamber
	var gap := 0.42
	HB.arc_slab(self, 4.2, 4.5, 0.0, 1.0, a + gap, a + TAU - gap, HT.m("teal"))
	HB.arc_slab(self, 4.2, 4.5, 1.0, H, a + gap, a + TAU - gap, HT.m("cream"))
	HB.arc_slab(self, 0.0, 4.5, -0.3, 0.0, 0, TAU, HT.m("floor"), 6.0)
	HB.arc_slab(self, 0.0, 4.5, H, H + 0.3, 0, TAU, HT.m("cream_s"), 6.0)
	var csm := HT.glow(Color(1.0, 0.9, 0.7), 1.1)
	strips.append({"m": csm, "e": 1.1})
	HB.arc_slab(self, 2.4, 3.0, H - 0.04, H, 0, TAU, csm, 6.0, false)
	var cl := HB.omni(self, Vector3(0, 2.8, 0), Color(1.0, 0.88, 0.7), 1.4, 8.0)
	lights.append({"n": cl, "e": 1.4})
	# the lift: chrome-banded cylinder with a glowing door
	HB.cyl(self, Vector3(0, H * 0.5, 0), 1.35, H, HT.m("cream_s"))
	for y in [0.15, 1.0, 3.0]:
		HB.cyl(self, Vector3(0, y, 0), 1.4, 0.12, HT.m("chrome"))
	var door := Node3D.new()
	door.transform = _xf(Vector3.ZERO, a)
	add_child(door)
	HB.box(door, Vector3(0, 1.3, 1.36), Vector3(1.0, 2.2, 0.08), HT.m("steel"))
	HB.box(door, Vector3(0, 1.3, 1.41), Vector3(0.08, 2.1, 0.03), HT.m("chrome"))
	HB.sph(door, Vector3(0.55, 1.2, 1.42), 0.07, HT.glow(HT.CHERRY, 2.0))
	HB.label(door, "CUPOLA LIFT", Vector3(0, 2.7, 1.42), 0.12, HT.CREAM, Vector3.ZERO, true)
	add_interactable("lift", P(1.9, a, 1.2), "Lift to the observation cupola", -1)
	# spire body (seen from the cupola)
	HB.cyl(self, Vector3(0, 1.0, 0), 5.3, 7.5, HT.m("dark"), Vector3.ZERO, 4.8)
	for i in 6:
		var fa := TAU * i / 6.0 + 0.2
		var fin := HB.box(self, P(5.8, fa, 1.4), Vector3(1.6, 4.0, 0.12), HT.m("cream_s"), -fa)
		fin.rotation.z = 0.0

# ------------------------------------------------------------------ cupola
func _cupola() -> void:
	var y0 := CUP_Y
	HB.arc_slab(self, 0.0, 5.2, y0 - 0.3, y0, 0, TAU, HT.m("floor"), 6.0)
	HB.arc_slab(self, 4.9, 5.2, y0, y0 + 0.95, 0, TAU, HT.m("teal"), 6.0)
	HB.arc_slab(self, 4.88, 5.25, y0 + 0.95, y0 + 1.05, 0, TAU, HT.m("chrome"), 6.0, false)
	var top := y0 + 4.0
	HB.arc_slab(self, 4.7, 5.3, top, top + 0.3, 0, TAU, HT.m("teal_s"), 6.0)
	for i in 10:
		var a := TAU * i / 10.0
		HB.box(self, P(5.1, a, (y0 + 1.05 + top) * 0.5), Vector3(0.1, top - y0 - 1.0, 0.16), HT.m("chrome"), -a)
	# dome ribs
	for i in 12:
		var a := TAU * i / 12.0
		var prev := P(5.0, a, top + 0.15)
		for j in range(1, 9):
			var t := float(j) / 8.0
			var r := 5.0 * cos(t * PI * 0.5)
			var y := top + 0.15 + 2.6 * sin(t * PI * 0.5)
			var cur := P(r, a, y)
			var mid := (prev + cur) * 0.5
			var seg := HB.box(self, mid, Vector3(0.1, 0.1, prev.distance_to(cur) + 0.02), HT.m("chrome"), 0.0, false)
			seg.look_at_from_position(mid, cur, Vector3.UP)
			prev = cur
	for j in [3, 6]:
		var t: float = float(j) / 8.0
		HB.torus(self, Vector3(0, top + 0.15 + 2.6 * sin(t * PI * 0.5), 0), 5.0 * cos(t * PI * 0.5) - 0.04, 5.0 * cos(t * PI * 0.5) + 0.04, HT.m("chrome"))
	HB.sph(self, Vector3(0, top + 2.8, 0), 0.25, HT.glow(HT.CHERRY, 2.5))
	# armillary at the centre
	var arm := Node3D.new()
	var oo := Vector3(2.1, 0, 2.6)   # off to the side so the windows stay clear
	arm.position = oo + Vector3(0, y0 + 1.5, 0)
	add_child(arm)
	HB.cyl(self, oo + Vector3(0, y0 + 0.5, 0), 0.45, 1.0, HT.m("bake"), Vector3.ZERO, 0.3)
	HB.cyl(self, oo + Vector3(0, y0 + 0.08, 0), 0.7, 0.16, HT.m("chrome"))
	HB.sph(arm, Vector3.ZERO, 0.18, HT.m("brass"))
	for i in 3:
		var ring := HB.torus(arm, Vector3.ZERO, 0.45 + i * 0.12, 0.48 + i * 0.12, HT.m("brass"), Vector3(PI / 2 * i * 0.5, i * 1.0, 0))
		spinners.append({"n": ring, "axis": Vector3(0.3 * i, 1, 0.2), "speed": 0.25 + 0.1 * i, "key": ""})
	# benches around the window
	for i in 5:
		var a := TAU * (i + 0.5) / 7.0 + 0.4
		var bh := Node3D.new()
		bh.transform = _xf(P(3.9, a, y0), a + PI)
		add_child(bh)
		HB.box(bh, Vector3(0, 0.25, 0), Vector3(1.9, 0.5, 0.7), HT.m("teal_s"))
		HB.box(bh, Vector3(0, 0.6, 0), Vector3(1.8, 0.14, 0.62), HT.m("cherry"))
		HB.box(bh, Vector3(0, 0.95, -0.3), Vector3(1.8, 0.6, 0.14), HT.m("cherry"))
	var cl := HB.omni(self, Vector3(0, y0 + 2.4, 0), Color(1.0, 0.85, 0.65), 0.6, 9.0)
	lights.append({"n": cl, "e": 0.6})
	# telescope: points out at the horizon
	var tel := Node3D.new()
	tel.position = P(3.0, 0.9, y0)
	add_child(tel)
	HB.cyl(tel, Vector3(0, 0.6, 0), 0.05, 1.2, HT.m("chrome"))
	var tube := HB.cyl(tel, Vector3(0, 1.3, 0), 0.12, 1.1, HT.m("brass"), Vector3(1.2, 0, -0.5))
	HB.cyl(tube, Vector3(0, 0.6, 0), 0.15, 0.1, HT.m("chrome"))
	add_interactable("scope", tel.position + Vector3(0, 1.2, 0), "Telescope", -1)
	add_interactable("orbit_chart", P(-3.2, 0.3, y0) + Vector3(0, 1.0, 0), "Orbit chart", -1)
	# orbit chart: a chrome-trimmed pedestal carrying a little glowing ringed planet
	HB.cyl(self, P(-3.4, 0.3, y0 + 0.55), 0.42, 1.1, HT.m("bake"), Vector3.ZERO, 0.3)
	HB.cyl(self, P(-3.4, 0.3, y0 + 1.12), 0.5, 0.06, HT.m("chrome"))
	HB.cyl(self, P(-3.4, 0.3, y0 + 1.3), 0.03, 0.4, HT.m("chrome"))
	var gp := P(-3.4, 0.3, y0 + 1.65)
	HB.sph(self, gp, 0.2, HT.glow(HT.AMBER, 0.7))
	HB.torus(self, gp, 0.3, 0.4, HT.m("brass"), Vector3(0.35, 0, 0.3))

func _exterior() -> void:
	# ring roof ribs, mast and antennae so the wheel reads from the cupola
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		HB.box(self, P(15.0, a, H + 0.4), Vector3(5.0, 0.18, 0.4), HT.m("steel"), -a, false)
	for k in 8:
		var a := ang(k)
		var pr := P(21.5, a, H + 0.4)
		HB.box(self, pr + Vector3(0, 0.0, 0), Vector3(0.5, 0.5, 0.5), HT.m("chrome"), -a, false)
		var beacon := HB.sph(self, P(25.5, a + 0.25, H + 0.9), 0.16, HT.glow(HT.CHERRY, 3.0))
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# solar wings (module "solar_array"): above the power room
	var bt := Node3D.new()
	var gt := Node3D.new()
	add_child(bt)
	add_child(gt)
	for holder in [bt, gt]:
		for s in [-1, 1]:
			var a := ang(5) + 0.0
			var base := P(24.0, a, H + 1.0)
			var xf := _xf(base + Vector3(0, 0, 0), a)
			var wing := Node3D.new()
			wing.transform = xf * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(8.0 * s)), Vector3(s * 7.5, 1.5, 6.0))
			holder.add_child(wing)
			if holder == bt:
				# 1950s paddle wing: cream frame, cell field, chrome boom and ribs, cherry tip lamp
				HB.box(wing, Vector3.ZERO, Vector3(11.0, 0.16, 8.0), HT.m("cream_s"), 0.0, true)
				HB.box(wing, Vector3(0, 0.09, 0), Vector3(10.5, 0.05, 7.5), HT.m("solar"), 0.0, false)
				HB.box(wing, Vector3(-s * 5.5, 0.0, 0), Vector3(0.3, 0.3, 8.2), HT.m("chrome"), 0.0, false)
				for k in 3:
					HB.box(wing, Vector3(0, 0.0, -2.7 + k * 2.7), Vector3(11.1, 0.2, 0.18), HT.m("chrome"), 0.0, false)
				var lamp := HB.sph(wing, Vector3(s * 5.6, 0.2, -4.0), 0.22, HT.glow(HT.CHERRY, 2.5))
				lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				HB.box(wing, Vector3.ZERO, Vector3(11.0, 0.12, 8.0), HT.m("ghost"), 0.0, false)
	machines["solar_array"] = {"built": bt, "ghost": gt}
	# comms dish above the command deck
	var cb := Node3D.new()
	var cg := Node3D.new()
	for holder in [cb, cg]:
		var a := ang(1)
		holder.transform = _xf(P(23.0, a, H + 0.3), a)
		add_child(holder)
		var dm: Material = HT.m("cream_s") if holder == cb else HT.m("ghost")
		HB.cyl(holder, Vector3(0, 0.8, 0), 0.12, 1.6, dm)
		var dish := HB.sph(holder, Vector3(0, 2.0, 0), 1.9, dm, 0.32)
		dish.rotation = Vector3(-0.5, 0, 0)
		HB.cyl(holder, Vector3(0, 2.6, 0.9), 0.04, 1.2, dm, Vector3(0.6, 0, 0))
	machines["comms_array"] = {"built": cb, "ghost": cg}

func _solar_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.12, 0.3)
	m.metallic = 0.6
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = Color(0.05, 0.12, 0.35)
	m.emission_energy_multiplier = 0.3
	return m

# ------------------------------------------------------------------ room shell
func _wall(h: Node3D, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> void:
	if y0 <= 0.0:
		y0 = -0.02   # tuck under the floor lip so no sliver shows
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var sx := x1 - x0
	var sz := z1 - z0
	if y0 < 1.0 and y1 > 1.0:
		HB.box(h, Vector3(cx, (y0 + 1.0) * 0.5, cz), Vector3(sx, 1.0 - y0, sz), HT.m("teal"))
		HB.box(h, Vector3(cx, (1.0 + y1) * 0.5, cz), Vector3(sx, y1 - 1.0, sz), HT.m("cream"))
	else:
		HB.box(h, Vector3(cx, (y0 + y1) * 0.5, cz), Vector3(sx, y1 - y0, sz), HT.m("cream") if y0 >= 1.0 else HT.m("teal"))

func _room_shell(k: int, h: Node3D) -> void:
	HB.box(h, Vector3(0, -0.1525, 4.0), Vector3(9.0, 0.295, 8.6), HT.m("floor"))
	var cs := HB.box(h, Vector3(0, H + 0.1525, 4.0), Vector3(9.6, 0.295, 8.8), HT.m("cream_s"))
	# front wall (door gap), side walls, back wall with two portholes
	_wall(h, -4.5, -1.7, 0.0, 0.3, 0.0, H)
	_wall(h, 1.7, 4.5, 0.0, 0.3, 0.0, H)
	_wall(h, -4.8, -4.5, -0.3, 8.3, 0.0, H)
	_wall(h, 4.5, 4.8, -0.3, 8.3, 0.0, H)
	_wall(h, -4.5, 4.5, 8.0, 8.3, 0.0, 1.375)
	_wall(h, -4.5, 4.5, 8.0, 8.3, 2.425, H)
	_wall(h, -4.5, -2.725, 8.0, 8.3, 1.375, 2.425)
	_wall(h, -1.675, 1.675, 8.0, 8.3, 1.375, 2.425)
	_wall(h, 2.725, 4.5, 8.0, 8.3, 1.375, 2.425)
	HB.porthole(h, Vector3(-2.2, 1.9, 8.0), Vector3(0, 0, -1), 0.5)
	HB.porthole(h, Vector3(2.2, 1.9, 8.0), Vector3(0, 0, -1), 0.5)
	for sx in [-4.45, 4.45]:
		HB.box(h, Vector3(sx * 1.0, 1.02, 4.0), Vector3(0.06, 0.06, 8.0), HT.m("chrome"), 0.0, false)
	var sm := HT.glow(Color(1.0, 0.9, 0.7), 1.1)
	strips.append({"m": sm, "e": 1.1})
	for sx in [-1.8, 1.8]:
		HB.box(h, Vector3(sx, H - 0.03, 4.0), Vector3(0.3, 0.05, 6.4), sm, 0.0, false)
	var l := HB.omni(h, Vector3(0, 2.9, 3.5), Color(1.0, 0.9, 0.75), 1.5, 9.5, true)
	lights.append({"n": l, "e": 1.5})
	var el := HB.omni(h, Vector3(0, 2.6, 6.0), Color(1.0, 0.1, 0.08), 0.0, 6.0)
	emerg.append(el)
	var beacon := Node3D.new()
	beacon.position = Vector3(0, 3.1, 7.6)
	h.add_child(beacon)
	alarm_beacons.append(beacon)
	HB.box(h, Vector3(0, 3.1, 7.8), Vector3(0.4, 0.3, 0.25), HT.m("cherry"), 0.0, false)

# ------------------------------------------------------------------ registry and helpers
func add_interactable(id: String, pos: Vector3, name_: String, room: int, extra := {}) -> void:
	var d := {"id": id, "pos": pos, "name": name_, "room": room}
	d.merge(extra)
	interactables.append(d)

func rpos(k: int, p: Vector3) -> Vector3:
	return (room_xf[k] as Transform3D) * p

func add_block(k: int, x0: float, x1: float, z0: float, z1: float) -> void:
	blocks.append({"room": k, "x0": x0, "x1": x1, "z0": z0, "z1": z1})

func dial_tex(red_low: bool) -> ImageTexture:
	var key := "l" if red_low else "h"
	if _dial_tex_cache.has(key):
		return _dial_tex_cache[key]
	var n := 160
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var px := (x + 0.5 - n * 0.5) / (n * 0.5)
			var py := (y + 0.5 - n * 0.5) / (n * 0.5)
			var r := sqrt(px * px + py * py)
			var c := Color(0, 0, 0, 0)
			if r <= 1.0:
				c = HT.CREAM
				var a := rad_to_deg(atan2(px, -py))
				if r > 0.94:
					c = HT.INK
				elif absf(a) <= 136.0:
					var t := (a + 135.0) / 270.0 * 20.0
					var f := absf(t - roundf(t))
					var major := int(roundf(t)) % 5 == 0
					if r > (0.62 if major else 0.74) and r < 0.9 and f < (0.13 if major else 0.08):
						c = HT.INK
					var frac := (a + 135.0) / 270.0
					if r > 0.9 and r <= 0.94 and ((red_low and frac < 0.2) or (not red_low and frac > 0.8)):
						c = HT.CHERRY
				if r < 0.07:
					c = HT.INK
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_dial_tex_cache[key] = t
	return t

## An analogue dial on a wall/console facing +Z of `parent`. key names the reading it follows.
func dial(parent: Node3D, pos: Vector3, r: float, key: String, label := "", red_low := true) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	HB.torus(holder, Vector3(0, 0, 0.02), r * 0.97, r * 1.12, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(r * 2.0, r * 2.0)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = dial_tex(red_low)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.emission_enabled = true
	m.emission_texture = m.albedo_texture
	m.emission = Color(0.55, 0.9, 0.7)
	m.emission_energy_multiplier = 0.25
	m.roughness = 0.4
	q.material_override = m
	q.position = Vector3(0, 0, 0.01)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(q)
	var piv := Node3D.new()
	piv.position = Vector3(0, 0, 0.03)
	holder.add_child(piv)
	var nd := HB.box(piv, Vector3(0, r * 0.38, 0), Vector3(r * 0.07, r * 0.8, 0.01), HT.m("cherry"), 0.0, false)
	nd.name = "needle"
	HB.cyl(piv, Vector3(0, 0, 0.01), r * 0.1, 0.02, HT.m("chrome"), Vector3(PI / 2, 0, 0))
	piv.rotation.z = deg_to_rad(135.0)
	needles.append({"n": piv, "key": key, "v": 0.0})
	if label != "":
		HB.label(holder, label, Vector3(0, -r * 0.5, 0.025), r * 0.22, HT.INK)
	return holder

func lever(parent: Node3D, pos: Vector3, mod_id: String, label := "") -> void:
	var h := Node3D.new()
	h.position = pos
	parent.add_child(h)
	HB.box(h, Vector3(0, 0, 0.0), Vector3(0.16, 0.34, 0.03), HT.m("bake"))
	HB.cyl(h, Vector3(0, 0, 0.03), 0.04, 0.05, HT.m("brass"), Vector3(PI / 2, 0, 0))
	var arm := Node3D.new()
	arm.position = Vector3(0, 0, 0.04)
	h.add_child(arm)
	HB.cyl(arm, Vector3(0, 0.1, 0), 0.015, 0.2, HT.m("chrome"))
	HB.sph(arm, Vector3(0, 0.21, 0), 0.032, HT.m("cherry"))
	lever_nodes[mod_id] = arm
	if label != "":
		HB.label(h, label, Vector3(0, -0.24, 0.02), 0.055, HT.CREAM, Vector3.ZERO, true)

func ghostify(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = HT.m("ghost")
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif c is Light3D or c is Label3D:
			c.queue_free()
		ghostify(c)

## Register a built/ghost pair for a module. `maker` is called twice.
func machine(mod_id: String, parent: Node3D, maker: Callable) -> void:
	var b := Node3D.new()
	var g := Node3D.new()
	parent.add_child(b)
	parent.add_child(g)
	maker.call(b)
	maker.call(g)
	ghostify(g)
	machines[mod_id] = {"built": b, "ghost": g}

# ------------------------------------------------------------------ dynamic state
func set_power_level(level: float, t: float) -> void:
	power_level = level
	var f := clampf(level, 0.0, 1.0)
	for d in lights:
		(d["n"] as OmniLight3D).light_energy = float(d["e"]) * f
	for d in strips:
		(d["m"] as StandardMaterial3D).emission_energy_multiplier = float(d["e"]) * f
	var e := (1.0 - f) * 1.1
	if alarm_on:
		e = 1.2 * (0.35 + 0.65 * (0.5 + 0.5 * sin(t * 6.0)))
	for l in emerg:
		(l as OmniLight3D).light_energy = e

func set_module_visual(id: String, built: bool) -> void:
	if machines.has(id):
		(machines[id]["built"] as Node3D).visible = built
		(machines[id]["ghost"] as Node3D).visible = not built

func _process(delta: float) -> void:
	flash_t += delta
	for n in needles:
		var v: float = clampf(float(readings.get(n["key"], 0.0)), 0.0, 1.0)
		n["v"] = lerpf(float(n["v"]), v, 1.0 - exp(-delta * 4.0))
		(n["n"] as Node3D).rotation.z = deg_to_rad(135.0 - 270.0 * float(n["v"]))
	for s in spinners:
		var sp: float = float(s["speed"])
		if s["key"] != "":
			sp *= float(readings.get(s["key"], 0.0))
		(s["n"] as Node3D).rotate_object_local(Vector3(s["axis"]).normalized(), sp * delta)
	for b in alarm_beacons:
		(b as Node3D).rotation.y += delta * 5.0
	for k in lever_nodes:
		var on: bool = bool(readings.get("on_" + str(k), false))
		var arm: Node3D = lever_nodes[k]
		arm.rotation.z = lerpf(arm.rotation.z, deg_to_rad(-35.0 if on else 35.0), 1.0 - exp(-delta * 12.0))
	if fab_arm != null:
		var busy: float = float(readings.get("fab_busy", 0.0))
		fab_arm.rotation.y = sin(flash_t * 1.3) * 0.6 * busy
	for i in shield_rings.size():
		var rn: Node3D = shield_rings[i]
		rn.rotate(Vector3(0.3 * i, 1.0, 0.2 * i).normalized(), delta * (0.4 + 2.5 * float(readings.get("shield_on", 0.0))) * (1 + i * 0.3))

# ------------------------------------------------------------------ walking
## Returns the floor height at p, or NAN when p is not standing room.
func floor_at(p: Vector3, on_cupola: bool) -> float:
	var xz := Vector2(p.x, p.z)
	var r := xz.length()
	if on_cupola:
		if r < 4.55 and r > 1.15:
			return CUP_Y
		return NAN
	if r > RI + 0.4 and r < RO - 0.4:
		return 0.0
	# spoke
	var a := SPOKE_A
	var rad := Vector2(cos(a), sin(a))
	var tang := Vector2(sin(a), -cos(a))
	var zs := xz.dot(rad)
	var xs := xz.dot(tang)
	if zs > 2.6 and zs < RI + 0.6 and absf(xs) < 1.3:
		return 0.0
	# spire base chamber
	if r < 4.0 and r > 1.75:
		return 0.0
	for k in 8:
		var xf: Transform3D = room_xf[k]
		var l: Vector3 = xf.affine_inverse() * p
		var inside := absf(l.x) < 4.1 and l.z > 0.4 and l.z < 7.6
		var door := absf(l.x) < 1.3 and l.z > -0.8 and l.z <= 0.5
		if inside or door:
			var blocked := false
			for b in blocks:
				if int(b["room"]) == k and l.x > float(b["x0"]) and l.x < float(b["x1"]) and l.z > float(b["z0"]) and l.z < float(b["z1"]):
					blocked = true
					break
			if not blocked:
				return 0.0
	return NAN

func room_at(p: Vector3) -> int:
	for k in 8:
		var l: Vector3 = (room_xf[k] as Transform3D).affine_inverse() * p
		if absf(l.x) < 4.6 and l.z > 0.2 and l.z < 8.2:
			return k
	return -1
