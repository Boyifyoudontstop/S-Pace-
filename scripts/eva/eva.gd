extends Node
## EVA mining. The local ship node is repurposed as a bubble-canopy mining pod (rocket visual hidden,
## pod visual shown, the rocket sim frozen) and flown by this script in the ring debris field next to
## Station Tomorrow. Entry points for the station/airlock: game.start_eva() / game.end_eva().
## Controls: mouse steer, W/S fwd/back, A/D strafe, Space/Ctrl up/down, Q/E roll, Shift boost, X brake,
## hold LMB or F to mine, G to dock at the airlock (deposits cargo), F9 debug toggle.
const Pod = preload("res://scripts/eva/pod_builder.gd")
const Field = preload("res://scripts/eva/debris_field.gd")
const Station = preload("res://scripts/eva/station_exterior.gd")
const MN = preload("res://scripts/sim/mining.gd")
const SD = preload("res://scripts/sim/sim_data.gd")

signal eva_started
signal eva_ended(summary: Dictionary)

const ZONE_ANGLE := 2.1
const ZONE_RADIUS_K := 1.95      # zone distance from Saturnia centre, in giant radii (inside the rings)
var zone_height := 26000.0       # above the ring plane: edge-on enough to feel like the rings, high enough to see them
const ACC := 26.0
const MAX_SPEED := 70.0
const BOOST_MULT := 2.6
const MINE_RANGE := 120.0
const LEASH := 4200.0
const CARGO_CAP := 8
const O2_DRAIN := 0.22
const FUEL_DRAIN := 0.35
const DOCK_RANGE := 90.0

var game: Node
var active := false
var o2 := 100.0
var fuel := 100.0
var hull := 100.0
var cargo: Array = []            # debris ids, one per unit
var scripted := false
var cmd := {}                    # tests: fwd strafe lift pitch yaw roll mine boost brake
var mine_speed := 1.0
var vel := Vector3.ZERO
var zone: Node3D
var sat_light: DirectionalLight3D
var field: Node3D
var station: Dictionary = {}
var pod: Node3D
var target: Dictionary = {}
var candidate: Dictionary = {}
var shower_left := 0.0
var projectiles: Array = []
var orbs: Array = []
var last_deposit := {}
var clock := 0.0
var hud: Control
var banner_t := 0.0
var banner_text := ""
var flash := 0.0
var shake := 0.0
var _saved := {}
var _ang := Vector3.ZERO
var _mouse := Vector2.ZERO
var _cam_basis := Basis.IDENTITY
var _beam: MeshInstance3D
var _beam_core: MeshInstance3D
var _beam_light: OmniLight3D
var _sparks: CPUParticles3D
var _beam_on := false
var _warned := {}
var _shower_acc := 0.0
var _pending := {}
var _fuel_dry := 0.0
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
	func _gauge(p: Vector2, label: String, v: float, col: Color) -> void:
		var low: bool = v < 25.0
		if low and int(Time.get_ticks_msec() / 250) % 2 == 0:
			col = Color(1, 0.2, 0.15)
		draw_rect(Rect2(p, Vector2(190, 14)), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(p + Vector2(2, 2), Vector2(186.0 * clampf(v / 100.0, 0, 1), 10)), col)
		_t(p + Vector2(0, -5), "%s  %d" % [label, int(v)], 14)
	func _draw() -> void:
		var s := size
		var teal := Color(0.25, 0.8, 0.75)
		var cherry := Color(0.9, 0.15, 0.18)
		_gauge(Vector2(30, s.y - 100), "O2", e.o2, teal)
		_gauge(Vector2(30, s.y - 66), "FUEL", e.fuel, Color(1.0, 0.7, 0.3))
		_gauge(Vector2(30, s.y - 32), "HULL", e.hull, Color(0.9, 0.9, 0.85))
		var c := s * 0.5
		var lock: bool = not e.target.is_empty()
		draw_arc(c, 22.0, 0, TAU, 40, Color(cherry if lock else teal, 0.8), 2.0)
		for k in 4:
			var a := TAU * k / 4.0 + PI / 4.0
			draw_line(c + Vector2(cos(a), sin(a)) * 26.0, c + Vector2(cos(a), sin(a)) * 36.0, Color(teal, 0.7), 2.0)
		if lock:
			draw_arc(c, 30.0, -PI / 2, -PI / 2 + TAU * float(e.target["prog"]), 48, Color(1.0, 0.8, 0.4), 4.0)
		var cand: Dictionary = e.target if lock else e.candidate
		if not cand.is_empty():
			var def: Dictionary = SD.debris().get(cand["id"], {})
			var nm: String = cand["name"] if cand["name"] != "" else String(def.get("name", cand["id"]))
			var dist: float = e.game.cam.global_position.distance_to(cand["node"].global_position)
			_t(c + Vector2(44, 6), "%s   %d m" % [nm, int(e.pod.global_position.distance_to(cand["node"].global_position))], 16)
			if int(def.get("tool_min", 0)) > 0 and MN.tool_level(Sim.state()) < 1:
				_t(c + Vector2(44, 26), "NEEDS A MINING LASER (craft one)", 14, cherry)
			elif not lock:
				_t(c + Vector2(44, 26), "hold LMB / F to mine", 14, Color(teal, 0.9))
			var _u := dist
		_t(Vector2(s.x - 330, s.y - 100), "CARGO  %d / %d" % [e.cargo.size(), e.CARGO_CAP], 18)
		for i in e.CARGO_CAP:
			draw_rect(Rect2(Vector2(s.x - 330 + i * 28, s.y - 84), Vector2(22, 14)), Color(0.97, 0.85, 0.5, 0.9) if i < e.cargo.size() else Color(0, 0, 0, 0.45))
		var al: Vector3 = e.airlock_global()
		var ad: float = e.pod.global_position.distance_to(al)
		_t(Vector2(s.x - 330, s.y - 40), "AIRLOCK %d m   SPEED %d m/s" % [int(ad), int(e.vel.length())], 16)
		if ad < e.DOCK_RANGE:
			_t(Vector2(s.x * 0.5 - 150, s.y - 130), "PRESS G TO DOCK AND DEPOSIT", 22, teal)
		var cam: Camera3D = e.game.cam
		if not cam.is_position_behind(al):
			var sp := cam.unproject_position(al)
			if sp.x > 20 and sp.x < s.x - 20 and sp.y > 20 and sp.y < s.y - 20:
				draw_arc(sp, 9, 0, TAU, 20, teal, 2.0)
				_t(sp + Vector2(12, 4), "AIRLOCK", 13, Color(teal, 0.85))
		for p in e.projectiles:
			var rel: Vector3 = p["node"].global_position - e.pod.global_position
			var rv: Vector3 = p["vel"] - e.vel
			var tm: float = -rel.dot(rv) / maxf(rv.length_squared(), 0.01)
			if tm > 0.0 and tm < 7.0 and (rel + rv * tm).length() < 16.0 and not cam.is_position_behind(p["node"].global_position):
				var q := cam.unproject_position(p["node"].global_position)
				draw_polyline(PackedVector2Array([q + Vector2(0, -12), q + Vector2(12, 0), q + Vector2(0, 12), q + Vector2(-12, 0), q + Vector2(0, -12)]), cherry, 3.0)
				_t(q + Vector2(16, 4), "%.1fs" % tm, 14, cherry)
		if e.banner_t > 0.0:
			_t(Vector2(s.x * 0.5 - 220, 90), e.banner_text, 22, Color(1.0, 0.8, 0.4, clampf(e.banner_t, 0, 1)))
		if e.shower_left > 0.0:
			_t(Vector2(s.x * 0.5 - 140, 60), "RING DEBRIS SHOWER  %ds" % int(e.shower_left), 20, cherry)
		if e.o2 < 25.0 or e.fuel < 20.0:
			if int(Time.get_ticks_msec() / 400) % 2 == 0:
				_t(Vector2(s.x * 0.5 - 130, 130), "LOW O2" if e.o2 < 25.0 else "LOW FUEL", 26, cherry)
		if e.flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, s), Color(1, 0.1, 0.05, e.flash * 0.35))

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

# ---------------------------------------------------------------- zone / entry

func airlock_global() -> Vector3:
	return zone.to_global(station["airlock"])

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
	field.build(1957, 110, spawn_local(), spawn_dir_local())

func spawn_local() -> Vector3:
	return station["airlock"] + Vector3(32, 6, -12) if not station.is_empty() else Vector3(74, 6, -12)

func spawn_dir_local() -> Vector3:
	return Vector3(0.7, 0.08, -0.7).normalized()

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
	o2 = 100.0
	fuel = 100.0
	hull = 100.0
	vel = Vector3.ZERO
	_warned.clear()
	s.frozen = true
	s.set_meta("eva", true)
	game.ship_input.enabled = false
	s.get_child(0).visible = false
	if pod == null:
		pod = Pod.build()
		s.add_child(pod)
		s._layer(pod)
		_make_beam()
	pod.visible = true
	var f := zone.global_basis * spawn_dir_local()
	s.global_transform = Transform3D(Basis.looking_at(f, zone.global_basis.y), zone.to_global(spawn_local()))
	game._floating_origin()
	_cam_basis = s.global_basis
	game.cam.set_process(false)
	game.cam.fov = 72.0
	game.hud.panel.visible = false
	for ev in Sim.state()["events"]:
		if ev["id"] == "ring_shower" and ev["phase"] == "active":
			shower_left = maxf(float(ev["left"]), 5.0)
	if not game.autostart:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_banner("EVA  -  hold LMB to mine, G to dock")
	eva_started.emit()

## Return to the airlock. dock=true deposits cargo into the station; lose_cargo drops it (pod destroyed).
func end_eva(dock := true, lose_cargo := false) -> Dictionary:
	if not active:
		return {}
	var sum := {"cargo_units": cargo.size(), "lost": lose_cargo}
	if dock and not lose_cargo:
		sum["deposit"] = deposit_cargo()
	elif lose_cargo:
		cargo.clear()
	active = false
	_beam_set(false)
	sat_light.visible = false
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
	return sum

## Sends every cargo unit to the sim as a "mine" request (host-authoritative; clients forward).
func deposit_cargo() -> Dictionary:
	var sum := {"n": 0, "pending": 0, "yields": {}, "failed": 0}
	var rest: Array = []
	for id in cargo:
		var r: Dictionary = Sim.request("mine", {"debris": id}, str(Net.local_id()))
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
	game.hud.announce("CARGO DEPOSITED", ", ".join(parts) if not parts.is_empty() else str(sum.get("msg", "nothing")))

# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += (e as InputEventMouseMotion).relative
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F9:
			if active:
				end_eva()
			else:
				start_eva()
		elif e.physical_keycode == KEY_G and active:
			try_dock()

func try_dock() -> bool:
	if active and pod.global_position.distance_to(airlock_global()) < DOCK_RANGE:
		end_eva(true)
		return true
	_banner("Too far from the airlock")
	return false

func _inp() -> Dictionary:
	if scripted:
		return cmd
	var k := func(key: int) -> float: return 1.0 if Input.is_physical_key_pressed(key) else 0.0
	var d := get_process_delta_time()
	var m := _mouse / maxf(d, 0.001) * 0.0012
	_mouse = Vector2.ZERO
	return {"fwd": k.call(KEY_W) - k.call(KEY_S), "strafe": k.call(KEY_D) - k.call(KEY_A),
		"lift": k.call(KEY_SPACE) - k.call(KEY_CTRL), "pitch": clampf(-m.y + k.call(KEY_UP) - k.call(KEY_DOWN), -1, 1),
		"yaw": clampf(m.x + k.call(KEY_RIGHT) - k.call(KEY_LEFT), -1, 1), "roll": k.call(KEY_E) - k.call(KEY_Q),
		"mine": Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_F),
		"boost": Input.is_physical_key_pressed(KEY_SHIFT), "brake": Input.is_physical_key_pressed(KEY_X)}

## Test helper: point the pod's nose at a world position.
func face(p: Vector3) -> void:
	var s: Node3D = game.ship
	s.global_transform = Transform3D(Basis.looking_at((p - s.global_position).normalized(), zone.global_basis.y), s.global_position)

# ---------------------------------------------------------------- simulation

func _physics_process(dt: float) -> void:
	if not active:
		return
	clock += dt
	var i := _inp()
	var s: Node3D = game.ship
	_ang = _ang.lerp(Vector3(float(i.get("pitch", 0)) * 1.3, -float(i.get("yaw", 0)) * 1.3, -float(i.get("roll", 0)) * 1.6), 1.0 - exp(-dt * 10.0))
	var q := s.global_basis.get_rotation_quaternion()
	q = q * Quaternion(Vector3.RIGHT, _ang.x * dt) * Quaternion(Vector3.UP, _ang.y * dt) * Quaternion(Vector3.BACK, _ang.z * dt)
	var b := Basis(q.normalized())
	var thrust := Vector3(float(i.get("strafe", 0)), float(i.get("lift", 0)), -float(i.get("fwd", 0)))
	if fuel <= 0.0:
		thrust = Vector3.ZERO
	var boost: bool = bool(i.get("boost", false)) and fuel > 0.0
	if thrust.length() > 1.0:
		thrust = thrust.normalized()
	vel += b * thrust * ACC * (BOOST_MULT if boost else 1.0) * dt
	var damp := 0.18 + (0.6 if thrust.length() < 0.05 else 0.0) + (3.0 if bool(i.get("brake", false)) else 0.0)
	vel *= exp(-damp * dt)
	var vmax := MAX_SPEED * (BOOST_MULT if boost else 1.0)
	if vel.length() > vmax:
		vel = vel.normalized() * vmax
	var rel := zone.to_local(s.global_position)
	if rel.length() > LEASH:   # soft tractor leash back toward the station
		vel += -(zone.global_basis * rel.normalized()) * 30.0 * dt
	var pos := s.global_position + vel * dt
	pos = _collide(pos)
	s.global_transform = Transform3D(b, pos)
	s.velocity = vel
	s.throttle = thrust.length() * (2.0 if boost else 1.0)
	Pod.set_thrust(pod, minf(s.throttle * 0.5, 1.0))
	if thrust.length() > 0.01:
		fuel = maxf(0.0, fuel - FUEL_DRAIN * thrust.length() * (3.0 if boost else 1.0) * dt)
	o2 = maxf(0.0, o2 - O2_DRAIN * dt)
	_check_levels(dt)
	field.update(Sim.state()["time"] if Sim.core else clock, dt)
	_mine(dt, bool(i.get("mine", false)))
	_update_shower(dt)
	banner_t = maxf(0.0, banner_t - dt)
	flash = maxf(0.0, flash - dt * 1.5)
	shake = maxf(0.0, shake - dt * 2.0)

func _collide(pos: Vector3) -> Vector3:
	var hit := func(center: Vector3, r: float) -> void:
		var d := pos - center
		var dist := d.length()
		if dist < r + 1.7 and dist > 0.001:
			var n := d / dist
			var vn := vel.dot(n)
			if vn < 0.0:
				if -vn > 6.0:
					_damage(-vn * 0.8)
				vel -= n * vn * 1.4
			pos = center + n * (r + 1.7)
	hit.call(zone.to_global(Vector3(-8, 0, 0)), 34.0)
	for c in field.chunks:
		if c["alive"]:
			var n3: Node3D = c["node"]
			hit.call(n3.global_position, float(c["rad"]) * lerpf(1.0, 0.4, c["prog"]) * 0.9)
	return pos

func _damage(amount: float) -> void:
	hull = maxf(0.0, hull - amount)
	flash = 1.0
	shake = 1.0
	if hull <= 0.0:
		game.hud.announce("POD DESTROYED", "cargo lost. Towed back to the airlock.")
		end_eva(false, true)

func _check_levels(dt: float) -> void:
	for k in [["o2", o2, 25.0, "LOW OXYGEN", "return to the airlock"], ["fuel", fuel, 20.0, "LOW FUEL", "head home"]]:
		if float(k[1]) < float(k[2]) and not _warned.has(k[0]):
			_warned[k[0]] = true
			game.hud.announce(k[3], k[4])
	if o2 <= 0.0:
		game.hud.announce("OXYGEN DEPLETED", "emergency recall engaged")
		end_eva(true)
	elif fuel <= 0.0:
		_fuel_dry += dt
		if _fuel_dry > 10.0:
			_fuel_dry = 0.0
			game.hud.announce("OUT OF FUEL", "rescue tow engaged")
			end_eva(true)

func _banner(t: String) -> void:
	banner_text = t
	banner_t = 3.0

# ---------------------------------------------------------------- mining

func _nose() -> Vector3:
	return pod.global_position + pod.global_basis * Vector3(0, -0.35, -2.3)

func _pick(max_deg: float) -> Dictionary:
	var best := {}
	var best_a := 1.0e9
	var o := _nose()
	var fwd := -pod.global_basis.z
	for c in field.chunks:
		if not c["alive"]:
			continue
		var v: Vector3 = (c["node"] as Node3D).global_position - o
		var d := v.length()
		if d > MINE_RANGE or d < 0.1:
			continue
		var r: float = float(c["rad"]) * lerpf(1.0, 0.4, c["prog"])
		var ang := rad_to_deg(fwd.angle_to(v)) - rad_to_deg(atan2(r, d))
		if ang < max_deg and ang < best_a:
			best_a = ang
			best = c
	return best

func _mine(dt: float, want: bool) -> void:
	candidate = _pick(7.0)
	var t: Dictionary = {}
	if want:
		t = _pick(10.0) if target.is_empty() or not target["alive"] else target
		if not t.is_empty():
			var def: Dictionary = SD.debris().get(t["id"], {})
			if int(def.get("tool_min", 0)) > MN.tool_level(Sim.state()):
				t = {}
				_banner("Needs a mining laser: craft one first")
			elif cargo.size() + int(t["units"]) > CARGO_CAP and t["prog"] < 0.001:
				t = {}
				_banner("CARGO FULL - return to the airlock")
	target = t
	_beam_set(not t.is_empty())
	if t.is_empty():
		return
	var def2: Dictionary = SD.debris().get(t["id"], {})
	var secs: float = float(def2.get("time", 10)) * clampf(float(t["rad"]) / 5.0, 0.6, 1.6) / mine_speed
	t["prog"] = minf(1.0, float(t["prog"]) + dt / secs)
	t["shake"] = 0.6
	var n3: Node3D = t["node"]
	if t["prog"] >= 1.0:
		_finish(t)

func _finish(c: Dictionary) -> void:
	var p: Vector3 = (c["node"] as Node3D).global_position
	field.remove_chunk(c)
	target = {}
	for u in int(c["units"]):
		cargo.append(c["id"])
	_burst(p, Color(1.0, 0.7, 0.4), 50)
	var def: Dictionary = SD.debris().get(c["id"], {})
	var cols := {"ice": Color(0.6, 0.9, 1.0), "iron_ore": Color(1.0, 0.5, 0.25), "carbon": Color(0.5, 0.5, 0.6), "silicate": Color(0.95, 0.85, 0.6), "scrap": Color(0.9, 0.9, 0.8), "metal": Color(0.8, 0.85, 0.9)}
	for k in def.get("yields", {}):
		for n in 4:
			var o := MeshInstance3D.new()
			o.mesh = Pod.sphere(0.35)
			var col: Color = cols.get(k, Color(1, 1, 0.8))
			o.material_override = Pod.mat(col, 0.0, 0.4, col, 3.0)
			game.world.add_child(o)
			o.global_position = p + Vector3(_rng.randfn(0, 3), _rng.randfn(0, 3), _rng.randfn(0, 3))
			orbs.append({"node": o, "t": -_rng.randf() * 0.5})
	_banner("%s hauled in  (+%d cargo)" % [def.get("name", c["id"]), int(c["units"])])
	if Net.online:
		Net.send_note({"eva_gone": int(c["i"])})

func _on_note(_id: int, n: Dictionary) -> void:
	if n.has("eva_gone") and field != null:
		for c in field.chunks:
			if int(c["i"]) == int(n["eva_gone"]) and c["alive"]:
				field.remove_chunk(c)

func _burst(p: Vector3, col: Color, n: int) -> void:
	var cp := CPUParticles3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3.ONE * 0.4
	cp.mesh = bx
	cp.material_override = Pod.mat(col, 0, 0.5, col, 2.5)
	cp.amount = n
	cp.lifetime = 1.6
	cp.one_shot = true
	cp.explosiveness = 1.0
	cp.spread = 180.0
	cp.initial_velocity_min = 4.0
	cp.initial_velocity_max = 18.0
	cp.gravity = Vector3.ZERO
	cp.emitting = true
	game.world.add_child(cp)
	cp.global_position = p
	get_tree().create_timer(2.5).timeout.connect(cp.queue_free)

func _make_beam() -> void:
	var m := Pod.mat(Color(1.0, 0.45, 0.25, 0.7), 0, 0.5, Color(1.0, 0.4, 0.2), 4.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam = MeshInstance3D.new()
	_beam.mesh = Pod.cyl(0.3, 0.3, 1.0)
	_beam.material_override = m
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m2 := m.duplicate() as StandardMaterial3D
	m2.albedo_color = Color(1, 0.95, 0.85, 0.9)
	m2.emission = Color(1, 0.95, 0.85)
	_beam_core = MeshInstance3D.new()
	_beam_core.mesh = Pod.cyl(0.1, 0.1, 1.0)
	_beam_core.material_override = m2
	_beam_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_light = OmniLight3D.new()
	_beam_light.light_color = Color(1.0, 0.6, 0.35)
	_beam_light.omni_range = 40.0
	_beam_light.light_energy = 3.0
	_sparks = CPUParticles3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3.ONE * 0.18
	_sparks.mesh = bx
	_sparks.material_override = Pod.mat(Color(1, 0.8, 0.5), 0, 0.5, Color(1, 0.7, 0.3), 4.0)
	_sparks.amount = 48
	_sparks.lifetime = 0.8
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 6.0
	_sparks.initial_velocity_max = 16.0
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

func _process(delta: float) -> void:
	if not active:
		return
	if station.has("rotor"):
		(station["rotor"] as Node3D).rotate_x(delta * 0.06)
		(station["beacon"] as MeshInstance3D).visible = int(clock * 1.2) % 2 == 0
	# chase camera: position rigid on the pod, rotation lags
	var s: Node3D = game.ship
	_cam_basis = _cam_basis.slerp(s.global_basis, 1.0 - exp(-delta * 5.0)).orthonormalized()
	var cam: Camera3D = game.cam
	var off := Vector3(0, 2.9, 10.5) + Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, 0) * shake * 0.6
	cam.global_position = s.global_position + _cam_basis * off
	cam.look_at(s.global_position + _cam_basis * Vector3(0, 0.9, -40.0), _cam_basis.y)
	cam.fov = lerpf(cam.fov, 72.0 + clampf(vel.length() / 60.0, 0.0, 1.0) * 10.0, 1.0 - exp(-delta * 3.0))
	# beam
	if _beam_on and not target.is_empty():
		var a := _nose()
		var tn: Node3D = target["node"]
		var bpos := tn.global_position - (tn.global_position - a).normalized() * float(target["rad"]) * lerpf(1.0, 0.4, target["prog"]) * 0.85
		var len := a.distance_to(bpos)
		var w := (1.0 + 0.25 * sin(clock * 40.0)) * clampf(len * 0.06, 1.0, 4.5)   # widens with range so it stays visible
		for n in [_beam, _beam_core]:
			var y := (bpos - a).normalized()
			var x := y.cross(Vector3.UP).normalized()
			var z := x.cross(y)
			n.global_transform = Transform3D(Basis(x * w, y * len, z * w), (a + bpos) * 0.5)
		_beam_light.global_position = bpos
		_sparks.global_position = bpos
		if bpos.distance_to(a) > 0.5:
			_sparks.look_at(a)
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
	# resource orbs fly to the pod
	var keep: Array = []
	for o in orbs:
		o["t"] += delta
		var n: Node3D = o["node"]
		if o["t"] > 0.0:
			var d := s.global_position - n.global_position
			var dist := d.length()
			if dist < 2.4:
				n.queue_free()
				continue
			n.global_position += d / dist * minf(dist, (10.0 + o["t"] * 55.0) * delta)
		keep.append(o)
	orbs = keep

# ---------------------------------------------------------------- debris shower

func _on_warned(info: Dictionary) -> void:
	if active and info.get("id", "") == "ring_shower":
		game.hud.announce("RING DEBRIS SHOWER", "inbound. Mining is richer; watch the red markers.")

func _on_started(info: Dictionary) -> void:
	if info.get("id", "") == "ring_shower":
		start_shower(float(SD.events_table().get("events", {}).get("ring_shower", {}).get("duration", 90)))

func _on_resolved(info: Dictionary) -> void:
	if info.get("id", "") == "ring_shower":
		shower_left = 0.0

func start_shower(dur: float) -> void:
	shower_left = dur

func _update_shower(dt: float) -> void:
	if shower_left > 0.0:
		shower_left -= dt
		_shower_acc += dt
		if _shower_acc > 0.45:
			_shower_acc = 0.0
			_spawn_projectile()
	var keep: Array = []
	var hit_r := 1.9
	for p in projectiles:
		var n: Node3D = p["node"]
		n.global_position += p["vel"] * dt
		n.rotate(Vector3.UP, dt * 2.0)
		p["life"] -= dt
		var d := n.global_position.distance_to(pod.global_position)
		if d < float(p["rad"]) + hit_r:
			_burst(n.global_position, Color(1, 0.6, 0.3), 30)
			_damage(4.0 + float(p["rad"]) * 5.0)
			n.queue_free()
			continue
		if p["life"] <= 0.0:
			n.queue_free()
			continue
		keep.append(p)
	projectiles = keep

func _spawn_projectile() -> void:
	var dir := (zone.global_basis * Vector3(-0.8, 0.05, -0.6)).normalized()   # ring flow
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir)
	var aim := pod.global_position + side * _rng.randfn(0, 22) + up * _rng.randfn(0, 14)
	var spd := _rng.randf_range(70.0, 120.0)
	var rad := _rng.randf_range(0.7, 2.2)
	var mi: MeshInstance3D = field.make_pebble("iron_rock" if _rng.randf() < 0.5 else "ice_chunk", rad)
	game.world.add_child(mi)
	mi.global_position = aim - dir * 650.0 + side * _rng.randfn(0, 40)
	mi.look_at_from_position(mi.global_position, mi.global_position + dir, Vector3.UP)
	projectiles.append({"node": mi, "vel": dir * spd, "rad": rad, "life": 14.0})

# ---------------------------------------------------------------- remote pods

func _on_pose(id: int, d: Dictionary) -> void:
	if game == null or game.remote_ships == null or not game.remote_ships.remotes.has(id):
		return
	var rs: Node3D = game.remote_ships.remotes[id].ship
	if not is_instance_valid(rs):
		return
	var on: bool = d.get("e", false)
	var rp := rs.get_node_or_null("EvaPod") as Node3D
	if on and rp == null:
		rp = Pod.build()
		rs.add_child(rp)
		rs._layer(rp)
	if rp:
		rp.visible = on
		Pod.set_thrust(rp, minf(float(d.get("t", 0.0)) * 0.5, 1.0))
	rs.get_child(0).visible = not on
