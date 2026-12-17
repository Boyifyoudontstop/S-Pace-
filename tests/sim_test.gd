extends SceneTree
## Headless tests for the habitat simulation layer.
## Run: godot --headless --path . -s res://tests/sim_test.gd
const Core = preload("res://scripts/sim/sim_core.gd")
const SS = preload("res://scripts/sim/station_state.gd")
const HY = preload("res://scripts/sim/hydroponics.gd")
const SH = preload("res://scripts/sim/shields.gd")

var fails: Array[String] = []

func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		fails.append(msg)

## A comfortable base station with nothing running: tests add what they need.
func _bare(seed_: int = 7) -> Core:
	var c := Core.new(1.0, seed_, [1])
	c.s["modules"] = {}
	c.s["res"]["power"] = 60.0
	c.s["res"]["o2"] = 300.0
	c.s["res"]["water"] = 90.0
	c.s["res"]["food"] = 90.0
	c.s["director"]["cooldown"] = 1.0e9   # no random events unless a test asks
	return c

func _initialize() -> void:
	_t_o2_failure()
	_t_hydroponics()
	_t_crafting()
	_t_experiment()
	_t_storm_shields()
	_t_story_beat()
	_t_save_load()
	_t_default_start()
	if fails.is_empty():
		print("HARNESS_RESULT PASS")
		quit(0)
	else:
		print("HARNESS_RESULT FAIL (%d)" % fails.size())
		quit(1)

func _t_o2_failure() -> void:
	var c := _bare()
	c.s["res"]["o2"] = 3.0
	var t := 0
	while c.s["failed"] == "" and t < 600:
		c.step(1.0); t += 1
	_check(c.s["failed"] == "suffocation", "O2 depletion leads to failure (%s after %ds)" % [c.s["failed"], t])
	_check(not c.drain().is_empty(), "failure emitted output events")

func _t_hydroponics() -> void:
	var a := _bare()
	var b := _bare()
	for c in [a, b]:
		c.s["res"]["o2"] = 100.0
		c.s["res"]["metal"] = 50.0
		c.s["modules"]["hydroponics"] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
		_power(c)
	for i in 4:
		HY.plant(b.s, i, "algae")
		b.s["modules"]["hydroponics"]["plots"][i]["progress"] = 200.0   # grown
	a.step(60.0); b.step(60.0)
	_check(float(b.s["res"]["o2"]) > float(a.s["res"]["o2"]), "hydroponics raises O2 (%.2f vs %.2f)" % [b.s["res"]["o2"], a.s["res"]["o2"]])
	var y: Dictionary = HY.harvest(b.s, 0)
	_check(y.has("food"), "ready plant harvests food")
	# growth stages advance
	var g := _bare()
	g.s["modules"]["hydroponics"] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
	_power(g)
	HY.plant(g.s, 0, "algae")
	g.step(30.0)
	var st0: int = HY.stage_of("algae", float(g.s["modules"]["hydroponics"]["plots"][0]["progress"]))
	g.step(200.0)
	var st1: int = HY.stage_of("algae", float(g.s["modules"]["hydroponics"]["plots"][0]["progress"]))
	_check(st1 > st0 and st1 == 3, "plants advance through growth stages (%d -> %d)" % [st0, st1])

func _t_crafting() -> void:
	var c := _bare()
	c.s["modules"]["refinery"] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
	_power(c)
	c.s["res"]["scrap"] = 6.0
	c.s["res"]["metal"] = 0.0
	var r: Dictionary = c.do_action("craft", {"recipe": "smelt_scrap"})
	_check(r["ok"] and float(c.s["res"]["scrap"]) == 3.0, "crafting consumes inputs")
	c.step(30.0)
	_check(float(c.s["res"]["metal"]) == 2.0, "crafting produces outputs (metal %.1f)" % c.s["res"]["metal"])
	var bad: Dictionary = c.do_action("craft", {"recipe": "circuits"})
	_check(not bad["ok"], "cannot craft without station/materials")

func _t_experiment() -> void:
	var c := _bare()
	c.s["res"]["carbon"] = 3.0
	c.s["res"]["ice"] = 3.0
	c.s["res"]["scrap"] = 3.0
	_check(not c.s["known_recipes"].has("fuel_cell"), "fuel cell starts unknown")
	var miss: Dictionary = c.do_action("experiment", {"items": ["scrap", "ice"]})
	_check(miss["ok"] and not miss["discovered"], "wrong combination fails but is journaled")
	var hit: Dictionary = c.do_action("experiment", {"items": ["ice", "carbon"]})
	_check(hit["ok"] and hit["discovered"], "experimental recipe discovered")
	_check(c.s["known_recipes"].has("fuel_cell") and float(c.s["res"]["fuel_cell"]) >= 1.0, "discovery grants recipe and a prototype")
	_check(c.s["journal"].size() == 2 and int(c.s["stats"]["discoveries"]) == 1, "blueprint journal recorded")

func _t_storm_shields() -> void:
	var hulls: Array = []
	for shield_on in [false, true]:
		var c := _bare(11)
		c.s["hull"] = 100.0
		c.s["res"]["metal"] = 0.0
		c.s["modules"]["shield_generator"] = {"level": 2, "cond": 1.0, "on": shield_on, "busy": false}
		SH.set_on(c.s, shield_on)
		c.s["res"]["power"] = 60.0
		_power(c)
		c.step(60.0)   # let shield charge
		c.trigger_event("micrometeoroid_storm", true)
		c.step(70.0)
		hulls.append(float(c.s["hull"]))
	_check(hulls[1] > hulls[0] and hulls[0] < 100.0, "storm with shields up does less hull damage (hull %.1f unshielded vs %.1f shielded)" % [hulls[0], hulls[1]])
	# a telegraphed event warns first
	var d := _bare()
	d.trigger_event("solar_flare")
	var evs: Array = d.drain()
	var warned := false
	for e in evs:
		if e["type"] == "event_warned" and float(e["lead"]) > 0.0:
			warned = true
	_check(warned and d.s["events"][0]["phase"] == "warn", "events telegraph with a lead time")
	d.step(95.0)
	_check(d.s["events"].size() == 1 and d.s["events"][0]["phase"] == "active", "event becomes active after warning")
	# counterplay: patching a breach resolves it
	var h := _bare()
	h.s["res"]["metal"] = 5.0
	h.trigger_event("hull_breach", true)
	h.step(2.0)
	var o2a: float = h.s["res"]["o2"]
	var p: Dictionary = h.do_action("patch_breach")
	h.step(2.0)
	_check(p["ok"] and h.s["events"].is_empty() and float(h.s["res"]["o2"]) < o2a + 5.0, "breach can be patched")

func _t_story_beat() -> void:
	var c := _bare()
	c.step(5.0)
	_check(c.s["fired"].has("wake") and c.s["flags"].get("woke", false), "story beat triggers by time and sets flags")
	_check(c.s["log"].size() >= 1, "beat writes a log entry")
	# act progression
	c.s["modules"]["hydroponics"] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
	c.s["stats"]["crafted_total"] = 2
	c.s["time"] = 300.0
	c.step(2.0)
	_check(int(c.s["act"]) == 2, "act 1 -> act 2 on conditions")
	c.s["modules"]["comms_array"] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
	c.step(2.0)
	_check(int(c.s["act"]) == 3 and c.s["events"].size() == 1, "comms array starts act 3 and the signal event")

func _t_save_load() -> void:
	var c := Core.new(1.0, 5, [1, 2])
	c.step(400.0)
	c.do_action("mine", {"debris": "ice_chunk"})
	var json: String = JSON.stringify(c.to_dict())
	var c2 := Core.new()
	c2.load_dict(JSON.parse_string(json))
	_check(is_equal_approx(float(c2.s["res"]["o2"]), float(c.s["res"]["o2"])) and int(c2.s["stats"]["mined_total"]) == int(c.s["stats"]["mined_total"]), "save/load keeps resources and stats")
	_check(c2.s["log"].size() == c.s["log"].size() and c2.s["fired"] == c.s["fired"], "save/load keeps story progress")
	c.step(120.0); c2.step(120.0)
	_check(is_equal_approx(float(c2.s["res"]["o2"]), float(c.s["res"]["o2"])) and is_equal_approx(float(c2.s["hull"]), float(c.s["hull"])), "loaded sim continues identically (deterministic)")

func _t_default_start() -> void:
	var c := Core.new(1.0, 3, [1])
	c.step(600.0)
	_check(c.s["failed"] == "" and float(c.s["res"]["o2"]) > 0.0, "default start survives the first ten minutes")
	var m: Dictionary = c.do_action("mine", {"debris": "ice_chunk"})
	_check(m["ok"] and float(c.s["res"]["ice"]) >= 1.0, "mining yields ice")
	var lock: Dictionary = c.do_action("mine", {"debris": "wreck_electronics"})
	_check(not lock["ok"], "advanced debris needs a mining laser")

## Reactor with plenty of fuel so power never limits a test.
func _power(c: Core) -> void:
	c.s["modules"]["reactor"] = {"level": 2, "cond": 1.0, "on": true, "busy": false}
	c.s["res"]["fuel_cell"] = 150.0
