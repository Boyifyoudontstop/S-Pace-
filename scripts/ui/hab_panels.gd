extends CanvasLayer
## Modal UIs: modules (build/repair), crafting + experiment + blueprint journal, hydroponics, radio,
## airlock, log. Rebuilds its content only when the relevant state changes.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const UI = preload("res://scripts/ui/hab_ui.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const HY = preload("res://scripts/sim/hydroponics.gd")
const CR = preload("res://scripts/sim/crafting.gd")

signal closed
signal message(text: String, good: bool)
signal eva_requested

var kind := ""
var ctx := {}
var is_open := false
var tab := "recipes"
var exp_sel: Array = []
var exp_msg := ""
var crop_pick := "lettuce"
var _frame: PanelContainer
var _title: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _sig := ""
var _dim: ColorRect
const NON_ITEMS := ["o2", "co2", "power", "food"]

func _ready() -> void:
	layer = 20
	visible = false
	_dim = ColorRect.new()
	_dim.color = Color(0, 0.03, 0.04, 0.55)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", UI.panel_style())
	_frame.set_anchors_preset(Control.PRESET_CENTER)
	_frame.custom_minimum_size = Vector2(940, 560)
	_frame.size = Vector2(940, 560)
	_frame.position = Vector2(-470, -290)
	add_child(_frame)
	var v := VBoxContainer.new()
	_frame.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_title = UI.label("", 26, HT.AMBER)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_child(UI.button("CLOSE  [Esc]", close, HT.CHERRY))
	var rule := ColorRect.new()
	rule.color = HT.TEAL
	rule.custom_minimum_size = Vector2(0, 3)
	v.add_child(rule)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_scroll.add_child(_body)

func open(k: String, c := {}) -> void:
	kind = k
	ctx = c
	is_open = true
	visible = true
	_sig = ""
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh(true)

func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func _s() -> Dictionary:
	return Sim.state()

func _signature() -> String:
	var s := _s()
	var r := {}
	for k in s["res"]:
		r[k] = int(float(s["res"][k]))
	var jobs := []
	for j in s["jobs"]:
		jobs.append(int(float(j["left"])))
	var plots := []
	if s["modules"].has("hydroponics"):
		for p in HY.plots(s):
			plots.append(0 if p.is_empty() else int(float(p["progress"]) / 5.0))
	return str([kind, tab, r, s["modules"], jobs, plots, s["known_recipes"].size(), s["journal"].size(), exp_sel, exp_msg,
		int(s["act"]), s["flags"], s["shield"]["on"], s["log"].size(), crop_pick])

func _process(_d: float) -> void:
	if is_open:
		refresh(false)

func refresh(force: bool) -> void:
	var sg := _signature()
	if sg == _sig and not force:
		return
	_sig = sg
	var sy := _scroll.scroll_vertical
	for c in _body.get_children():
		c.queue_free()
	match kind:
		"modules": _modules()
		"craft": _craft()
		"hydro": _hydro()
		"radio": _radio()
		"airlock": _airlock()
		"log": _log()
	_scroll.set_deferred("scroll_vertical", sy)

func act(action: String, args := {}) -> Dictionary:
	var r: Dictionary = Sim.request(action, args)
	var m := str(r.get("msg", "done" if r.get("ok", false) else "failed"))
	message.emit(m, bool(r.get("ok", false)))
	_sig = ""
	return r

func _cost_bb(cost: Dictionary, mult := 1.0) -> String:
	var s := _s()
	var parts: Array = []
	for k in cost:
		var need: float = float(cost[k]) * mult
		var have: float = float(s["res"].get(k, 0.0))
		var col := "#f2e8c4" if have + 0.0001 >= need else "#ff6a5a"
		parts.append("[color=%s]%s %d[/color]" % [col, UI.nice(k), int(ceil(need))])
	return "  ".join(parts) if not parts.is_empty() else "free"

func _stores_line() -> Control:
	var s := _s()
	var parts: Array = []
	for k in s["res"]:
		if k in NON_ITEMS or float(s["res"][k]) < 0.5:
			continue
		parts.append("%s %d" % [UI.nice(k), int(s["res"][k])])
	var l := UI.label("STORES:  " + ("   ".join(parts) if not parts.is_empty() else "empty"), 14, Color(HT.CREAM, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(880, 0)
	return l

func _card() -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(Color(0.08, 0.2, 0.22, 0.7), Color(HT.TEAL, 0.6), 1, 8))
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v

func _afford(cost: Dictionary, mult: float) -> bool:
	var s := _s()
	for k in cost:
		if float(s["res"].get(k, 0.0)) + 0.0001 < float(cost[k]) * mult:
			return false
	return true

# ---------------------------------------------------------------- modules
func _modules() -> void:
	var s := _s()
	var filter: Array = ctx.get("filter", [])
	_title.text = str(ctx.get("title", "STATION COMPUTER: MODULES"))
	_body.add_child(_stores_line())
	var mods: Dictionary = SD.modules()
	for id in mods:
		if not filter.is_empty() and not filter.has(id):
			continue
		var def: Dictionary = mods[id]
		var built: bool = s["modules"].has(id)
		var lv: int = int(s["modules"][id]["level"]) if built else 0
		var maxl: int = int(def["max_level"])
		var card := _card()
		var head := HBoxContainer.new()
		card.add_child(head)
		var st := "NOT BUILT"
		var stc := Color(0.6, 0.6, 0.55)
		if built:
			var m: Dictionary = s["modules"][id]
			st = "ONLINE" if m.get("on", true) else "SWITCHED OFF"
			stc = HT.TEAL if m.get("on", true) else HT.AMBER
			st += "   LV %d/%d   CONDITION %d%%" % [lv, maxl, int(float(m["cond"]) * 100.0)]
		var nm := UI.label(str(def["name"]).to_upper(), 19, HT.CREAM)
		nm.custom_minimum_size = Vector2(250, 0)
		head.add_child(nm)
		var sl := UI.label(st, 14, stc)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(sl)
		card.add_child(UI.label(str(def["desc"]), 13, Color(HT.CREAM, 0.7)))
		var br := HBoxContainer.new()
		br.add_theme_constant_override("separation", 10)
		card.add_child(br)
		var mult: float = pow(float(def.get("upgrade_mult", 1.5)), lv)
		var cost_l := UI.rich("[b]COST[/b]  " + _cost_bb(def["cost"], mult), 14)
		cost_l.custom_minimum_size = Vector2(430, 0)
		br.add_child(cost_l)
		var req_ok := true
		for r in def.get("requires", []):
			if not s["modules"].has(r):
				req_ok = false
		if lv < maxl:
			var can: bool = req_ok and _afford(def["cost"], mult)
			var label := ("BUILD" if lv == 0 else "UPGRADE") if req_ok else "NEEDS " + UI.nice(str(def["requires"][0])).to_upper()
			br.add_child(UI.button(label, func(): act("build", {"module": id}), HT.TEAL, not can))
		if built:
			var m2: Dictionary = s["modules"][id]
			var rc: float = ceilf((1.0 - float(m2["cond"])) * 5.0)
			if rc > 0.0:
				br.add_child(UI.button("REPAIR (%d metal)" % int(rc), func(): act("repair", {"module": id}), HT.BRASS, float(s["res"].get("metal", 0)) < rc))
			var on: bool = bool(m2.get("on", true))
			br.add_child(UI.button("SWITCH OFF" if on else "SWITCH ON", func(): act("toggle", {"module": id, "on": not on}), HT.CHERRY if on else HT.TEAL))

# ---------------------------------------------------------------- crafting
func _craft() -> void:
	var s := _s()
	_title.text = "FABRICATION: " + str(ctx.get("title", "WORKBENCH"))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_body.add_child(tabs)
	for t in [["recipes", "RECIPES"], ["experiment", "EXPERIMENT"], ["journal", "BLUEPRINT JOURNAL"]]:
		var tid: String = t[0]
		tabs.add_child(UI.button(t[1], func():
			tab = tid
			_sig = "", HT.AMBER if tab == tid else HT.TEAL))
	_body.add_child(_stores_line())
	match tab:
		"recipes": _recipes(s)
		"experiment": _experiment(s)
		"journal": _journal(s)

func _recipes(s: Dictionary) -> void:
	var filt: String = str(ctx.get("station", ""))
	if not s["jobs"].is_empty():
		var jc := _card()
		jc.add_child(UI.label("IN PROGRESS", 13, HT.AMBER))
		for j in s["jobs"]:
			var r: Dictionary = CR.recipe(str(j["recipe"]))
			var jr := HBoxContainer.new()
			jc.add_child(jr)
			var l := UI.label(str(r["name"]), 15)
			l.custom_minimum_size = Vector2(250, 0)
			jr.add_child(l)
			jr.add_child(UI.bar(1.0 - float(j["left"]) / maxf(0.1, float(r["time"])), HT.AMBER, 300))
	for id in s["known_recipes"]:
		var r: Dictionary = CR.recipe(str(id))
		if r.is_empty():
			continue
		var st: String = str(r["station"])
		if filt != "" and st != filt and st != "hand":
			continue
		var card := _card()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var nm := UI.label(str(r["name"]).to_upper(), 17)
		nm.custom_minimum_size = Vector2(240, 0)
		row.add_child(nm)
		var built: bool = st == "hand" or s["modules"].has(st)
		var outs: Array = []
		for k in r["outputs"]:
			outs.append("%d %s" % [int(r["outputs"][k]), UI.nice(k)])
		var info := UI.rich("[color=#7fd8d0]%s[/color]%s   %s  ->  %s   (%ds)" % [
			UI.nice(st), "" if built else " [color=#ff6a5a](not built)[/color]", _cost_bb(r["inputs"]), ", ".join(outs), int(r["time"])], 14)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var can: bool = built and _afford(r["inputs"], 1.0)
		row.add_child(UI.button("MAKE", func(): act("craft", {"recipe": id}), HT.TEAL, not can))

func _experiment(s: Dictionary) -> void:
	var c := _card()
	c.add_child(UI.label("Pick two to four different items from your stores and combine them. Nobody has written this down yet.", 14, Color(HT.CREAM, 0.8)))
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.custom_minimum_size = Vector2(880, 0)
	c.add_child(grid)
	for k in s["res"]:
		if k in NON_ITEMS or float(s["res"][k]) < 1.0:
			continue
		var on: bool = exp_sel.has(k)
		var key: String = k
		grid.add_child(UI.button("%s  x%d" % [UI.nice(k), int(s["res"][k])], func():
			if exp_sel.has(key):
				exp_sel.erase(key)
			elif exp_sel.size() < 4:
				exp_sel.append(key)
			_sig = "", HT.AMBER if on else HT.TEAL))
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 10)
	_body.add_child(slots)
	slots.add_child(UI.label("EXPERIMENT SLOTS", 15, HT.AMBER))
	for i in 4:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UI.box(Color(0.02, 0.07, 0.08), HT.AMBER, 2, 20))
		pc.custom_minimum_size = Vector2(150, 40)
		var l := UI.label(UI.nice(str(exp_sel[i])) if i < exp_sel.size() else "-", 15, HT.CREAM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pc.add_child(l)
		slots.add_child(pc)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 10)
	_body.add_child(r2)
	r2.add_child(UI.button("COMBINE", func():
		var res: Dictionary = act("experiment", {"items": exp_sel.duplicate()})
		exp_msg = str(res.get("msg", ""))
		if res.get("discovered", false):
			exp_msg = "NEW BLUEPRINT! " + exp_msg
		exp_sel.clear()
		_sig = "", HT.CHERRY, exp_sel.size() < 2))
	r2.add_child(UI.button("CLEAR", func():
		exp_sel.clear()
		_sig = "", HT.TEAL))
	if exp_msg != "":
		var ml := UI.label(exp_msg, 17, HT.AMBER)
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.custom_minimum_size = Vector2(880, 0)
		_body.add_child(ml)

func _journal(s: Dictionary) -> void:
	var rt: Dictionary = SD.recipes_table()
	var total: int = rt["recipes"].size()
	var c := _card()
	c.add_child(UI.label("BLUEPRINTS  %d of %d" % [s["known_recipes"].size(), total], 16, HT.AMBER))
	for id in rt["recipes"]:
		var r: Dictionary = rt["recipes"][id]
		if s["known_recipes"].has(id):
			var outs: Array = []
			for k in r["outputs"]:
				outs.append(UI.nice(k))
			c.add_child(UI.rich("[color=#7fd8d0]%s[/color]   %s -> %s" % [str(r["name"]).to_upper(), _cost_bb(r["inputs"]), ", ".join(outs)], 14))
		else:
			c.add_child(UI.label("???  undiscovered blueprint (%s)" % UI.nice(str(r["station"])), 14, Color(HT.CREAM, 0.4)))
	var c2 := _card()
	c2.add_child(UI.label("EXPERIMENT LOG", 16, HT.AMBER))
	if s["journal"].is_empty():
		c2.add_child(UI.label("No experiments yet.", 14, Color(HT.CREAM, 0.6)))
	for e in s["journal"]:
		var t: float = float(e["t"])
		var good: bool = e["result"] == "success"
		var txt := "%d:%02d   %s   ->   %s" % [int(t) / 60, int(t) % 60, str(e["key"]).replace("+", " + "), ("BLUEPRINT: " + UI.nice(str(e["recipe"]))) if good else "nothing useful"]
		c2.add_child(UI.label(txt, 14, HT.TEAL if good else Color(HT.CREAM, 0.6)))

# ---------------------------------------------------------------- hydroponics
func _hydro() -> void:
	var s := _s()
	_title.text = "HYDROPONICS LAB"
	_body.add_child(_stores_line())
	if not s["modules"].has("hydroponics"):
		var c := _card()
		c.add_child(UI.label("The lab is an empty bay. Build the Hydroponics Lab at the station computer (command deck).", 16))
		return
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 8)
	_body.add_child(hr)
	hr.add_child(UI.label("SEED STOCK:", 15, HT.AMBER))
	for cid in SD.crops():
		var cc: String = cid
		hr.add_child(UI.button(str(SD.crops()[cid]["name"]).to_upper(), func():
			crop_pick = cc
			_sig = "", HT.AMBER if crop_pick == cid else HT.TEAL))
	var ps: Array = HY.plots(s)
	for i in ps.size():
		var p: Dictionary = ps[i]
		var card := _card()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var nm := UI.label("TROUGH %d" % (i + 1), 16)
		nm.custom_minimum_size = Vector2(110, 0)
		row.add_child(nm)
		var idx := i
		if p.is_empty():
			var l := UI.label("empty", 15, Color(HT.CREAM, 0.6))
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			row.add_child(UI.button("PLANT " + str(SD.crops()[crop_pick]["name"]).to_upper(), func(): act("plant", {"plot": idx, "crop": crop_pick}), HT.TEAL))
		else:
			var st: int = HY.stage_of(str(p["crop"]), float(p["progress"]))
			var secs: Array = SD.crops()[p["crop"]]["stage_secs"]
			var tot := 0.0
			for q in secs:
				tot += float(q)
			var wilt: bool = float(p["wilt"]) > 5.0
			var l2 := UI.label("%s: %s%s" % [str(SD.crops()[p["crop"]]["name"]), str(HY.STAGE_NAMES[st]).to_upper(), "   (wilting!)" if wilt else ""], 15, Color(1, 0.5, 0.4) if wilt else HT.CREAM)
			l2.custom_minimum_size = Vector2(330, 0)
			row.add_child(l2)
			row.add_child(UI.bar(float(p["progress"]) / tot, HT.TEAL, 200))
			row.add_child(UI.button("HARVEST", func(): act("harvest", {"plot": idx}), HT.CHERRY, st < 3))

# ---------------------------------------------------------------- radio / airlock / log
func _radio() -> void:
	var s := _s()
	var acts: Dictionary = SD.story()["acts"]
	var a: Dictionary = acts.get(str(s["act"]), {})
	_title.text = "RADIO AND NAVIGATION"
	var c := _card()
	c.add_child(UI.label("ACT %d: %s" % [int(s["act"]), str(a.get("name", "")).to_upper()], 22, HT.AMBER))
	var g := UI.label(str(a.get("goal", "")), 16)
	g.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	g.custom_minimum_size = Vector2(860, 0)
	c.add_child(g)
	var has: bool = s["modules"].has("comms_array")
	c.add_child(UI.label("Transmitter dish: " + ("ONLINE" if has else "MISSING (build a Comms Array; needs an antenna dish from the fabricator)"), 15, HT.TEAL if has else HT.CHERRY))
	var c2 := _card()
	c2.add_child(UI.label("RECENT TRANSMISSIONS", 14, HT.AMBER))
	var n := 0
	for i in range(s["log"].size() - 1, -1, -1):
		var e: Dictionary = s["log"][i]
		if e["speaker"] == "RADIO" or e["speaker"] == "STATION":
			var l := UI.label("%s: %s" % [e["speaker"], e["text"]], 14, Color(HT.CREAM, 0.85))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(860, 0)
			c2.add_child(l)
			n += 1
			if n >= 5:
				break
	if s["flags"].get("choice_pending", false):
		var c3 := _card()
		c3.add_child(UI.label("THE NAVIGATION CORE IS INSTALLED. CHOOSE A COURSE.", 18, HT.CHERRY))
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 14)
		c3.add_child(r)
		r.add_child(UI.button("COURSE HOME: carry the future to Earth", func(): act("choose", {"option": "home"}), HT.TEAL, false, 17))
		r.add_child(UI.button("COURSE SIGNAL: follow the light beyond Saturnia", func(): act("choose", {"option": "signal"}), HT.CHERRY, false, 17))

func _airlock() -> void:
	var s := _s()
	_title.text = "AIRLOCK 1"
	_body.add_child(_stores_line())
	var c := _card()
	c.add_child(UI.label("EVA SUIT LOCKER", 18, HT.AMBER))
	var su: Dictionary = SD.eva().get("suit", {})
	var o2: float = float(su.get("o2", 100))
	var pr: float = float(su.get("prop", 100))
	var cargo: int = int(su.get("cargo", 8))
	var up: Dictionary = SD.eva().get("upgrades", {})
	var have: Array = []
	for item in up:
		if float(s["res"].get(item, 0.0)) >= 1.0:
			o2 += float(up[item].get("o2", 0.0))
			pr += float(up[item].get("prop", 0.0))
			cargo += int(up[item].get("cargo", 0))
			have.append(UI.nice(item))
	var cost_o2: float = o2 * float(su.get("refill_o2_cost", 0.5))
	var info := UI.rich("Suit tank [color=#7fd8d0]%d O2[/color] (costs [color=#ff9a6a]%d station O2[/color] to fill)   propellant [color=#ffcc66]%d[/color]   cargo [color=#e8e0c0]%d[/color]\nCanisters in stores: O2 x%d, propellant x%d (up to 2 of each go with you)\nUpgrades fitted: %s" % [
		int(o2), int(cost_o2), int(pr), cargo, int(s["res"].get("o2_canister", 0.0)), int(s["res"].get("prop_canister", 0.0)),
		", ".join(have) if not have.is_empty() else "none yet (fabricator, blueprints from wrecks)"], 15)
	info.custom_minimum_size = Vector2(860, 0)
	c.add_child(info)
	var tip := UI.label("Out there: WASD thrust, Space/Ctrl up/down, Q/E roll, Shift boost, X brake, LMB cut, RMB scan wrecks, R/T canisters, G dock. If the air runs out you wake here and lose your cargo.", 14, Color(HT.CREAM, 0.8))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(860, 0)
	c.add_child(tip)
	c.add_child(UI.button("SUIT UP AND CYCLE THE LOCK", func(): eva_requested.emit(), HT.TEAL, false))

func _log() -> void:
	var s := _s()
	_title.text = "SHIP'S LOG AND CREW LOCKER"
	_body.add_child(_stores_line())
	var c := _card()
	c.add_child(UI.label("LOG (newest first)", 14, HT.AMBER))
	for i in range(s["log"].size() - 1, -1, -1):
		var e: Dictionary = s["log"][i]
		var t: float = float(e["t"])
		var l := UI.label("%d:%02d  %s: %s" % [int(t) / 60, int(t) % 60, e["speaker"], e["text"]], 14, Color(HT.CREAM, 0.9))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(860, 0)
		c.add_child(l)
