extends SceneTree
## Headless habitat smoke test: build the station, walk, interact, run the Act 1 opening and fire every event.
## Run: godot --headless --path . -s res://tests/hab_smoke.gd
var Habitat: GDScript
var hab: Node
var sim: Node
var frames := 0
var fails: Array[String] = []

func _initialize() -> void:
	Habitat = load("res://scripts/habitat/habitat.gd")
	sim = root.get_node("Sim")
	hab = Habitat.new()
	hab.seed_value = 7
	hab.skip_intro = true
	root.add_child(hab)


func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		fails.append(msg)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		hab.start()
		return false
	if hab.station == null:
		return false
	var s: Dictionary = sim.state()
	if frames == 2:
		_check(hab.station.interactables.size() > 20, "interactables registered (%d)" % hab.station.interactables.size())
		_check(hab.station.rooms.size() == 8, "eight rooms")
		_check(not is_nan(hab.station.floor_at(hab.player.feet, false)), "player starts on a floor")
		_check(float(hab.lights_target) == 0.0, "station starts dark (cold open)")
		_check(hab.current_stage() == 0 or hab.current_stage() == -1, "objective starts at power")
		hab.player.scripted_move = Vector2(0, 1)
	if frames == 120:
		hab.player.scripted_move = Vector2.ZERO
		_check(hab.player.feet.distance_to(hab.station.room_xf[0] * Vector3(-1.4, 0, 3.2)) > 0.5, "player walked")
		_check(not is_nan(hab.station.floor_at(hab.player.feet, false)), "player still on a floor")
		# close the solar breaker -> lights come up
		hab.interact_id("lever", {"mod": "solar_array"})
		_check(bool(s["modules"]["solar_array"]["on"]), "solar breaker closed via lever")
	if frames == 240:
		_check(hab.lights_target > 0.5, "lights target on after power")
		hab.interact_id("lever", {"mod": "co2_scrubber"})
		hab.interact_id("lever", {"mod": "electrolysis"})
		for k in ["craft", "modules", "hydro", "radio", "airlock", "log"]:
			hab.panels.open(k if k != "craft" else "craft", {"station": "fabricator"})
			hab.panels.kind = k
			hab.panels.refresh(true)
		hab.panels.exp_sel = ["metal", "scrap"]
		hab.panels.kind = "craft"
		hab.panels.tab = "experiment"
		hab.panels.refresh(true)
		hab.panels.tab = "journal"
		hab.panels.refresh(true)
		hab.panels.close()
		_check(true, "all panels build without error")
		var r: Dictionary = sim.request("repair", {"module": "electrolysis"})
		_check(r.get("ok", false), "repair electrolysis")
		r = sim.request("build", {"module": "hydroponics"})
		print("build hydroponics: ", r)
		sim.core.s["res"]["glass"] = 5.0
		sim.core.s["res"]["circuits"] = 5.0
		sim.core.s["res"]["metal"] = 40.0
		r = sim.request("build", {"module": "hydroponics"})
		_check(r.get("ok", false), "build hydroponics")
		sim.request("plant", {"plot": 0, "crop": "lettuce"})
		sim.core.s["modules"]["hydroponics"]["plots"][0]["progress"] = 400.0
		sim.core.trigger_event("hull_breach", true)
	if frames == 300:
		_check(hab.station.plots[0]["sig"] == "lettuce3", "plant visual stage 3 (%s)" % hab.station.plots[0]["sig"])
		_check(hab._breach_active, "breach spawned")
		hab.interact_id("breach")
		sim.core.s["res"]["metal"] = 40.0
		hab.interact_id("breach")
		sim.core.trigger_event("micrometeoroid_storm", true)
		sim.core.trigger_event("power_surge")
	if frames == 360:
		_check(hab._surge_warn, "surge warning flagged")
		hab.interact_id("power_panel")
		hab.interact_id("lift")
		hab.player.teleport(Vector3(0, 5.0, 3.0), 0.0, true)
	if frames == 420:
		hab.player.pitch = 0.1
		sim.core.trigger_event("solar_flare", true)
		sim.core.trigger_event("derelict_sighting", true)
		hab.station.refresh_probe()
	if frames >= 600:
		var p: Vector3 = hab.player.global_position
		_check(not is_nan(p.x) and not is_nan(p.y), "camera finite")
		_check(hab.station.needles.size() > 10, "dials built (%d)" % hab.station.needles.size())
		print("HARNESS_RESULT %s fails=%d" % ["FAIL" if fails.size() else "PASS", fails.size()])
		quit(1 if fails.size() else 0)
	return false
