extends Node3D
## Station Tomorrow, playable: builds the interior + the view, wires Sim to lights, dials, events and UI,
## and runs the Act 1 "Cold Start" opening. Owned by Game (begin_habitat) or run standalone by tests.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const HB = preload("res://scripts/habitat/hab_build.gd")
const Space = preload("res://scripts/habitat/hab_space.gd")
const Station = preload("res://scripts/habitat/hab_station.gd")
const Rooms = preload("res://scripts/habitat/hab_rooms.gd")
const Player = preload("res://scripts/habitat/hab_player.gd")
const Audio = preload("res://scripts/habitat/hab_audio.gd")
const Hud = preload("res://scripts/ui/hab_hud.gd")
const Panels = preload("res://scripts/ui/hab_panels.gd")
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const ED = preload("res://scripts/sim/event_director.gd")
const HY = preload("res://scripts/sim/hydroponics.gd")

signal flight_requested
signal eva_requested

var game: Node = null
var space: Node3D
var station: Node3D
var player: Camera3D
var hud: CanvasLayer
var panels: CanvasLayer
var audio: AudioStreamPlayer
var focus: Dictionary = {}
var lights_cur := 0.0
var lights_target := 0.0
var _flicker := 0.0
var _t := 0.0
var _stage := -1
var _stage_said := {}
var _o2_hist: Array = []
var _o2_stable := false
var _beacon: MeshInstance3D
var _beacon_pos := Vector3.ZERO
var _surge_warn := false
var _blackout := 0.0
var _flare := false
var _storm_active := false
var _breach_active := false
var _breach_int: Dictionary = {}
var _ended := false
var time_offset := 0.0       ## shifts the visual orbit (captures)
var seed_value := 0
var skip_intro := false

func start() -> void:
	_ensure_inputs()
	Sim.new_game(1.0, seed_value)
	Sim.running = true
	_cold_open_state()
	space = Space.new()
	space.name = "Space"
	add_child(space)
	space.build()
	station = Station.new()
	station.name = "Station"
	add_child(station)
	station.build()
	_add_cupola_bits()
	player = Player.new()
	player.name = "Player"
	player.station = station
	add_child(player)
	player.environment = space.env
	player.current = true
	hud = Hud.new()
	hud.name = "HabHud"
	add_child(hud)
	panels = Panels.new()
	panels.name = "HabPanels"
	add_child(panels)
	audio = Audio.new()
	add_child(audio)
	hud.on_voice_char = Callable(audio, "blip")
	panels.message.connect(func(m: String, ok: bool): hud.show_toast(m, ok))
	panels.eva_requested.connect(_on_eva)
	panels.closed.connect(func(): pass)
	_make_beacon()
	Sim.log_added.connect(_on_log)
	Sim.event_warned.connect(_on_event_warned)
	Sim.event_started.connect(_on_event_started)
	Sim.event_resolved.connect(_on_event_resolved)
	Sim.act_changed.connect(_on_act)
	Sim.recipe_discovered.connect(_on_discovered)
	Sim.sim_event.connect(_on_sim_event)
	Sim.failed.connect(_on_failed)
	Sim.ending.connect(_on_ending)
	Sim.ticked.connect(_on_tick)
	var xf: Transform3D = station.room_xf[0]
	player.teleport((xf * Vector3(-1.4, 0.0, 3.2)), PI / 2.0, false)
	player.enabled = true
	player.environment = space.env
	if not skip_intro:
		hud.fade.color.a = 1.0
		create_tween().tween_property(hud.fade, "color:a", 0.0, 3.5)
	else:
		hud.fade.color.a = 0.0
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_on_tick(Sim.core.hud_summary())
	station.set_power_level(0.0, 0.0)
	await get_tree().process_frame
	station.refresh_probe()

func _ensure_inputs() -> void:
	var map := {&"hab_forward": [KEY_W, KEY_UP], &"hab_back": [KEY_S, KEY_DOWN], &"hab_left": [KEY_A, KEY_LEFT], &"hab_right": [KEY_D, KEY_RIGHT]}
	for a in map:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			for k in map[a]:
				var e := InputEventKey.new()
				e.physical_keycode = k
				InputMap.action_add_event(a, e)

## Cold open: the station starts dark and quiet. Breakers are open; a locker holds a few spare parts.
func _cold_open_state() -> void:
	var s: Dictionary = Sim.state()
	for id in ["solar_array", "co2_scrubber", "electrolysis"]:
		Sim.request("toggle", {"module": id, "on": false})
	var r: Dictionary = s["res"]
	r["circuits"] = 3.0
	r["glass"] = 2.0
	r["metal"] = float(r["metal"]) + 8.0

func _add_cupola_bits() -> void:
	var y := Station.CUP_Y
	var ped := Node3D.new()
	ped.position = Vector3(-3.6, y, -1.2)
	station.add_child(ped)
	HB.cyl(ped, Vector3(0, 0.5, 0), 0.25, 1.0, HT.m("chrome"))
	HB.sph(ped, Vector3(0, 1.05, 0), 0.1, HT.glow(HT.CHERRY, 2.5))
	HB.label(ped, "LIFT DOWN", Vector3(0, 1.4, 0), 0.1, HT.CREAM, Vector3(0, PI / 2, 0), true)
	station.add_interactable("lift_down", ped.position + Vector3(0, 1.0, 0), "Lift down to the station", -1)

func _make_beacon() -> void:
	_beacon = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	_beacon.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.25, 0.2, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = 5
	_beacon.material_override = m
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon)

# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	if station == null:
		return
	_t += delta
	var s: Dictionary = Sim.state()
	space.set_time(float(s["time"]) + time_offset)
	# lighting level with flicker
	var d := lights_target - lights_cur
	if d > 0.0:
		_flicker += delta
		var rise := delta * 0.5
		var n := sin(_t * 41.0) * sin(_t * 17.0)
		lights_cur += rise if n > -0.2 else -rise * 0.5
		lights_cur = minf(lights_cur, lights_target)
	else:
		lights_cur = lerpf(lights_cur, lights_target, 1.0 - exp(-delta * 3.0))
	var lvl := lights_cur
	if _surge_warn:
		lvl *= 0.75 + 0.25 * sin(_t * 30.0 * (1.0 + _surge_amp())) * sin(_t * 11.0)
	if _blackout > 0.0:
		_blackout -= delta
		lvl *= 0.05
	station.alarm_on = hud.alarm
	station.set_power_level(lvl, _t)
	var env: Environment = space.env
	env.ambient_light_energy = 0.12 + 0.28 * lvl
	audio.hum = clampf(0.3 + lvl, 0.0, 1.0)
	audio.alarm = hud.alarm
	if _storm_active:
		player.shake = maxf(player.shake, 0.12)
	_update_focus()
	if space.derelict.visible:
		space.derelict.position += Vector3(2.0, 0.2, 1.0) * delta
	# breach audio and sparks
	if _breach_active and is_instance_valid(station.breach_node):
		var dist := player.global_position.distance_to(station.breach_node.global_position)
		audio.hiss = clampf(1.0 - dist / 18.0, 0.05, 1.0)
	else:
		audio.hiss = 0.0
	_beacon.position = _beacon_pos + Vector3(0, 0.25 + sin(_t * 3.0) * 0.08, 0)
	_beacon.scale = Vector3.ONE * (1.0 + 0.3 * sin(_t * 6.0))
	_beacon.visible = _beacon_pos != Vector3.ZERO and not panels.is_open

func _surge_amp() -> float:
	for ev in Sim.state()["events"]:
		if ev["id"] == "power_surge" and ev["phase"] == "warn":
			return clampf(1.0 - float(ev["left"]) / 20.0, 0.0, 1.0) * 2.0
	return 0.0

# ------------------------------------------------------------------ interaction
func _update_focus() -> void:
	var eye: Vector3 = player.global_position
	var fwd: Vector3 = -player.global_basis.z
	var best := {}
	var best_score := 0.0
	for d in station.interactables:
		if d.has("vis") and not (d["vis"] as Node3D).is_visible_in_tree():
			continue
		var p: Vector3 = d["pos"]
		var to := p - eye
		var dist := to.length()
		if dist > 3.2 or dist < 0.05:
			continue
		if (player.on_cupola and p.y < Station.CUP_Y - 0.5) or (not player.on_cupola and p.y > Station.CUP_Y - 0.5):
			continue
		var dt := to.normalized().dot(fwd)
		if dt < 0.88:
			continue
		var score := dt - dist * 0.04
		if score > best_score:
			best_score = score
			best = d
	focus = best
	if panels.is_open or best.is_empty():
		hud.prompt.text = ""
	else:
		hud.prompt.text = "[E]  " + _prompt_for(best)

func _prompt_for(d: Dictionary) -> String:
	if _surge_warn and (d["id"] == "lever" or d["id"] == "power_panel"):
		return "THROW THE BREAKER NOW!"
	if d["id"] == "lever":
		var s: Dictionary = Sim.state()
		var id: String = d["mod"]
		if not s["modules"].has(id):
			return "%s (not installed)" % d["name"]
		return "%s: switch %s" % [d["name"], "OFF" if s["modules"][id].get("on", true) else "ON"]
	if d["id"] == "scope":
		return "Telescope: look closer" if not player.zoomed else "Telescope: stand back"
	return str(d["name"])

func interact_id(id: String, extra := {}) -> void:
	_interact({"id": id, "name": id}.merged(extra))

func _interact(d: Dictionary) -> void:
	var s: Dictionary = Sim.state()
	var id: String = d["id"]
	if _surge_warn and (id == "lever" or id == "power_panel"):
		var r: Dictionary = Sim.request("throw_breaker")
		hud.show_toast("Breaker thrown. Bus safe." if r.get("ok", false) else str(r.get("msg", "")), r.get("ok", false))
		return
	match id:
		"bunk": panels.open("log")
		"mainframe": panels.open("modules", {"title": "STATION COMPUTER: BUILD, UPGRADE, REPAIR"})
		"radio": panels.open("radio")
		"hydro": panels.open("hydro")
		"fab": panels.open("craft", {"station": "fabricator", "title": "FABRICATOR"})
		"refinery": panels.open("craft", {"station": "refinery", "title": "REFINERY"})
		"airlock": panels.open("airlock")
		"power_panel": panels.open("modules", {"title": "POWER CONSOLE", "filter": ["solar_array", "reactor", "battery"]})
		"life_panel": panels.open("modules", {"title": "LIFE SUPPORT CONSOLE", "filter": ["co2_scrubber", "electrolysis", "storage_tank"]})
		"shield_panel": panels.open("modules", {"title": "SHIELD ARRAY", "filter": ["shield_generator"]})
		"shield_toggle":
			if not s["modules"].has("shield_generator"):
				hud.show_toast("No shield generator installed. Build one at the station computer.", false)
			else:
				var on: bool = not bool(s["modules"]["shield_generator"].get("on", false))
				Sim.request("toggle", {"module": "shield_generator", "on": on})
				hud.show_toast("Shield %s" % ("RAISED" if on else "DROPPED"), true)
		"lever":
			var mid: String = d["mod"]
			if not s["modules"].has(mid):
				hud.show_toast("%s is not installed." % UI_nice(mid), false)
			else:
				var on2: bool = not bool(s["modules"][mid].get("on", true))
				Sim.request("toggle", {"module": mid, "on": on2})
				hud.show_toast("%s breaker %s" % [UI_nice(mid), "CLOSED" if on2 else "OPEN"], true)
		"lift": _lift(true)
		"lift_down": _lift(false)
		"scope": player.zoomed = not player.zoomed
		"orbit_chart":
			var p: float = fmod(float(s["time"]), SS.ORBIT_PERIOD) / SS.ORBIT_PERIOD
			hud.show_toast("ORBIT %d%%   sunlight %s   (eclipse in the last quarter of each orbit)" % [int(p * 100.0), "YES" if float(s["sun"]) > 0.5 else "NO: ECLIPSE"], true)
		"breach":
			var r2: Dictionary = Sim.request("patch_breach")
			hud.show_toast("Seam patched." if r2.get("ok", false) else str(r2.get("msg", "")), r2.get("ok", false))

func UI_nice(k: String) -> String:
	return k.replace("_", " ").capitalize()

func _lift(up: bool) -> void:
	var tw := create_tween()
	tw.tween_property(hud.fade, "color:a", 1.0, 0.45)
	tw.tween_callback(func():
		if up:
			player.teleport(Vector3(0, Station.CUP_Y, 3.0), 0.0, true)
		else:
			player.zoomed = false
			player.teleport(Station.P(2.4, Station.SPOKE_A), atan2(-cos(Station.SPOKE_A), -sin(Station.SPOKE_A)), false))
	tw.tween_property(hud.fade, "color:a", 0.0, 0.8)
	if up:
		hud.say("STATION", "Observation cupola. Please enjoy the view, and the radiation shielding.")

func _on_eva() -> void:
	panels.close()
	if game != null and game.has_method("start_eva"):
		game.start_eva()
	else:
		hud.show_toast("EVA flight is not installed in this build.", false)
	eva_requested.emit()

func return_from_eva() -> void:
	player.teleport(station.rpos(4, Vector3(0, 0, 4.5)), 0.0, false)

func _unhandled_input(e: InputEvent) -> void:
	if station == null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_E:
				if panels.is_open:
					return
				if not focus.is_empty():
					_interact(focus)
			KEY_ESCAPE:
				if panels.is_open:
					panels.close()
				elif DisplayServer.get_name() != "headless":
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			KEY_B:
				var r: Dictionary = Sim.request("brace")
				hud.show_toast(str(r.get("msg", "")), r.get("ok", false))
			KEY_J:
				if not panels.is_open:
					panels.open("log")
			KEY_H:
				hud.visible = not hud.visible
			KEY_F1: Sim.core.trigger_event("micrometeoroid_storm")
			KEY_F2: Sim.core.trigger_event("hull_breach")
			KEY_F3: Sim.core.trigger_event("power_surge")
			KEY_F4: Sim.core.trigger_event("solar_flare")
	elif e is InputEventMouseButton and e.pressed and not panels.is_open and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ------------------------------------------------------------------ sim hooks
func _on_tick(sm: Dictionary) -> void:
	if station == null:
		return
	var s: Dictionary = Sim.state()
	hud.set_dials(sm)
	var r: Dictionary = station.readings
	r["o2"] = float(sm["o2"]) / maxf(1.0, float(sm["o2_cap"]))
	r["co2"] = float(sm["co2"]) / 100.0
	r["power"] = float(sm["power"]) / maxf(1.0, float(sm["power_cap"]))
	r["food"] = float(sm["food"]) / 100.0
	r["water"] = float(sm["water"]) / 100.0
	r["hull"] = float(sm["hull"]) / 100.0
	r["temp"] = clampf((float(sm["temp"]) + 40.0) / 100.0, 0.0, 1.0)
	r["gen"] = float(s["power_gen"]) / 40.0
	r["use"] = float(s["power_use"]) / 40.0
	r["shield"] = float(sm["shield"]) / maxf(1.0, float(sm["shield_max"]))
	r["shield_on"] = 1.0 if bool(s["shield"]["on"]) and float(s["shield"]["charge"]) > 0.0 else 0.0
	r["radio"] = 0.5 + 0.4 * sin(float(s["time"]) * 0.7)
	for id in SD.modules():
		r["on_" + id] = s["modules"].has(id) and bool(s["modules"][id].get("on", true))
		station.set_module_visual(id, s["modules"].has(id))
	r["fab_busy"] = 1.0 if s["modules"].has("fabricator") and bool(s["modules"]["fabricator"].get("busy", false)) else 0.0
	var np: int = HY.plot_count(s)
	for i in range(4, 12):
		station.set_module_visual("trough_%d" % i, i < np)
	var plots: Array = HY.plots(s)
	for i in station.plots.size():
		var pd: Dictionary = station.plots[i]
		var sig := "e"
		var crop := ""
		var stage := -1
		if i < plots.size() and not (plots[i] as Dictionary).is_empty():
			var pl: Dictionary = plots[i]
			crop = str(pl["crop"])
			stage = HY.stage_of(crop, float(pl["progress"]))
			sig = "%s%d" % [crop, stage]
		if sig != pd["sig"]:
			pd["sig"] = sig
			Rooms.plant_visual(pd["node"], crop, stage)
	# lights: need the solar array (or pile) switched on, and some charge
	var main_on: bool = (s["modules"].has("solar_array") and bool(s["modules"]["solar_array"].get("on", true))) \
		or (s["modules"].has("reactor") and bool(s["modules"]["reactor"].get("on", true)))
	lights_target = (1.0 if float(s["power_sat"]) > 0.99 else 0.6) if (main_on and (float(s["res"]["power"]) > 0.5 or float(s["power_gen"]) > 0.0)) else 0.0
	_update_events(s)
	_update_story(s)

func _update_events(s: Dictionary) -> void:
	var info := {}
	var haz := false
	_storm_active = false
	_surge_warn = false
	_flare = false
	for ev in s["events"]:
		var d: Dictionary = ED.def(str(ev["id"]))
		var left: float = maxf(0.0, float(ev["left"]))
		var tm := "%d:%02d" % [int(left) / 60, int(left) % 60]
		var counter: Dictionary = d.get("counter", {})
		var sub := ""
		match str(counter.get("action", "")):
			"brace": sub = "[B] BRACE in the core   |   raise the shields"
			"patch_breach": sub = "Find the hissing seam in the ring corridor and patch it [E]  (3 metal)"
			"throw_breaker": sub = "Go to the POWER ROOM and THROW THE BREAKER [E]"
		var warn: bool = ev["phase"] == "warn"
		if info.is_empty():
			info = {"text": ("WARNING: %s   T-%s" if warn else "%s IN PROGRESS   %s") % [str(d["name"]).to_upper(), tm], "sub": sub if (warn or ev["id"] == "hull_breach") else "stay clear of the windows"}
		if d.get("hazard", false):
			haz = true
		if ev["id"] == "power_surge" and warn:
			_surge_warn = true
		if ev["phase"] == "active":
			if d.has("impact"):
				_storm_active = true
			if ev["id"] == "solar_flare":
				_flare = true
			if ev["id"] == "derelict_sighting":
				space.derelict.visible = true
		if ev["id"] == "derelict_sighting" and warn:
			info["sub"] = "Look out of the cupola windows"
	if not _has_event(s, "derelict_sighting") and space.derelict.visible and not _derelict_alive(s):
		space.derelict.visible = false
	hud.alarm = haz
	hud.set_event(info)
	hud.vignette.material.set_shader_parameter("col", Color(1.0, 0.55, 0.1) if _flare else Color(1.0, 0.05, 0.05))

func _has_event(s: Dictionary, id: String) -> bool:
	for ev in s["events"]:
		if ev["id"] == id:
			return true
	return false

func _derelict_alive(s: Dictionary) -> bool:
	return _has_event(s, "derelict_sighting")

func _on_log(e: Dictionary) -> void:
	hud.ticker_add(str(e["speaker"]), str(e["text"]), float(e["t"]))
	hud.say(str(e["speaker"]), str(e["text"]))

func _on_event_warned(info: Dictionary) -> void:
	audio.thump()
	hud.flash = 0.6

func _on_event_started(info: Dictionary) -> void:
	var id := str(info["id"])
	if id == "hull_breach":
		_spawn_breach()
	elif id == "power_surge":
		_blackout = 1.8
		player.shake = 0.8
		audio.thump()
		_spark_burst(player.global_position + Vector3(0, 1, 0))
	elif id == "mysterious_signal":
		audio.signal_notes()
	elif id == "solar_flare":
		hud.flash = 0.7

func _on_event_resolved(info: Dictionary) -> void:
	if str(info["id"]) == "hull_breach":
		_clear_breach()

func _on_sim_event(e: Dictionary) -> void:
	match str(e["type"]):
		"hull_hit":
			player.shake = 1.0
			hud.flash = 1.0
			audio.thump()
			_spark_burst(player.global_position + Vector3(randf_range(-2, 2), 2.5, randf_range(-2, 2)))
		"shield_down":
			hud.show_toast("SHIELD DOWN", false)
		"mined":
			var parts: Array = []
			for k in e["yields"]:
				parts.append("%d %s" % [int(e["yields"][k]), UI_nice(k)])
			hud.show_toast("Hauled in: " + ", ".join(parts), true)
		"crafted":
			hud.show_toast("Fabrication complete.", true)
		"plant_stage":
			hud.show_toast("%s: %s" % [UI_nice(str(e["crop"])), str(e["stage"])], true)

func _on_act(act: int, info: Dictionary) -> void:
	hud.show_toast("ACT %d: %s" % [act, str(info.get("name", "")).to_upper()], true)
	if game != null and game.has_method("habitat_act"):
		game.habitat_act(act)

func _on_discovered(info: Dictionary) -> void:
	hud.show_toast("NEW BLUEPRINT DISCOVERED", true)
	hud.flash = 0.3

func _on_failed(cause: String) -> void:
	if _ended:
		return
	_ended = true
	hud.say("STATION", "Life support has failed: %s. The lights go out one by one. Press F5 to leave, or restart to try again." % cause)
	create_tween().tween_property(hud.fade, "color:a", 0.85, 6.0)

func _on_ending(id: String) -> void:
	hud.show_toast("ENDING: %s" % id.to_upper(), true)

# ------------------------------------------------------------------ breach
func _spawn_breach() -> void:
	_clear_breach()
	var a: float = Station.ang(5) + PI / 8.0
	var pos := Station.P(Station.RO - 0.2, a, 1.3)
	var n := Node3D.new()
	n.position = pos
	station.add_child(n)
	station.breach_node = n
	HB.omni(n, Vector3(-0.4, 0, 0), Color(1.0, 0.35, 0.1), 2.5, 6.0)
	var cp := CPUParticles3D.new()
	cp.amount = 40
	cp.lifetime = 0.9
	cp.direction = Vector3(-1, 0.3, 0)
	cp.spread = 50.0
	cp.initial_velocity_min = 3.0
	cp.initial_velocity_max = 7.0
	cp.gravity = Vector3(0, -6, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.8, 0.3)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.2)
	m.emission_energy_multiplier = 3.0
	q.material = m
	cp.mesh = q
	n.add_child(cp)
	HB.box(n, Vector3(0.1, 0, 0), Vector3(0.1, 0.6, 0.14), HT.glow(Color(1.0, 0.3, 0.1), 3.0), -a, false)
	_breach_int = {"id": "breach", "pos": station.to_global(pos), "name": "PATCH THE HULL BREACH (3 metal)", "room": -1}
	# interactable positions are world space; station sits at the origin
	_breach_int["pos"] = pos
	station.interactables.append(_breach_int)
	_breach_active = true

func _clear_breach() -> void:
	_breach_active = false
	if is_instance_valid(station.breach_node):
		station.breach_node.queue_free()
	station.breach_node = null
	station.interactables.erase(_breach_int)
	_breach_int = {}

func _spark_burst(at: Vector3) -> void:
	var cp := CPUParticles3D.new()
	cp.one_shot = true
	cp.emitting = true
	cp.amount = 24
	cp.lifetime = 0.8
	cp.explosiveness = 1.0
	cp.spread = 180.0
	cp.initial_velocity_min = 2.0
	cp.initial_velocity_max = 5.0
	cp.gravity = Vector3(0, -7, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.4)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	cp.mesh = q
	cp.position = at
	add_child(cp)
	get_tree().create_timer(1.5).timeout.connect(cp.queue_free)

# ------------------------------------------------------------------ story: Act 1 "Cold Start"
func _say(who: String, text: String) -> void:
	SS.add_log(Sim.state(), who, text, Sim.core.out)
	Sim._dispatch(Sim.core.drain())

func _lever_pos(mod: String) -> Vector3:
	for d in station.interactables:
		if d["id"] == "lever" and d["mod"] == mod:
			return d["pos"]
	return Vector3.ZERO

func _ipos(id: String) -> Vector3:
	for d in station.interactables:
		if d["id"] == id:
			return d["pos"]
	return Vector3.ZERO

func _update_story(s: Dictionary) -> void:
	var mods: Dictionary = s["modules"]
	var t: float = float(s["time"])
	if t > 7.0 and not _stage_said.has("intro"):
		_stage_said["intro"] = true
		_say("STATION", "Emergency lighting only. The main bus is cold. Follow the ring to the POWER ROOM and close the SOLAR breaker.")
	var o2: float = float(s["res"]["o2"])
	_o2_hist.append(o2)
	if _o2_hist.size() > 60:
		_o2_hist.pop_front()
	if _stage >= 3 and _o2_hist.size() >= 40 and o2 > float(_o2_hist[0]) + 0.3 and float(s["res"]["co2"]) < 40.0:
		_o2_stable = true
	var stage := 0
	var text := ""
	var target := Vector3.ZERO
	var solar_on: bool = mods.has("solar_array") and bool(mods["solar_array"].get("on", true))
	var sc_on: bool = mods.has("co2_scrubber") and bool(mods["co2_scrubber"].get("on", true))
	var el_on: bool = mods.has("electrolysis") and bool(mods["electrolysis"].get("on", true))
	if not solar_on:
		stage = 0
		text = "Restore power: close the SOLAR breaker on the board in the Power Room."
		target = _lever_pos("solar_array")
	elif not (sc_on and el_on):
		stage = 1
		text = "Bring air back: close the CO2 and ELEC breakers on the power board."
		target = _lever_pos("co2_scrubber") if not sc_on else _lever_pos("electrolysis")
	elif float(mods["electrolysis"]["cond"]) < 0.95:
		stage = 2
		text = "The electrolysis plant is sputtering. Repair it at the Life Support console (4 metal)."
		target = _ipos("life_panel")
	elif not _o2_stable:
		stage = 3
		text = "Watch the O2 dial. Hold on until it climbs steadily."
	elif int(s["stats"]["mined_total"]) < 2:
		stage = 4
		text = "Stock up: take the mining pod out through the Airlock and haul ice and ore."
		target = _ipos("airlock")
	elif not mods.has("refinery"):
		stage = 5
		text = "Build a Refinery at the station computer (Command Deck)."
		target = _ipos("mainframe")
	elif int(s["stats"]["crafted_total"]) < 2:
		stage = 6
		text = "Make something: smelt at the Refinery, etch circuits at the Fabricator. Try the EXPERIMENT tab too."
		target = _ipos("refinery")
	elif not mods.has("hydroponics"):
		stage = 7
		text = "Build the Hydroponics Lab at the station computer, then plant it."
		target = _ipos("mainframe")
	elif int(s["act"]) == 1:
		stage = 8
		text = "Plant the troughs and wait for the cold start to settle. The ring crossing is near."
		target = _ipos("hydro")
	else:
		stage = 9
		var a: Dictionary = SD.story()["acts"].get(str(s["act"]), {})
		text = "ACT %d, %s: %s" % [int(s["act"]), str(a.get("name", "")), str(a.get("goal", ""))]
	if stage != _stage:
		var prev := _stage
		_stage = stage
		_stage_said[stage] = true
		var lines := {1: "Main bus energised. Lights, at last. Next: air.", 2: "Scrubbers and electrolysis are drawing power. The electrolysis plant is badly worn.",
			3: "Electrolysis restored. Oxygen should begin to climb.", 4: "Oxygen is rising. Breathe. There is a wonderful view from the cupola, when you have a minute.",
			5: "Haul secured. The ring is generous.", 6: "A refinery! Now we can make things.", 7: "Fabrication is going well. Shall we grow something green?",
			8: "Hydroponics online. Seeds are in locker nine."}
		if prev >= 0 and lines.has(stage):
			_say("STATION", lines[stage])
	hud.objective.text = text
	hud.obj_head.text = "DIRECTIVE   ACT %d  %s" % [int(s["act"]), str(SD.story()["acts"].get(str(s["act"]), {}).get("name", "")).to_upper()]
	_beacon_pos = target
	var parts: Array = []
	for k in ["metal", "scrap", "ice", "iron_ore", "carbon", "silicate", "glass", "circuits", "salvage", "plant_fibre"]:
		if float(s["res"].get(k, 0.0)) >= 0.5:
			parts.append("%s %d" % [UI_nice(k), int(s["res"][k])])
	hud.stores.text = "   ".join(parts)

func current_stage() -> int:
	return _stage
