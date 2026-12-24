extends SceneTree
## Life support over time, warnings before harm, packing sums, the whole way home, and saves that survive bad luck.
var fails := 0
var v: Node
var C: GDScript
var Saves: GDScript
var events: Array = []

func ck(name: String, ok: bool, note := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok or note == "" else "  [" + note + "]"))
	fails += 0 if ok else 1

func _initialize() -> void:
	_run()

func fresh(region := "triton", crew: Array = ["1"]) -> Dictionary:
	v.new_game(77, crew)
	v.running = false   # only the test moves the clock
	v.request("core.wake")
	if region != "triton":
		v.set_region(region)
	events.clear()
	return v.s

func run(seconds: float) -> void:
	for i in int(seconds / 0.25):
		v.step(0.25)

func fill(d: Dictionary) -> void:
	for id in d:
		v.s["res"][id] = float(d[id])

func stock() -> void:
	fill({"air": 95, "water": 40, "food": 20, "heat": 45, "charge": 80, "propellant": 150})

func core() -> Dictionary:
	return v.s["sys"]["core"]

func find(type: String, key := "", val: Variant = null) -> int:
	for i in events.size():
		if events[i]["type"] == type and (key == "" or events[i].get(key) == val):
			return i
	return -1

func learn(n: int) -> void:
	for i in n:
		v.observe(v.s, "t_%s_%d" % [v.s["region"], i])

func _run() -> void:
	await process_frame
	v = root.get_node("Voyage")
	C = load("res://scripts/voyage/core/system.gd")
	Saves = load("res://scripts/voyage/core/saves.gd")
	Saves.dir = "user://voyage_core_test"
	v.event.connect(func(e: Dictionary) -> void: events.append(e))
	_life()
	_harm()
	_rescue()
	_valves()
	_packing()
	_crew()
	_journey()
	_saves()
	await _scene()
	for f in DirAccess.get_files_at(Saves.dir):
		DirAccess.remove_absolute(Saves.dir + "/" + f)
	DirAccess.remove_absolute(Saves.dir)
	print("HARNESS_RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)

func _life() -> void:
	v.new_game(77)
	v.running = false
	run(20)
	ck("the clock waits for you to wake", v.s["res"]["air"] == 40.0)
	run(50)
	ck("but not for ever", v.s["res"]["air"] < 40.0)
	var s := fresh()
	ck("start goods come from the table", s["res"]["air"] == 40.0 and s["res"]["scrap"] == 4.0)
	run(20)
	ck("the open radiator is mentioned at once", find("warning", "id", "cold") >= 0)
	run(580)
	ck("ten careless minutes at Neptune: cold, not dead", s["crew"]["1"]["health"] > 40.0 and core()["temp"] < 4.0, "hp %s temp %s" % [s["crew"]["1"]["health"], core()["temp"]])
	s = fresh()
	v.request("core.radiator", {"open": false})
	run(600)
	ck("ten minutes with the radiator shut: unharmed", s["crew"]["1"]["health"] == 100.0 and core()["rescues"] == 0, str(s["crew"]["1"]))
	ck("but pressing: air is over half gone and warned of", s["res"]["air"] < 20.0 and find("warning", "id", "air") >= 0)
	ck("solar cells are worthless there", 0.12 * C.sun_now(s) < 0.2 * 0.015)
	# somebody who understands: ice, tar and two warm isotopes
	s = fresh()
	v.request("core.radiator", {"open": false})
	for i in 60:
		v.add_res(s, "ice", 0.5)
		if i % 6 == 0:
			v.add_res(s, "tholin", 1)
		if i in [10, 20]:
			v.add_res(s, "isotope", 1)
		if i == 30:
			v.add_res(s, "carbon", 2)
			v.add_res(s, "ammonia", 2)
			v.request("core.valve", {"id": "brew", "times": 2})
		run(60)
		if s["res"]["water"] < 25.0:
			v.request("core.valve", {"id": "melt"})
		if s["res"]["air"] < 50.0:
			v.request("core.valve", {"id": "split", "times": 2})
		if s["res"]["heat"] < 25.0:
			v.request("core.valve", {"id": "burn_tar"})
		while s["res"]["charge"] < 25.0:
			v.request("core.crank")
			v.step(1.0)
	ck("an hour at Neptune is comfortable once understood", s["crew"]["1"]["health"] == 100.0 and s["res"]["air"] > 30.0 and s["res"]["heat"] > 10.0 and core()["rescues"] == 0, str(s["res"]))
	# the Sun turns the problem inside out
	var nets := []
	for id in ["triton", "miranda", "saturn", "jupiter", "ceres", "mars"]:
		s = fresh(id)
		fill({"heat": 40, "charge": 50, "water": 30, "air": 90})
		core()["radiator"] = false
		nets.append(C.rates(s)["heat"])
	ck("shut up tight: colder far out, hotter near in", nets[0] < 0.0 and nets[2] < 0.0 and nets[4] > 0.0 and nets[5] > nets[4], str(nets))
	s = fresh("mars")
	fill({"heat": 40, "charge": 50, "water": 30, "air": 100})
	core()["radiator"] = false
	run(1100)
	ck("Mars with the radiator shut overheats, with a warning", find("warning", "id", "hot") >= 0 and s["res"]["heat"] > 80.0, str(s["res"]["heat"]))
	s = fresh("mars")
	fill({"heat": 40, "charge": 50, "water": 30, "air": 100})
	core()["radiator"] = true
	core()["temp"] = 20.0
	run(1200)
	ck("and with it open is pleasant, on sunlight alone", core()["temp"] > 10.0 and core()["temp"] < 30.0 and s["res"]["charge"] > 90.0, "%s %s" % [core()["temp"], s["res"]["charge"]])
	s = fresh("jupiter")
	fill({"heat": 40, "charge": 50, "water": 15, "air": 100})
	run(600)
	var bare: float = core()["dose"]
	s = fresh("jupiter")
	fill({"heat": 40, "charge": 50, "water": 40, "air": 100})
	run(600)
	ck("Jupiter's radiation builds up; a full water tank stops most of it", bare > 8.0 and core()["dose"] < bare * 0.4, "%s %s" % [bare, core()["dose"]])
	var ins: float = C.rates(s)["heat"]
	v.request("core.set_mod", {"source": "capsule", "name": "insulation", "value": 2.0})
	ck("fitted improvements count", C.rates(s)["heat"] > ins)

func _harm() -> void:
	for id in ["air", "water", "food", "cold", "hot", "dose"]:
		var s := fresh("mars" if id == "hot" else ("jupiter" if id == "dose" else "triton"))
		core()["radiator"] = false
		fill({"air": 90, "water": 30, "food": 20, "heat": 60, "charge": 90})
		core()["temp"] = 20.0
		if id in ["air", "water", "food"]:
			s["res"][id] = 25.0 if id == "air" else (6.0 if id == "water" else 1.6)
		if id == "cold":
			s["res"]["heat"] = 25.0
			core()["radiator"] = true
		if id == "dose":
			s["res"]["water"] = 10.0
			core()["dose"] = 25.0
		var warned := -1.0
		var urged := -1.0
		var hurt := -1.0
		var t := 0.0
		while hurt < 0.0 and t < 7200.0:
			run(1)
			t += 1.0
			for k in {"air": 90.0, "water": 10.0, "food": 20.0, "charge": 90.0}:   # only one thing runs short
				if k != id:
					s["res"][k] = maxf(s["res"][k], 60.0 if k == "air" else 10.0)
			if warned < 0.0 and find("warning", "id", id) >= 0:
				warned = t
			for e in events:
				if urged < 0.0 and e["type"] == "warning" and e["id"] == id and e["level"] == 2:
					urged = t
			if s["crew"]["1"]["health"] < 100.0:
				hurt = t
		ck("%s: warned over two minutes before harm, then urged" % id, warned > 0.0 and hurt - warned >= 120.0 and urged > 0.0 and urged <= hurt, "%s %s %s" % [warned, urged, hurt])
		var hp: float = s["crew"]["1"]["health"]
		run(20)
		ck("%s: harm is gradual" % id, hp - s["crew"]["1"]["health"] < 15.0)

func _rescue() -> void:
	var s := fresh()
	core()["radiator"] = false
	v.add_res(s, "iron", 2)
	v.request("core.aboard", {"aboard": false})
	run(1)
	v.add_res(s, "iron", 3)
	v.add_res(s, "ice", 4)
	run(1)
	var t: float = s["time"]
	v.request("core.hurt", {"amount": 500, "cause": "fall"})
	ck("dying reels you in", find("rescue") >= 0 and s["crew"]["1"]["alive"] == false)
	ck("what you carried is lost, what was stowed is not", is_equal_approx(s["res"]["iron"], 2.0) and s["res"]["ice"] < 0.01, str(s["res"]))
	ck("and half a day", s["time"] - t >= 600.0)
	run(7)
	ck("you come round, weak but alive", s["crew"]["1"]["alive"] and s["crew"]["1"]["health"] >= 40.0 and s["crew"]["1"]["health"] < 50.0)
	v.request("core.aboard", {"aboard": false})
	run(1)
	v.add_res(s, "iron", 3)
	run(1)
	v.request("core.aboard", {"aboard": true})
	run(1)
	s["crew"]["1"]["health"] = 0.0   # another part's doing
	run(1)
	ck("goods brought home are safe, and any part may do the harm", is_equal_approx(s["res"]["iron"], 5.0) and core()["rescues"] == 2)
	fill({"air": 0, "water": 0, "food": 0, "heat": 0, "charge": 0})
	run(900)
	ck("even a dead capsule is not the end", s["res"]["air"] > 0.0 and core()["rescues"] >= 3)

func _valves() -> void:
	var s := fresh()
	fill({"water": 5, "charge": 10, "air": 20, "propellant": 60})
	ck("splitting water", v.request("core.valve", {"id": "split", "times": 2})["times"] == 2 and is_equal_approx(s["res"]["air"], 30.0) and is_equal_approx(s["res"]["water"], 3.0))
	var r: Dictionary = v.request("core.valve", {"id": "melt"})
	ck("no ice, no water, and it says so", not r["ok"] and "ice" in r["msg"])
	fill({"air": 100, "water": 10, "charge": 50, "propellant": 200})
	ck("a full tank wastes nothing", not v.request("core.valve", {"id": "split"})["ok"] and s["res"]["water"] == 10.0)
	fill({"charge": 0})
	for i in 20:
		v.request("core.crank")
		v.step(1.0)
	ck("the hand crank revives a dead battery", s["res"]["charge"] > 8.0)
	ck("one turn at a time", v.request("core.crank")["ok"] and not v.request("core.crank")["ok"])

func _packing() -> void:
	var s := fresh()
	stock()
	var light: float = C.burn_needed(s)
	v.add_res(s, "iron", 30)
	var heavy: float = C.burn_needed(s)
	ck("heavier wants more propellant", heavy > light + 15.0, "%s %s" % [light, heavy])
	learn(3)
	fill({"propellant": light + 4})
	var no: Dictionary = v.request("core.depart")
	ck("too heavy to leave", not no["ok"] and no["check"] == "propellant")
	v.request("core.pack", {"leave": {"iron": 30}})
	ck("left behind means lighter", s["res"]["iron"] == 0.0 and core()["caches"]["triton"]["iron"] == 30.0 and C.burn_needed(s) <= light)
	v.request("core.pack", {"take": {"iron": 10}})
	ck("and can be taken back", s["res"]["iron"] == 10.0 and core()["caches"]["triton"]["iron"] == 20.0)
	v.request("core.pack", {"take": {"iron": 500}, "leave": {"copper": 50}})
	ck("nothing is made from nothing", s["res"]["iron"] == 30.0 and s["res"].get("copper", 0.0) == 0.0)
	v.request("core.pack", {"leave": {"iron": 30}})
	v.request("core.aboard", {"aboard": false})
	ck("nobody is left behind", v.request("core.depart")["check"] == "aboard")
	v.request("core.aboard", {"aboard": true})
	var had: float = s["res"]["propellant"]
	light = C.burn_needed(s)
	ck("away", v.request("core.depart")["ok"] and is_equal_approx(s["res"]["propellant"], had - light))
	ck("no packing under way", not v.request("core.pack", {"leave": {"ice": 1}})["ok"] and not v.request("core.depart")["ok"])
	fresh()
	stock()
	ck("must learn before leaving", v.request("core.depart")["check"] == "learn")
	learn(3)
	fill({"air": 5})
	ck("must have the air", v.request("core.depart")["check"] == "air")

func _crew() -> void:
	var s := fresh("triton", ["1", "2"])
	ck("two capsules, two sets of stores", s["res"]["air"] == 80.0)
	var two: float = C.rates(s)["air"]
	v.request("core.join", {"id": "3", "name": "Third"})
	v.request("core.join", {"id": "3"})
	ck("a third docks once", s["res"]["air"] == 120.0 and s["crew"].size() == 3 and C.rates(s)["air"] < two)

func _journey() -> void:
	var s := fresh()
	var days := 0.0
	var steps := ""
	var asked := 0
	while s["region"] != "earth" and steps.length() < 100:
		var from: String = s["region"]
		stock()
		learn(4)
		core()["radiator"] = s["region"] in ["ceres", "mars"]
		var r: Dictionary = v.request("core.depart")
		if not r["ok"]:
			ck("leaves " + from, false, r["msg"])
			return
		ck("no arriving early from " + from, not v.request("core.arrive")["ok"])
		var air0: float = s["res"]["air"]
		var need: Dictionary = C.forecast(s)
		var guard := 0
		while not s["leg"].is_empty() and guard < 2000:
			guard += 1
			if s["leg"]["pending"] != "":
				var t0: float = s["leg"]["t"]
				run(5)
				ck("the days wait for an answer", s["leg"]["t"] == t0)
				var list: Array = load("res://scripts/voyage/core/passage.gd").EVENTS[s["leg"]["pending"]]["choices"]
				ck("one choice is free: " + s["leg"]["pending"], list.any(func(c: Dictionary) -> bool: return not c.has("cost")))
				var k := asked % list.size()
				if not v.request("core.choose", {"choice": k})["ok"]:
					for j in list.size():
						if v.request("core.choose", {"choice": j})["ok"]:
							break
				asked += 1
			elif C.leg_part(s) >= 1.0:
				ck("the passage from %s cost about what was forecast" % from, air0 - s["res"]["air"] <= need["air"] + 14.0 and s["crew"]["1"]["health"] > 60.0)
				v.request("core.arrive")
			else:
				run(1)
		ck("sailed on from " + from, s["region"] != from, str(s["leg"]))
		if s["region"] == from:
			return
		ck("the calendar moves", core()["days"] > days + 30.0)
		days = core()["days"]
		steps += "+"
	ck("six passages and home", steps.length() == 6 and s["region"] == "earth")
	ck("things happened on the way", asked >= 6)
	var e: Dictionary = core()["ending"]
	ck("the ending remembers", core()["ended"] and find("ending") >= 0 and e["days"] >= 404 and e["stops"] == 6 and e["seen"] >= 24 and e["passage"].size() == asked, str(e))
	var air: float = s["res"]["air"]
	run(60)
	ck("and nothing can go wrong any more", s["res"]["air"] == air)

func _saves() -> void:
	var s := fresh()
	stock()
	learn(3)
	v.request("core.depart")
	run(20)
	ck("saved in the middle of a leg", Saves.write("slot1", v))
	var before: Dictionary = JSON.parse_string(v.save_json())
	fresh("mars")
	ck("loaded in the middle of a leg", Saves.read("slot1", v) and JSON.parse_string(v.save_json()) == before and not v.s["leg"].is_empty())
	v.running = false
	var i: Dictionary = Saves.info("slot1")
	ck("the log names it", "Neptune" in i["place"] and "Uranus" in i["place"], str(i))
	var a: String = v.save_json()
	run(60)
	var one: String = v.save_json()
	v.load_json(a)
	v.running = false
	run(60)
	ck("a loaded voyage goes on exactly the same", JSON.parse_string(one) == JSON.parse_string(v.save_json()))
	while not v.s["leg"].is_empty():
		if v.s["leg"]["pending"] != "":
			v.request("core.choose", {"choice": 1})
		run(1)
	ck("and arrives by itself in the end", v.s["region"] == "miranda")
	# a second save keeps the first as a spare, and damage falls back on it
	Saves.write("slot1", v)
	_scribble("slot1.json", "{\"voyage\": 1, \"state\": \"{\\\"vers")
	fresh("mars")
	ck("a torn file falls back on the spare", Saves.read("slot1", v) and v.s["region"] == "triton")
	v.running = false
	ck("saving over a torn file keeps the good spare", Saves.write("slot1", v) and FileAccess.file_exists(Saves.path("slot1") + ".bak") and Saves.info("slot1").has("sum"))
	for bad in ["", "null", "[]", "not a save", "{\"voyage\":1}", JSON.stringify({"voyage": 1, "state": "{}", "sum": "{}".md5_text()}),
			JSON.stringify({"voyage": 1, "state": "{\"version\":1}", "sum": "{\"version\":1}".md5_text()})]:
		_scribble("slot2.json", bad)
		var was: String = v.save_json()
		ck("refused, and nothing disturbed: %s" % bad.left(24), not Saves.read("slot2", v) and v.save_json() == was)
	var alien: Dictionary = JSON.parse_string(v.save_json())
	alien["region"] = "nowhere"
	ck("a state from nowhere is refused", not v.load_json(JSON.stringify(alien)))
	ck("no such slot", not Saves.write("../oops", v))
	ck("empty slots say so", Saves.info("slot3").is_empty())
	ck("no autosave unless asked", not v.autosave and not FileAccess.file_exists(Saves.path("auto")))

func _scribble(name: String, text: String) -> void:
	var f := FileAccess.open(Saves.dir + "/" + name, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func press(key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = true
	root.push_input(e)

func until(f: Callable, sec := 12.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < end:
		if f.call():
			return true
		await process_frame
	return false

## A stand-in that is out of doors, to see who the core part brings home.
class Body extends Node3D:
	var aboard := false
class Pod extends Node3D:
	func board(p: Node3D) -> void:
		p.aboard = true

## The whole way through the scene with the keyboard: title, waking, the board, a passage, arrival, the end, the front page.
func _scene() -> void:
	var Launch: GDScript = load("res://scripts/voyage/core/launch.gd")
	for slot in Saves.SLOTS:
		for x in ["", ".bak"]:
			if FileAccess.file_exists(Saves.path(slot) + x):
				DirAccess.remove_absolute(Saves.path(slot) + x)
	ck("nothing to continue yet", not Launch.can_continue() and not Launch.any_save())
	Launch.start(self)
	ck("Begin opens the voyage", await until(func() -> bool: return current_scene != null and current_scene.get("views") != null and not v.s.is_empty()))
	var w: Node3D = current_scene
	var c: Node3D = w.views["core"]
	await process_frame
	await process_frame
	ck("you wake in the dark", c._seq == "wake" and c._lamp_rect.visible and not core()["awake"])
	press(KEY_TAB)
	ck("any key wakes you sooner, and starts the clock", await until(func() -> bool: return core()["awake"] and c._seq == ""))
	press(KEY_TAB)
	await process_frame
	ck("Tab opens the board", c._board != null and w.menu_open)
	c._board._rad.pressed.emit()
	ck("its radiator lever works", core()["radiator"] == false and c._board._rad.text.begins_with("Radiator is shut"))
	ck("it will not let you leave unready", c._board._go_btn.disabled)
	stock()
	learn(3)
	c._board.refresh()
	c._board._go_btn.pressed.emit()
	await process_frame
	ck("and then it does", not v.s["leg"].is_empty() and c._board == null)
	await process_frame
	ck("the place is left behind, the sky between shows", w.in_passage and c.sky.visible and c._leg_box.visible)
	press(KEY_ENTER)
	ck("Enter turns in", v.s["leg"]["asleep"])
	v.running = false
	while v.s["leg"]["pending"] == "":
		v.step(0.25)
	await process_frame
	await process_frame
	ck("a question appears", c._choice != null and c._choice_btns.size() >= 2)
	var asked: String = v.s["leg"]["pending"]
	var list: Array = c._choice_btns.duplicate()
	for i in list.size():
		if not list[i].disabled:
			press(KEY_1 + i)
			break
	await process_frame
	ck("a number key answers it", v.s["leg"]["pending"] != asked and v.s["leg"]["events"][0]["choice"] >= 0)
	while c.Core.leg_part(v.s) < 1.0:
		if v.s["leg"]["pending"] != "":
			for i in 3:
				if v.request("core.choose", {"choice": i})["ok"]:
					break
		v.step(0.25)
	await process_frame
	await process_frame
	press(KEY_ENTER)
	await process_frame
	ck("Enter lights the engine", v.s["region"] == "miranda" and not w.in_passage and w.region["id"] == "miranda")
	ck("arrival is announced, and saved", c._title.visible and "Uranus" in c._title_big.text and Saves.info("auto").get("place", "") == "Uranus", str(Saves.info("auto")))
	w.player = Body.new()
	w.capsule = Pod.new()
	w.add_child(w.player)
	w.add_child(w.capsule)
	await process_frame
	ck("the system is told you went outside", core()["out"].has("1"))
	v.request("core.hurt", {"amount": 200, "cause": "test"})
	ck("the line puts you back in the capsule", w.player.aboard and c._seq == "rescue")
	v.set_region("earth")
	await process_frame
	await process_frame
	ck("Earth brings the ending", c._page_kind == "end" and c._pages.size() >= 4)
	v.autosave = false
	# the front page, with something to carry on with
	c._close_page()
	v.set_region("mars")
	core()["ended"] = false
	Saves.write("auto", v)
	var old := w.get_instance_id()
	Launch.start(self)
	ck("the front page waits", await until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != old and current_scene.views["core"]._page_kind == "front"))
	ck("with the clock stopped", not v.running and v.s["region"] == "mars" and Launch.can_continue())
	c = current_scene.views["core"]
	c._carry_on("auto")
	await process_frame
	ck("carrying on", v.running and v.s["region"] == "mars" and c._page == null and current_scene.region["id"] == "mars")
	c._front_page()
	c._start_over()
	await process_frame
	ck("or waking up again", v.s["region"] == "triton" and c._seq == "wake")
	v.autosave = false
	current_scene.queue_free()
	await process_frame
