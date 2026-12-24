extends Node
## EVA: the player floats out of the airlock in a 1950s pressure suit with a thruster pack (full 6DOF zero-g,
## inertia with gentle auto-damping). The local ship node is repurposed as the player body (rocket hidden, the
## suit visual shown to everyone else), flown by this script through the ring debris field around Station Tomorrow.
## Numbers live in data/eva.json; upgrades are crafted items in the Sim stores (suit_tank, thruster_pack, ...).
## Controls: mouse look, WASD thrust, Space/Ctrl up/down, Q/E roll, Shift boost (propellant), X brake,
## hold LMB/F to cut, hold RMB/Z to scan wrecks for blueprints, R oxygen canister, T propellant canister,
## G dock at the airlock, V toggle third person, F9 debug toggle. Gamepad: sticks, RT cut, LT scan,
## A/B up/down, RB boost, LB brake, X scan, Y dock, D-pad up/down canisters.
## Entry points: game.start_eva() / game.end_eva().
const Suit = preload("res://scripts/eva/suit_builder.gd")
const Pod = preload("res://scripts/eva/pod_builder.gd")
const Field = preload("res://scripts/eva/debris_field.gd")
const Station = preload("res://scripts/eva/station_exterior.gd")
const MN = preload("res://scripts/sim/mining.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const CR = preload("res://scripts/sim/crafting.gd")

signal eva_started
signal eva_ended(summary: Dictionary)

const ZONE_ANGLE := 2.1
const ZONE_RADIUS_K := 1.95      # zone distance from Saturnia centre, in giant radii (inside the rings)
var zone_height := 26000.0       # above the ring plane: edge-on enough to feel like the rings, high enough to see them
const BODY_R := 0.65
const MOUSE_SENS := 0.0022

var game: Node
var active := false
var st: Dictionary = {}          # computed suit stats (base + upgrades)
var o2 := 100.0
var prop := 100.0
var integ := 100.0               # suit integrity
var can_o2 := 0                  # carried oxygen canisters
var can_prop := 0
var cargo: Array = []            # debris ids, one per unit
var scripted := false
var cmd := {}                    # tests: fwd strafe lift pitch yaw roll mine scan boost brake
var mine_speed := 1.0
var vel := Vector3.ZERO
var zone: Node3D
var sat_light: DirectionalLight3D
var field: Node3D
var station: Dictionary = {}
var pod: Node3D                  # the suit visual
var target: Dictionary = {}
var candidate: Dictionary = {}
var scan_cand: Dictionary = {}
var scan_prog := 0.0
var scan_msg := ""
var scan_msg_t := 0.0
var shower_left := 0.0
var storm_left := 0.0
var projectiles: Array = []
var orbs: Array = []
var last_deposit := {}
var clock := 0.0
var hud: Control
var banner_t := 0.0
var banner_text := ""
var flash := 0.0
var shake := 0.0
var zone_idx := 0
var zone_name := ""
var signal_q := 1.0              # beacon signal quality: 1 near home, flickers in the deep
var hypoxia := 0.0
var black := 0.0                 # >0 while blacking out (fade timer)
var black_cause := ""
var margin := 0.0                # seconds of oxygen left after a straight-line return
var third_person := false
var near_airlock := false
var _saved := {}
var _roll_v := 0.0
var _mouse := Vector2.ZERO
var _cam_basis := Basis.IDENTITY
var _beam: MeshInstance3D
var _beam_core: MeshInstance3D
var _beam_light: OmniLight3D
var _sparks: CPUParticles3D
var _lamp: SpotLight3D
var _beam_on := false
var _warned := {}
var _shower_acc := 0.0
var _dust_acc := 0.0
var _pending := {}
var _pend_scan := {}
var _rng := RandomNumberGenerator.new()

class EvaHud extends Control:
	var e: Node
	var font: Font
	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(_d: float) -> void:
		visible = e.active
		size = get_viewport_rect().size
		if visible:
			queue_redraw()
	func _t(p: Vector2, s: String, sz := 16, c := Color(0.97, 0.92, 0.78)) -> void:
		draw_string(font, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, 0.6))
		draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)
	func _gauge(p: Vector2, label: String, v: float, vmax: float, col: Color, extra := "") -> void:
		var f := clampf(v / maxf(vmax, 1.0), 0.0, 1.0)
		var low := f < 0.25
		if low and int(Time.get_ticks_msec() / 250) % 2 == 0:
			col = Color(1, 0.2, 0.15)
		draw_rect(Rect2(p, Vector2(210, 14)), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(206.0 * f, 10)), col)
		_t(p + Vector2(0, -5), "%s  %d%s" % [label, int(v), extra], 14)
	func _draw() -> void:
		var s := size
		var teal := Color(0.25, 0.8, 0.75)
		var cherry := Color(0.9, 0.15, 0.18)
		var amber := Color(1.0, 0.8, 0.4)
		var rate: float = e.o2_rate()
		_gauge(Vector2(30, s.y - 120), "O2", e.o2, e.st["o2"], teal, "   %ds" % int(e.o2 / maxf(rate, 0.01)))
		_gauge(Vector2(30, s.y - 86), "PROPELLANT", e.prop, e.st["prop"], Color(1.0, 0.7, 0.3))
		_gauge(Vector2(30, s.y - 52), "SUIT", e.integ, 100.0, Color(0.9, 0.9, 0.85))
		_t(Vector2(30, s.y - 22), "[R] O2 canister x%d    [T] propellant x%d" % [e.can_o2, e.can_prop], 14, Color(teal, 0.9))
		# crosshair / cutter
		var c := s * 0.5
		var lock: bool = not e.target.is_empty()
		draw_arc(c, 16.0, 0, TAU, 32, Color(cherry if lock else teal, 0.7), 2.0)
		draw_circle(c, 2.0, Color(teal, 0.9))
		if lock:
			draw_arc(c, 24.0, -PI / 2, -PI / 2 + TAU * float(e.target["prog"]), 48, amber, 4.0)
		if e.scan_prog > 0.0:
			draw_arc(c, 32.0, -PI / 2, -PI / 2 + TAU * e.scan_prog, 48, Color(0.5, 1.0, 0.95), 4.0)
		var cand: Dictionary = e.target if lock else e.candidate
		if not cand.is_empty():
			var def: Dictionary = SD.debris().get(cand["id"], {})
			var nm: String = cand["name"] if cand["name"] != "" else String(def.get("name", cand["id"]))
			_t(c + Vector2(40, 6), "%s   %d m" % [nm, int(e.eye().distance_to(cand["node"].global_position))], 16)
			if int(def.get("tool_min", 0)) > e.tool_level():
				_t(c + Vector2(40, 26), "NEEDS A BETTER CUTTER (fabricate one)", 14, cherry)
			elif not lock:
				_t(c + Vector2(40, 26), "hold LMB / F to cut", 14, Color(teal, 0.9))
		if not e.scan_cand.is_empty() and not lock:
			_t(c + Vector2(40, 48 if not cand.is_empty() else 8), "BLUEPRINT SIGNAL: hold RMB / Z to scan  (%d m)" % int(e.eye().distance_to(e.scan_cand["node"].global_position)), 14, Color(0.5, 1.0, 0.95))
		# cargo
		_t(Vector2(s.x - 330, s.y - 120), "CARGO  %d / %d" % [e.cargo.size(), e.st["cargo"]], 18)
		for i in int(e.st["cargo"]):
			draw_rect(Rect2(Vector2(s.x - 330 + (i % 14) * 22, s.y - 104 + (i / 14) * 12), Vector2(18, 9)), Color(0.97, 0.85, 0.5, 0.9) if i < e.cargo.size() else Color(0, 0, 0, 0.45))
		var cnt := {}
		for id in e.cargo:
			cnt[id] = int(cnt.get(id, 0)) + 1
		var ly := 0
		for id in cnt:
			_t(Vector2(s.x - 330, s.y - 62 + ly * 17), "%s x%d" % [SD.debris().get(id, {}).get("name", id), cnt[id]], 13, Color(0.95, 0.9, 0.75, 0.9))
			ly += 1
			if ly > 2:
				break
		# airlock beacon and return margin
		var cam: Camera3D = e.game.cam
		var al: Vector3 = e.airlock_global()
		var ad: float = e.eye().distance_to(al)
		var q: float = e.signal_q
		var flick: bool = q >= 0.99 or randf() < q
		var dtxt := "%d m" % int(ad)
		if q < 0.5 and randf() > q + 0.2:
			dtxt = "%d m" % (int(ad) + randi_range(-120, 120))
		var mcol := teal if e.margin > 15.0 else (amber if e.margin > 0.0 else cherry)
		_t(Vector2(s.x - 330, s.y - 38), "AIRLOCK %s    SPEED %d m/s" % [dtxt if flick else "-- SIGNAL --", int(e.vel.length())], 15)
		_t(Vector2(s.x - 330, s.y - 20), "RETURN MARGIN  %s%ds" % ["+" if e.margin >= 0 else "", int(e.margin)], 14, mcol)
		if flick:
			var sp := cam.unproject_position(al)
			var on_screen: bool = not cam.is_position_behind(al) and sp.x > 30 and sp.x < s.x - 30 and sp.y > 30 and sp.y < s.y - 30
			if on_screen:
				draw_arc(sp, 10, 0, TAU, 20, teal, 2.0)
				draw_line(sp + Vector2(0, -16), sp + Vector2(0, -10), teal, 2.0)
				_t(sp + Vector2(14, 4), "AIRLOCK  %s" % dtxt, 13, Color(teal, 0.9))
			else:
				var dir3: Vector3 = cam.global_basis.inverse() * (al - cam.global_position)
				var d2 := Vector2(dir3.x, -dir3.y)
				if d2.length() < 0.001:
					d2 = Vector2(0, 1)
				d2 = d2.normalized()
				var edge := c + d2 * minf(s.x, s.y) * 0.42
				var perp := Vector2(-d2.y, d2.x)
				draw_colored_polygon(PackedVector2Array([edge + d2 * 16, edge - d2 * 8 + perp * 11, edge - d2 * 8 - perp * 11]), Color(teal, 0.9))
				_t(edge + Vector2(-26, 30) if d2.y < 0.5 else edge + Vector2(-26, -14), "HOME " + dtxt, 13, Color(teal, 0.9))
		if e.near_airlock:
			_t(Vector2(s.x * 0.5 - 170, s.y - 150), "PRESS G TO ENTER THE AIRLOCK", 22, teal)
		# zone and hazard readouts
		_t(Vector2(s.x * 0.5 - 90, 36), e.zone_name, 18, Color(0.7, 0.95, 0.9, 0.9) if e.zone_idx < 2 else cherry)
		for p in e.projectiles:
			var rel: Vector3 = p["node"].global_position - e.eye()
			var rv: Vector3 = p["vel"] - e.vel
			var tm: float = -rel.dot(rv) / maxf(rv.length_squared(), 0.01)
			if tm > 0.0 and tm < 7.0 and (rel + rv * tm).length() < 6.0 and not cam.is_position_behind(p["node"].global_position):
				var qq := cam.unproject_position(p["node"].global_position)
				draw_polyline(PackedVector2Array([qq + Vector2(0, -12), qq + Vector2(12, 0), qq + Vector2(0, 12), qq + Vector2(-12, 0), qq + Vector2(0, -12)]), cherry, 3.0)
				_t(qq + Vector2(16, 4), "%.1fs" % tm, 14, cherry)
		var hz: Dictionary = e.hazard()
		if not hz.is_empty():
			var txt: String = "%s  IN %ds - RETURN TO THE AIRLOCK" % [str(hz["name"]).to_upper(), int(hz["left"])] if hz["phase"] == "warn" else "%s  %ds" % [str(hz["name"]).to_upper(), int(hz["left"])]
			_t(Vector2(s.x * 0.5 - 220, 64), txt, 18, cherry)
		if e.banner_t > 0.0:
			_t(Vector2(s.x * 0.5 - 220, 96), e.banner_text, 22, Color(amber, clampf(e.banner_t, 0, 1)))
		if e.scan_msg_t > 0.0:
			_t(Vector2(s.x * 0.5 - 240, 126), e.scan_msg, 20, Color(0.5, 1.0, 0.95, clampf(e.scan_msg_t, 0, 1)))
		if (e.o2 < e.st["o2"] * 0.25 or e.prop < 15.0) and e.hypoxia <= 0.0:
			if int(Time.get_ticks_msec() / 400) % 2 == 0:
				_t(Vector2(s.x * 0.5 - 100, 160), "LOW O2" if e.o2 < e.st["o2"] * 0.25 else "LOW PROPELLANT", 26, cherry)
		if e.hypoxia > 0.0:
			var k: float = clampf(e.hypoxia / 6.0, 0.0, 1.0)
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.25 + 0.55 * k))
			_t(Vector2(s.x * 0.5 - 200, s.y * 0.5 - 90), "OXYGEN DEPLETED - [R] CANISTER", 28, cherry)
		if e.flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, s), Color(1, 0.1, 0.05, e.flash * 0.35))
		if e.black > 0.0:
			draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, clampf(1.0 - e.black / 2.0, 0.0, 1.0)))

func _ready() -> void:
	_rng.seed = 4242
	Sim.event_warned.connect(_on_warned)
	Sim.event_started.connect(_on_started)
	Sim.event_resolved.connect(_on_resolved)
	Sim.request_done.connect(_on_request_done)
	Net.pose_received.connect(_on_pose)
	Net.note_received.connect(_on_note)

func setup(g: Node) -> void:
	game = g
	hud = EvaHud.new()
	hud.e = self
	hud.font = g.hud.font
	hud.visible = false
	g.hud.add_child(hud)

# ---------------------------------------------------------------- stats

func _who() -> String:
	return str(Net.local_id())

## Suit stats from data/eva.json plus the upgrade items currently in the station stores.
func calc_stats() -> Dictionary:
	var base: Dictionary = SD.eva().get("suit", {})
	var up: Dictionary = SD.eva().get("upgrades", {})
	var res: Dictionary = Sim.state()["res"] if Sim.core else {}
	var r := {"o2": float(base["o2"]), "prop": float(base["prop"]), "accel_m": 1.0, "speed_m": 1.0, "cargo": int(base["cargo"]),
		"cutter": float(base["cutter_speed"]), "range": float(base["cutter_range"])}
	for item in up:
		if float(res.get(item, 0.0)) >= 1.0:
			var u: Dictionary = up[item]
			r["o2"] += float(u.get("o2", 0.0))
			r["prop"] += float(u.get("prop", 0.0))
			r["accel_m"] += float(u.get("accel", 0.0))
			r["speed_m"] += float(u.get("max_speed", 0.0))
			r["cargo"] += int(u.get("cargo", 0))
			r["cutter"] += float(u.get("cutter", 0.0))
			r["range"] += float(u.get("range", 0.0))
	return r

func suit() -> Dictionary:
	return SD.eva().get("suit", {})

func tool_level() -> int:
	return MN.tool_level(Sim.state()) if Sim.core else 0

## Current oxygen burn per second (zone, exertion and suit leaks).
func o2_rate() -> float:
	var zs: Array = SD.eva().get("zones", [])
	var zm: float = float(zs[zone_idx]["o2_mult"]) if zone_idx < zs.size() else 1.0
	var leak: float = float(suit().get("leak_mult", 1.5)) if integ < 50.0 else 1.0
	return float(suit().get("o2_drain", 0.5)) * zm * leak * (1.0 + 0.25 * _thrust_mag)

var _thrust_mag := 0.0

# ---------------------------------------------------------------- zone / entry

func airlock_global() -> Vector3:
	return zone.to_global(station["airlock"])

func eye() -> Vector3:
	return game.ship.global_position + game.ship.global_basis * Vector3(0, 0.55, -0.1)

func _ensure_zone() -> void:
	if zone != null:
		return
	var gr: Node3D = game.celestial.giant_root
	zone = Node3D.new()
	zone.name = "EvaZone"
	var rr: float = game.GIANT_R * ZONE_RADIUS_K
	zone.position = Vector3(cos(ZONE_ANGLE) * rr, zone_height, sin(ZONE_ANGLE) * rr)
	gr.add_child(zone)
	# local -Z points at Saturnia (in the ring plane), +X along the ring tangent
	var inward := Vector3(-zone.position.x, 0, -zone.position.z).normalized()
	zone.basis = Basis.looking_at(inward, Vector3.UP)
	station = Station.build(zone)
	# Saturnshine: warm bounce light from the giant fills the shadow sides of the station and rocks
	sat_light = DirectionalLight3D.new()
	sat_light.light_color = Color(1.0, 0.8, 0.6)
	sat_light.light_energy = 0.9
	sat_light.shadow_enabled = false
	sat_light.visible = false
	zone.add_child(sat_light)
	sat_light.transform = Transform3D(Basis.looking_at(Vector3(0.0, -0.15, 1.0).normalized(), Vector3.UP), Vector3.ZERO)
	field = Field.new()
	field.name = "DebrisField"
	zone.add_child(field)
	field.build(1957, 150, spawn_local(), spawn_dir_local())

func spawn_local() -> Vector3:
	return station["airlock"] + Vector3(6, 1, 0) if not station.is_empty() else Vector3(48, 1, 0)

func spawn_dir_local() -> Vector3:
	return Vector3(0.75, 0.05, -0.65).normalized()

func start_eva() -> void:
	if active:
		return
	if not game.started:
		game.start_flight()
	_ensure_zone()
	sat_light.visible = true
	var s: Node3D = game.ship
	_saved = {"abs": game.abs_of(s.global_position), "basis": s.global_basis, "vel": s.velocity, "frozen": s.frozen}
	active = true
	st = calc_stats()
	_load_suit()
	integ = 100.0
	vel = Vector3.ZERO
	hypoxia = 0.0
	black = 0.0
	zone_idx = 0
	_warned.clear()
	s.frozen = true
	s.set_meta("eva", true)
	game.ship_input.enabled = false
	s.get_child(0).visible = false
	if pod == null:
		pod = Suit.build()
		s.add_child(pod)
		s._layer(pod)
		_make_beam()
	_lamp = SpotLight3D.new()
	_lamp.spot_range = 70.0
	_lamp.spot_angle = 36.0
	_lamp.light_energy = 2.2
	_lamp.light_color = Color(1.0, 0.95, 0.85)
	game.cam.add_child(_lamp)
	third_person = false
	pod.visible = false
	var f := zone.global_basis * spawn_dir_local()
	s.global_transform = Transform3D(Basis.looking_at(f, zone.global_basis.y), zone.to_global(spawn_local()))
	game._floating_origin()
	_cam_basis = s.global_basis
	game.cam.set_process(false)
	game.cam.fov = 80.0
	game.hud.panel.visible = false
	for ev in Sim.state()["events"]:
		if ev["id"] == "ring_shower" and ev["phase"] == "active":
			shower_left = maxf(float(ev["left"]), 5.0)
		elif ev["id"] == "micrometeoroid_storm" and ev["phase"] == "active":
			storm_left = maxf(float(ev["left"]), 5.0)
	if not game.autostart:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sim.request("eva_flag", {"flag": "eva_out"}, _who())
	_banner("EVA  -  the airlock beacon is always on. Watch your O2.")
	eva_started.emit()

## Airlock cycle: tops up the suit from the station (costs station O2 and power) and loads spare canisters.
func _load_suit() -> void:
	var want_o2: float = st["o2"]
	var want_p: float = st["prop"]
	var r: Dictionary = Sim.request("suit_refill", {"o2": want_o2, "prop": want_p}, _who())
	if r.get("pending", false):   # co-op client: the host books it, we trust a full tank
		o2 = want_o2
		prop = want_p
		can_o2 = 0
		can_prop = 0
		return
	o2 = maxf(float(r.get("o2", 0.0)), 12.0)
	prop = maxf(float(r.get("prop", 0.0)), 12.0)
	if r.get("short", false):
		_banner("Station reserves are low: suit only partly filled")
	var n: int = int(suit().get("canister_carry", 2))
	can_o2 = int(Sim.request("suit_take", {"item": "o2_canister", "n": n}, _who()).get("n", 0))
	can_prop = int(Sim.request("suit_take", {"item": "prop_canister", "n": n}, _who()).get("n", 0))

## Return to the airlock. dock=true deposits cargo into the station; lose_cargo drops it (blackout).
func end_eva(dock := true, lose_cargo := false, blackout := false) -> Dictionary:
	if not active:
		return {}
	var sum := {"cargo_units": cargo.size(), "lost": lose_cargo, "blackout": blackout}
	active = false
	if dock and not lose_cargo:
		sum["deposit"] = deposit_cargo()
	elif lose_cargo:
		cargo.clear()
	if not lose_cargo and (can_o2 > 0 or can_prop > 0):
		Sim.request("suit_give", {"items": {"o2_canister": can_o2, "prop_canister": can_prop}}, _who())
	if blackout:
		Sim.request("blackout", {}, _who())
	can_o2 = 0
	can_prop = 0
	black = 0.0
	hypoxia = 0.0
	_beam_set(false)
	sat_light.visible = false
	if _lamp != null:
		_lamp.queue_free()
		_lamp = null
	for o in orbs:
		o["node"].queue_free()
	orbs.clear()
	for p in projectiles:
		p["node"].queue_free()
	projectiles.clear()
	var s: Node3D = game.ship
	s.remove_meta("eva")
	pod.visible = false
	s.get_child(0).visible = true
	s.frozen = _saved["frozen"]
	var pad: Vector3 = game.planet_center() + Vector3(0, game.PLANET_R + 8.4, 0)
	# the rocket parks back on the pad (the habitat build overrides where the player reappears)
	s.teleport(pad, Basis(Vector3.RIGHT, PI / 2.0))
	game.ship_input.enabled = true
	game.cam.set_process(true)
	game.hud.panel.visible = true
	game._floating_origin()
	game.cam.snap()
	eva_ended.emit(sum)
	if blackout:
		_say("YOU BLACKED OUT", black_cause + ". You wake in the airlock. Cargo lost.")
	return sum

func _say(title: String, text: String) -> void:
	if game.habitat != null and not active and game.habitat.hud != null:
		game.habitat.hud.show_toast("%s  %s" % [title, text], false)
	else:
		game.hud.announce(title, text)

## Sends every cargo unit to the sim as a "mine" request (host-authoritative; clients forward).
func deposit_cargo() -> Dictionary:
	var sum := {"n": 0, "pending": 0, "yields": {}, "failed": 0}
	var rest: Array = []
	for id in cargo:
		var r: Dictionary = Sim.request("mine", {"debris": id}, _who())
		if r.get("pending", false):
			sum["pending"] += 1
			_pending[int(r["req"])] = sum
		elif r.get("ok", false):
			_add_yields(sum, r)
		else:
			sum["failed"] += 1
			sum["msg"] = r.get("msg", "")
			rest.append(id)
	cargo = rest
	last_deposit = sum
	if sum["pending"] == 0:
		_announce_deposit(sum)
	return sum

func _add_yields(sum: Dictionary, r: Dictionary) -> void:
	sum["n"] += 1
	var y: Dictionary = r.get("yields", {})
	for k in y:
		sum["yields"][k] = float(sum["yields"].get(k, 0.0)) + float(y[k])

func _on_request_done(req: int, _a: String, _args: Dictionary, r: Dictionary) -> void:
	if _pend_scan.has(req):
		_pend_scan.erase(req)
		_scan_result(r)
		return
	if not _pending.has(req):
		return
	var sum: Dictionary = _pending[req]
	_pending.erase(req)
	sum["pending"] -= 1
	if r.get("ok", false):
		_add_yields(sum, r)
	else:
		sum["failed"] += 1
		sum["msg"] = r.get("msg", "")
	if sum["pending"] == 0:
		_announce_deposit(sum)

func _announce_deposit(sum: Dictionary) -> void:
	var parts: PackedStringArray = []
	for k in sum["yields"]:
		parts.append("%d %s" % [int(sum["yields"][k]), k])
	_say("CARGO DEPOSITED", ", ".join(parts) if not parts.is_empty() else str(sum.get("msg", "nothing")))

# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += (e as InputEventMouseMotion).relative
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_F9:
				if active:
					end_eva()
				else:
					start_eva()
			KEY_G:
				if active:
					try_dock()
			KEY_R:
				if active:
					use_canister("o2")
			KEY_T:
				if active:
					use_canister("prop")
			KEY_V:
				if active:
					third_person = not third_person
					pod.visible = third_person
	elif e is InputEventJoypadButton and e.pressed and active:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_Y: try_dock()
			JOY_BUTTON_DPAD_UP: use_canister("o2")
			JOY_BUTTON_DPAD_DOWN: use_canister("prop")

func use_canister(kind: String) -> bool:
	if black > 0.0:
		return false
	if kind == "o2" and can_o2 > 0:
		can_o2 -= 1
		o2 = minf(st["o2"], o2 + float(suit().get("canister_o2", 45)))
		hypoxia = 0.0
		_warned.erase("o2")
		_banner("Oxygen canister: +%d O2" % int(suit().get("canister_o2", 45)))
		return true
	if kind == "prop" and can_prop > 0:
		can_prop -= 1
		prop = minf(st["prop"], prop + float(suit().get("canister_prop", 50)))
		_warned.erase("prop")
		_banner("Propellant canister: +%d" % int(suit().get("canister_prop", 50)))
		return true
	_banner("No canister to use")
	return false

func dist_to_airlock() -> float:
	return eye().distance_to(airlock_global())

func try_dock() -> bool:
	if active and black <= 0.0 and dist_to_airlock() < float(suit().get("dock_range", 26.0)):
		end_eva(true)
		return true
	_banner("Too far from the airlock")
	return false

func _axis(i: int) -> float:
	var v := Input.get_joy_axis(0, i)
	return v if absf(v) > 0.18 else 0.0

func _inp(dt: float) -> Dictionary:
	if scripted:
		var c: Dictionary = cmd
		return {"fwd": float(c.get("fwd", 0)), "strafe": float(c.get("strafe", 0)), "lift": float(c.get("lift", 0)),
			"look": Vector2(float(c.get("yaw", 0)), -float(c.get("pitch", 0))) * 1.3 * dt, "roll": float(c.get("roll", 0)),
			"mine": bool(c.get("mine", false)), "scan": bool(c.get("scan", false)), "boost": bool(c.get("boost", false)), "brake": bool(c.get("brake", false))}
	var k := func(key: int) -> float: return 1.0 if Input.is_physical_key_pressed(key) else 0.0
	var look := _mouse * MOUSE_SENS
	_mouse = Vector2.ZERO
	look += Vector2(_axis(JOY_AXIS_RIGHT_X), _axis(JOY_AXIS_RIGHT_Y)) * 2.2 * dt
	look += Vector2(k.call(KEY_RIGHT) - k.call(KEY_LEFT), k.call(KEY_DOWN) - k.call(KEY_UP)) * 1.4 * dt
	var pad_up := 1.0 if Input.is_joy_button_pressed(0, JOY_BUTTON_A) else 0.0
	var pad_dn := 1.0 if Input.is_joy_button_pressed(0, JOY_BUTTON_B) else 0.0
	return {"fwd": clampf(k.call(KEY_W) - k.call(KEY_S) - _axis(JOY_AXIS_LEFT_Y), -1, 1),
		"strafe": clampf(k.call(KEY_D) - k.call(KEY_A) + _axis(JOY_AXIS_LEFT_X), -1, 1),
		"lift": clampf(k.call(KEY_SPACE) - k.call(KEY_CTRL) + pad_up - pad_dn, -1, 1), "look": look,
		"roll": clampf(k.call(KEY_E) - k.call(KEY_Q), -1, 1),
		"mine": Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_F) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4,
		"scan": Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_Z) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4 or Input.is_joy_button_pressed(0, JOY_BUTTON_X),
		"boost": Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER),
		"brake": Input.is_physical_key_pressed(KEY_X) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)}

## Test helper: point the player at a world position.
func face(p: Vector3) -> void:
	var s: Node3D = game.ship
	s.global_transform = Transform3D(Basis.looking_at((p - s.global_position).normalized(), zone.global_basis.y), s.global_position)

# ---------------------------------------------------------------- simulation

func _physics_process(dt: float) -> void:
	if not active:
		return
	clock += dt
	var i: Dictionary = _inp(dt) if black <= 0.0 else {}
	var s: Node3D = game.ship
	# attitude: direct mouse look, rolled with smoothing
	var look: Vector2 = i.get("look", Vector2.ZERO)
	_roll_v = lerpf(_roll_v, float(i.get("roll", 0)) * 1.4, 1.0 - exp(-dt * 8.0))
	var q := s.global_basis.get_rotation_quaternion()
	q = q * Quaternion(Vector3.RIGHT, -look.y) * Quaternion(Vector3.UP, -look.x) * Quaternion(Vector3.BACK, -_roll_v * dt)
	var b := Basis(q.normalized())
	# translation: thrust with inertia, gentle auto-damping, boost and reserve cold gas
	var thrust := Vector3(float(i.get("strafe", 0)), float(i.get("lift", 0)), -float(i.get("fwd", 0)))
	if thrust.length() > 1.0:
		thrust = thrust.normalized()
	var has_prop := prop > 0.0
	var boost: bool = bool(i.get("boost", false)) and has_prop and thrust.length() > 0.05
	var su: Dictionary = suit()
	var boost_m: float = float(su["boost_mult"])
	var pw := 1.0 if has_prop else float(su["reserve_thrust"])
	vel += b * thrust * float(su["accel"]) * float(st["accel_m"]) * (boost_m if boost else 1.0) * pw * dt
	var braking: bool = bool(i.get("brake", false))
	var damp: float = float(su["damp"]) + (float(su["idle_damp"]) if thrust.length() < 0.05 else 0.0) + (float(su["brake_damp"]) if braking else 0.0)
	vel *= exp(-damp * dt)
	var vmax: float = float(su["max_speed"]) * float(st["speed_m"]) * (boost_m if boost else 1.0) * (1.0 if has_prop else 0.45)
	if vel.length() > vmax:
		vel -= vel.normalized() * (vel.length() - vmax) * (1.0 - exp(-4.0 * dt))
	var rel_l := zone.to_local(s.global_position)
	var leash: float = float(su["leash"])
	if rel_l.length() > leash:   # beyond the beacon's reach: a soft tether pulls you back
		vel += -(zone.global_basis * rel_l.normalized()) * 12.0 * dt
	var pos := s.global_position + vel * dt
	pos = _collide(pos)
	s.global_transform = Transform3D(b, pos)
	s.velocity = vel
	_thrust_mag = thrust.length() * (1.6 if boost else 1.0)
	s.throttle = _thrust_mag
	Suit.set_thrust(pod, minf(_thrust_mag * 0.6, 1.0))
	# consumables
	if has_prop:
		prop = maxf(0.0, prop - float(su["prop_drain"]) * thrust.length() * (3.0 if boost else 1.0) * dt)
		if braking and vel.length() > 0.5:
			prop = maxf(0.0, prop - float(su["brake_drain"]) * dt)
	_update_zone(dt)
	o2 = maxf(0.0, o2 - o2_rate() * dt)
	_update_margin()
	_check_levels(dt)
	field.update(Sim.state()["time"] if Sim.core else clock, dt)
	near_airlock = black <= 0.0 and dist_to_airlock() < float(su["dock_range"])
	_mine(dt, bool(i.get("mine", false)))
	_scan(dt, bool(i.get("scan", false)) and not bool(i.get("mine", false)))
	_update_hazards(dt)
	banner_t = maxf(0.0, banner_t - dt)
	scan_msg_t = maxf(0.0, scan_msg_t - dt)
	flash = maxf(0.0, flash - dt * 1.5)
	shake = maxf(0.0, shake - dt * 2.0)
	if black > 0.0:
		black -= dt
		if black <= 0.0:
			end_eva(false, true, true)

func _update_zone(dt: float) -> void:
	var r: float = zone.to_local(game.ship.global_position).length()
	var zi: int = Field.zone_of(r)
	if zi != zone_idx or zone_name == "":
		zone_idx = zi
		zone_name = str(SD.eva()["zones"][zi]["name"])
		if zi == 2 and not _warned.has("deep"):
			_warned["deep"] = true
			_banner("THE DEEP: the beacon fades, the dust bites, the oxygen burns faster.")
			Sim.request("eva_flag", {"flag": "eva_deep"}, _who())
	var sig := 1.0 if zi == 0 else (0.85 if zi == 1 else 0.3)
	if r < 320.0:
		sig = 1.0
	signal_q = sig

## Seconds of oxygen that would remain after flying straight back at cruise speed.
func _update_margin() -> void:
	var cruise: float = float(suit()["max_speed"]) * float(st["speed_m"]) * 0.6
	var need: float = maxf(0.0, dist_to_airlock() - float(suit()["dock_range"])) / cruise
	margin = (o2 - need * o2_rate() * 1.0) / maxf(o2_rate(), 0.01)
	if margin < 0.0 and not _warned.has("turn") and o2 > 1.0:
		_warned["turn"] = true
		_say("TURN BACK", "oxygen will not last the trip home")
	elif margin > 12.0:
		_warned.erase("turn")

## Body vs station hull (cylinder, wheel torus, solar wings) and drifting rocks.
func _collide(pos: Vector3) -> Vector3:
	var pl := zone.to_local(pos)
	var push := Vector3.ZERO
	var rr := BODY_R + 0.15
	# drum: x in [-35, 35.6], radius 10.2 (flat +X face, round -X hub)
	var rho := Vector2(pl.y, pl.z).length()
	if pl.x > -35.0 and pl.x < 36.1 + rr and rho < 10.2 + rr:
		var radial: float = 10.2 + rr - rho
		var axial: float = 36.1 + rr - pl.x
		if axial < radial and pl.x > 0.0:
			push = Vector3(axial, 0, 0)
		elif rho > 0.001:
			var dir := Vector3(0, pl.y, pl.z) / rho
			push = dir * radial
		else:
			push = Vector3(0, radial, 0)
	elif pl.x <= -35.0:
		var hub := pl - Vector3(-35.0, 0, 0)
		if hub.length() < 10.2 + rr and hub.length() > 0.001:
			push = hub.normalized() * (10.2 + rr - hub.length())
	# wheel torus around the X axis through (-8,0,0): ring radius 36, tube 3
	var tq := pl - Vector3(-8.0, 0, 0)
	var trho := Vector2(tq.y, tq.z).length()
	if trho > 0.001:
		var cx := Vector3(0, tq.y, tq.z) / trho * 36.0
		var dv := tq - cx
		if dv.length() < 3.0 + rr and dv.length() > 0.001:
			push = dv.normalized() * (3.0 + rr - dv.length())
	# solar wings (thin boxes)
	for sg in [-1.0, 1.0]:
		var c := Vector3(-22.0, 14.0 * sg, 0)
		var d := pl - c
		if absf(d.x) < 7.0 + rr and absf(d.y) < 0.15 + rr and absf(d.z) < 20.0 + rr:
			push = Vector3(0, (0.15 + rr - absf(d.y)) * signf(d.y if d.y != 0.0 else sg), 0)
	if push != Vector3.ZERO:
		var n_l := push.normalized()
		var n_g: Vector3 = (zone.global_basis * n_l).normalized()
		var vn := vel.dot(n_g)
		if vn < 0.0:
			if -vn > 5.0:
				_damage(-vn * 0.9)
			vel -= n_g * vn * 1.25
		pos = zone.to_global(pl + push)
	var hit := func(center: Vector3, r: float) -> void:
		var d := pos - center
		var dist := d.length()
		if dist < r + rr and dist > 0.001:
			var n := d / dist
			var vn := vel.dot(n)
			if vn < 0.0:
				if -vn > 5.0:
					_damage(-vn * 0.9)
				vel -= n * vn * 1.25
			pos = center + n * (r + rr)
	for c in field.chunks:
		if not c["alive"] or c["id"] == "o2_cache":
			continue
		var n3: Node3D = c["node"]
		hit.call(n3.global_position, float(c["rad"]) * lerpf(1.0, 0.4, c["prog"]) * 0.85)
	return pos

func _damage(amount: float) -> void:
	integ = maxf(0.0, integ - amount)
	flash = 1.0
	shake = 1.0
	if integ <= 0.0 and black <= 0.0:
		_blackout("Suit breach")

func _blackout(cause: String) -> void:
	if black > 0.0:
		return
	black = 2.0
	black_cause = cause
	_beam_set(false)

func _check_levels(dt: float) -> void:
	var o2max: float = st["o2"]
	for k in [["o2", o2, o2max * 0.25, "LOW OXYGEN", "return to the airlock"], ["prop", prop, 15.0, "LOW PROPELLANT", "reserve cold gas only"]]:
		if float(k[1]) < float(k[2]) and not _warned.has(k[0]):
			_warned[k[0]] = true
			_say(k[3], k[4])
	if o2 <= 0.0 and black <= 0.0:
		hypoxia += dt
		if hypoxia >= float(suit()["hypoxia_secs"]):
			_blackout("Oxygen depleted")
	else:
		hypoxia = 0.0

func _banner(t: String) -> void:
	banner_text = t
	banner_t = 3.5

# ---------------------------------------------------------------- cutter

func _pick(max_deg: float, reach: float, want_bp := false) -> Dictionary:
	var best := {}
	var best_a := 1.0e9
	var o := eye()
	var fwd: Vector3 = -game.ship.global_basis.z
	for c in field.chunks:
		if not c["alive"]:
			continue
		if want_bp and (str(c.get("bp", "")) == "" or _is_scanned(int(c["i"]))):
			continue
		var v: Vector3 = (c["node"] as Node3D).global_position - o
		var d := v.length()
		var r: float = float(c["rad"]) * lerpf(1.0, 0.4, c["prog"])
		if d - r > reach or d < 0.1:
			continue
		var ang := rad_to_deg(fwd.angle_to(v)) - rad_to_deg(atan2(r, d))
		if ang < max_deg and ang < best_a:
			best_a = ang
			best = c
	return best

func _is_scanned(idx: int) -> bool:
	return Sim.core != null and Sim.state()["scanned"].has(idx)

func _mine(dt: float, want: bool) -> void:
	var reach: float = st["range"]
	candidate = _pick(6.0, reach)
	var t: Dictionary = {}
	if want:
		t = _pick(9.0, reach) if target.is_empty() or not target["alive"] else target
		if not t.is_empty():
			var def: Dictionary = SD.debris().get(t["id"], {})
			if int(def.get("tool_min", 0)) > tool_level():
				t = {}
				_banner("Needs a better cutter: fabricate one")
			elif int(t["units"]) > 0 and cargo.size() + int(t["units"]) > int(st["cargo"]) and t["prog"] < 0.001:
				t = {}
				_banner("CARGO FULL - return to the airlock")
			elif t["id"] == "o2_cache" and o2 >= float(st["o2"]) - 0.5 and can_o2 >= int(suit().get("canister_carry", 2)):
				t = {}
				_banner("Oxygen full: the cache will keep")
	target = t
	_beam_set(not t.is_empty())
	if t.is_empty():
		return
	var def2: Dictionary = SD.debris().get(t["id"], {})
	var secs: float = float(def2.get("time", 10)) * clampf(float(t["rad"]) / 5.0, 0.6, 1.6) / (mine_speed * float(st["cutter"]))
	if t["id"] == "o2_cache":
		secs = float(def2.get("time", 1.5)) / mine_speed
	t["prog"] = minf(1.0, float(t["prog"]) + dt / secs)
	t["shake"] = 0.6
	if t["prog"] >= 1.0:
		_finish(t)

func _finish(c: Dictionary) -> void:
	var p: Vector3 = (c["node"] as Node3D).global_position
	field.remove_chunk(c)
	target = {}
	if Net.online:
		Net.send_note({"eva_gone": int(c["i"])})
	if c["id"] == "o2_cache":
		var add: float = float(SD.debris()["o2_cache"].get("o2", 40))
		var room: float = float(st["o2"]) - o2
		o2 = minf(float(st["o2"]), o2 + add)
		if add > room and can_o2 < int(suit().get("canister_carry", 2)):
			can_o2 += 1   # what the tank cannot hold is bottled
		_warned.erase("o2")
		hypoxia = 0.0
		_burst(p, Color(0.4, 1.0, 0.9), 30)
		_banner("Oxygen cache tapped: +%d O2" % int(minf(add, room)))
		return
	for u in int(c["units"]):
		cargo.append(c["id"])
	_burst(p, Color(1.0, 0.7, 0.4), 50)
	var def: Dictionary = SD.debris().get(c["id"], {})
	var cols := {"ice": Color(0.6, 0.9, 1.0), "iron_ore": Color(1.0, 0.5, 0.25), "carbon": Color(0.5, 0.5, 0.6), "silicate": Color(0.95, 0.85, 0.6), "scrap": Color(0.9, 0.9, 0.8), "metal": Color(0.8, 0.85, 0.9)}
	for k in def.get("yields", {}):
		for n in 4:
			var o := MeshInstance3D.new()
			o.mesh = Pod.sphere(0.12)
			var col: Color = cols.get(k, Color(1, 1, 0.8))
			o.material_override = Pod.mat(col, 0.0, 0.4, col, 3.0)
			game.world.add_child(o)
			o.global_position = p + Vector3(_rng.randfn(0, 1.5), _rng.randfn(0, 1.5), _rng.randfn(0, 1.5))
			orbs.append({"node": o, "t": -_rng.randf() * 0.5})
	_banner("%s cut free  (+%d cargo)" % [def.get("name", c["id"]), int(c["units"])])

# ---------------------------------------------------------------- scanner

func _scan(dt: float, want: bool) -> void:
	scan_cand = _pick(8.0, float(suit()["scan_range"]), true)
	_scanning = want and not scan_cand.is_empty() and target.is_empty()
	if not _scanning:
		scan_prog = maxf(0.0, scan_prog - dt * 2.0)
		return
	scan_prog = minf(1.0, scan_prog + dt / (float(suit()["scan_time"]) / mine_speed))
	_beam_scan_target = scan_cand
	if scan_prog >= 1.0:
		scan_prog = 0.0
		var c: Dictionary = scan_cand
		var r: Dictionary = Sim.request("scan", {"wreck": int(c["i"]), "bp": str(c["bp"])}, _who())
		if r.get("pending", false):
			_pend_scan[int(r["req"])] = true
		else:
			_scan_result(r)
		scan_cand = {}
		_scanning = false

var _scanning := false
var _beam_scan_target: Dictionary = {}

func _scan_result(r: Dictionary) -> void:
	if not r.get("ok", false):
		scan_msg = str(r.get("msg", "scan failed"))
	elif r.get("known", false):
		scan_msg = "Blueprint already on file"
	elif r.get("learned", false):
		scan_msg = "BLUEPRINT LEARNED: %s" % CR.recipe(str(r["bp"])).get("name", r["bp"])
		game.hud.announce("BLUEPRINT LEARNED", str(CR.recipe(str(r["bp"])).get("name", "")))
	else:
		scan_msg = "Blueprint fragment %d / %d: %s" % [int(r.get("have", 0)), int(r.get("need", 0)), CR.recipe(str(r.get("bp", ""))).get("name", "?")]
	scan_msg_t = 4.0

# ---------------------------------------------------------------- effects

func _burst(p: Vector3, col: Color, n: int) -> void:
	var cp := CPUParticles3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3.ONE * 0.15
	cp.mesh = bx
	cp.material_override = Pod.mat(col, 0, 0.5, col, 2.5)
	cp.amount = n
	cp.lifetime = 1.6
	cp.one_shot = true
	cp.explosiveness = 1.0
	cp.spread = 180.0
	cp.initial_velocity_min = 2.0
	cp.initial_velocity_max = 9.0
	cp.gravity = Vector3.ZERO
	cp.emitting = true
	game.world.add_child(cp)
	cp.global_position = p
	get_tree().create_timer(2.5).timeout.connect(cp.queue_free)

var _beam_mats: Array = []

func _make_beam() -> void:
	var m := Pod.mat(Color(1.0, 0.45, 0.25, 0.7), 0, 0.5, Color(1.0, 0.4, 0.2), 4.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam = MeshInstance3D.new()
	_beam.mesh = Pod.cyl(0.05, 0.05, 1.0)
	_beam.material_override = m
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m2 := m.duplicate() as StandardMaterial3D
	m2.albedo_color = Color(1, 0.95, 0.85, 0.9)
	m2.emission = Color(1, 0.95, 0.85)
	_beam_core = MeshInstance3D.new()
	_beam_core.mesh = Pod.cyl(0.02, 0.02, 1.0)
	_beam_core.material_override = m2
	_beam_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_mats = [m, m2]
	_beam_light = OmniLight3D.new()
	_beam_light.light_color = Color(1.0, 0.6, 0.35)
	_beam_light.omni_range = 14.0
	_beam_light.light_energy = 2.5
	_sparks = CPUParticles3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3.ONE * 0.07
	_sparks.mesh = bx
	_sparks.material_override = Pod.mat(Color(1, 0.8, 0.5), 0, 0.5, Color(1, 0.7, 0.3), 4.0)
	_sparks.amount = 40
	_sparks.lifetime = 0.7
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 8.0
	_sparks.gravity = Vector3.ZERO
	_sparks.local_coords = false
	for n in [_beam, _beam_core, _beam_light, _sparks]:
		game.world.add_child(n)
		n.visible = false

func _beam_set(on: bool) -> void:
	_beam_on = on
	if _beam == null:
		return
	for n in [_beam, _beam_core, _beam_light]:
		n.visible = on
	_sparks.emitting = on

func _tool_tip() -> Vector3:
	var s: Node3D = game.ship
	if third_person:
		return s.global_position + s.global_basis * Vector3(0.3, -0.04, -0.93)
	return s.global_position + s.global_basis * Vector3(0.3, 0.28, -0.7)

func _process(delta: float) -> void:
	if not active:
		return
	if station.has("rotor"):
		(station["rotor"] as Node3D).rotate_x(delta * 0.06)
		(station["beacon"] as MeshInstance3D).visible = int(clock * 1.2) % 2 == 0
	var s: Node3D = game.ship
	var cam: Camera3D = game.cam
	var sh := Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, 0) * shake * 0.25
	if third_person:
		_cam_basis = _cam_basis.slerp(s.global_basis, 1.0 - exp(-delta * 6.0)).orthonormalized()
		cam.global_position = s.global_position + _cam_basis * (Vector3(0, 1.1, 4.2) + sh)
		cam.look_at(s.global_position + _cam_basis * Vector3(0, 0.3, -20.0), _cam_basis.y)
	else:
		_cam_basis = s.global_basis
		cam.global_transform = Transform3D(s.global_basis, eye() + s.global_basis * sh)
	cam.fov = lerpf(cam.fov, 80.0 + clampf(vel.length() / 30.0, 0.0, 1.0) * 10.0, 1.0 - exp(-delta * 3.0))
	if _lamp != null:
		_lamp.position = Vector3(0.0, -0.1, 0.0)
		_lamp.light_energy = 2.2 if zone_idx < 2 else 3.0
	# cutter or scanner beam
	var scanning := _scanning and not _beam_scan_target.is_empty()
	if scanning and not _beam_on:
		_beam_set(true)
	if (_beam_on and not target.is_empty()) or scanning:
		var tcol := Color(0.4, 1.0, 0.95, 0.55) if scanning else Color(1.0, 0.45, 0.25, 0.7)
		(_beam_mats[0] as StandardMaterial3D).albedo_color = tcol
		(_beam_mats[0] as StandardMaterial3D).emission = Color(tcol.r, tcol.g, tcol.b)
		var tgt: Dictionary = _beam_scan_target if scanning else target
		var a := _tool_tip()
		var tn: Node3D = tgt["node"]
		var bpos := tn.global_position - (tn.global_position - a).normalized() * float(tgt["rad"]) * lerpf(1.0, 0.4, tgt["prog"]) * 0.85
		var len := a.distance_to(bpos)
		var w := (1.0 + 0.25 * sin(clock * 40.0)) * clampf(len * 0.05, 0.5, 2.0)
		if len > 0.1:
			for n in [_beam, _beam_core]:
				var y := (bpos - a).normalized()
				var x := y.cross(Vector3.UP).normalized()
				var z := x.cross(y)
				n.global_transform = Transform3D(Basis(x * w, y * len, z * w), (a + bpos) * 0.5)
			_beam_light.global_position = bpos
			_sparks.global_position = bpos
			_sparks.look_at(a)
		_sparks.emitting = not scanning
		if not scanning:
			var mat: StandardMaterial3D = tn.material_override as StandardMaterial3D if tn is MeshInstance3D else null
			if mat != null and target["prog"] > 0.0:
				if not target.has("own"):
					mat = mat.duplicate()
					tn.material_override = mat
					target["own"] = true
				else:
					mat = tn.material_override as StandardMaterial3D
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.35, 0.1)
				mat.emission_energy_multiplier = float(target["prog"]) * 2.5
	elif _beam_on and not scanning and target.is_empty():
		_beam_set(false)
	# resource orbs fly to the player
	var keep: Array = []
	for o in orbs:
		o["t"] += delta
		var n: Node3D = o["node"]
		if o["t"] > 0.0:
			var d := s.global_position - n.global_position
			var dist := d.length()
			if dist < 0.9:
				n.queue_free()
				continue
			n.global_position += d / dist * minf(dist, (4.0 + o["t"] * 22.0) * delta)
		keep.append(o)
	orbs = keep

# ---------------------------------------------------------------- hazards (storms, showers, deep dust)

## The first hazard event in the Sim (warn or active), for the HUD countdown.
func hazard() -> Dictionary:
	if Sim.core == null:
		return {}
	for ev in Sim.state()["events"]:
		var d: Dictionary = SD.events_table().get("events", {}).get(ev["id"], {})
		if d.get("hazard", false) and ev["id"] in ["micrometeoroid_storm", "ring_shower", "solar_flare"]:
			return {"id": ev["id"], "name": d["name"], "phase": ev["phase"], "left": float(ev["left"])}
	return {}

func _on_warned(info: Dictionary) -> void:
	if active and info.get("id", "") == "micrometeoroid_storm":
		_say("MICROMETEOROID STORM", "inbound in %ds. Get to the airlock." % int(info.get("lead", 60)))
	elif active and info.get("id", "") == "ring_shower":
		_say("RING DEBRIS SHOWER", "inbound. Mining is richer; watch the red markers.")

func _on_started(info: Dictionary) -> void:
	var id: String = info.get("id", "")
	if id == "ring_shower":
		start_shower(float(SD.events_table().get("events", {}).get("ring_shower", {}).get("duration", 90)))
	elif id == "micrometeoroid_storm":
		storm_left = float(SD.events_table().get("events", {}).get("micrometeoroid_storm", {}).get("duration", 40))
		if active:
			_banner("STORM: take cover or reach the airlock")

func _on_resolved(info: Dictionary) -> void:
	if info.get("id", "") == "ring_shower":
		shower_left = 0.0
	elif info.get("id", "") == "micrometeoroid_storm":
		storm_left = 0.0

func start_shower(dur: float) -> void:
	shower_left = dur

func _update_hazards(dt: float) -> void:
	var cfg: Dictionary = SD.eva().get("storm", {})
	if shower_left > 0.0:
		shower_left -= dt
		_shower_acc += dt
		if _shower_acc > 0.9:
			_shower_acc = 0.0
			_spawn_projectile(0.5, 1.4, 10.0, 6.0)
	if storm_left > 0.0:
		storm_left -= dt
		_dust_acc += dt
		if _dust_acc > 1.0 / float(cfg.get("rate", 1.1)):
			_dust_acc = 0.0
			_spawn_projectile(float(cfg.get("radius_min", 0.3)), float(cfg.get("radius_max", 1.1)), 7.0, 4.0)
	elif zone_idx == 2 and black <= 0.0:   # the deep is never quiet
		_dust_acc += dt
		if _dust_acc > 1.0 / float(SD.eva().get("deep_dust_rate", 0.18)):
			_dust_acc = 0.0
			_spawn_projectile(0.3, 0.7, 9.0, 5.0)
	var keep: Array = []
	for p in projectiles:
		var n: Node3D = p["node"]
		n.global_position += p["vel"] * dt
		n.rotate(Vector3.UP, dt * 2.0)
		p["life"] -= dt
		var d := n.global_position.distance_to(game.ship.global_position)
		if d < float(p["rad"]) + BODY_R + 0.2 and black <= 0.0:
			_burst(n.global_position, Color(1, 0.6, 0.3), 20)
			_damage(float(cfg.get("dmg_min", 3.0)) + float(p["rad"]) * 6.0)
			n.queue_free()
			continue
		if p["life"] <= 0.0:
			n.queue_free()
			continue
		keep.append(p)
	projectiles = keep

func _spawn_projectile(rmin: float, rmax: float, aim_sd: float, side_sd: float) -> void:
	var dir := (zone.global_basis * Vector3(-0.8, 0.05, -0.6)).normalized()   # ring flow
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir)
	var tgt: Vector3 = game.ship.global_position + vel * 3.0
	var aim := tgt + side * _rng.randfn(0, aim_sd) + up * _rng.randfn(0, aim_sd * 0.6)
	var spd := _rng.randf_range(45.0, 80.0)
	var rad := _rng.randf_range(rmin, rmax)
	var mi: MeshInstance3D = field.make_pebble("iron_rock" if _rng.randf() < 0.5 else "ice_chunk", rad)
	game.world.add_child(mi)
	mi.global_position = aim - dir * 300.0 + side * _rng.randfn(0, side_sd)
	mi.look_at_from_position(mi.global_position, mi.global_position + dir, Vector3.UP)
	projectiles.append({"node": mi, "vel": dir * spd, "rad": rad, "life": 9.0})

# ---------------------------------------------------------------- remote players

func _on_note(_id: int, n: Dictionary) -> void:
	if n.has("eva_gone") and field != null:
		for c in field.chunks:
			if int(c["i"]) == int(n["eva_gone"]) and c["alive"]:
				field.remove_chunk(c)

func _on_pose(id: int, d: Dictionary) -> void:
	if game == null or game.remote_ships == null or not game.remote_ships.remotes.has(id):
		return
	var rs: Node3D = game.remote_ships.remotes[id].ship
	if not is_instance_valid(rs):
		return
	var on: bool = d.get("e", false)
	var rp := rs.get_node_or_null("EvaPod") as Node3D
	if on and rp == null:
		rp = Suit.build()
		rs.add_child(rp)
		rs._layer(rp)
	if rp:
		rp.visible = on
		Suit.set_thrust(rp, minf(float(d.get("t", 0.0)) * 0.6, 1.0))
	rs.get_child(0).visible = not on
