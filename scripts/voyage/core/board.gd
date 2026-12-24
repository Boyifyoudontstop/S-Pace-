extends Control
## The stores board (Tab): what is in the hold, the capsule's valves, what to leave behind, and the way home.
const K = preload("res://scripts/voyage/core/cards.gd")
const Core = preload("res://scripts/voyage/core/system.gd")
const Saves = preload("res://scripts/voyage/core/saves.gd")
const LIFE := ["air", "water", "food", "heat", "charge", "propellant"]
const TINT := {"air": Color(0.35, 0.68, 0.78), "water": Color(0.18, 0.47, 0.72), "food": Color(0.62, 0.60, 0.22), "heat": Color(0.88, 0.45, 0.20),
	"charge": Color(0.88, 0.68, 0.22), "propellant": Color(0.60, 0.42, 0.62)}
signal closed
signal loaded

var _life := {}
var _valves := {}
var _goods := {}
var _goods_box: GridContainer
var _goods_none: Label
var _checks: VBoxContainer
var _check_rows: Array = []
var _status: Label
var _rad: Button
var _go_btn: Button
var _next: Label
var _next_sub: Label
var _route: K.Route
var _slots: Array = []
var _line: Label
var _t := 0.0

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.02, 0.03, 0.45)
	add_child(K.full(dim))
	var mid := CenterContainer.new()
	add_child(K.full(mid))
	var card := K.card()
	mid.add_child(card)
	var all := K.column(12)
	card.add_child(all)
	var head := K.row(12)
	all.add_child(head)
	head.add_child(K.Star.new(40))
	var t := K.label("Stores and Passage", 28, K.TEAL, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(K.button("Close  (Tab)", func() -> void: closed.emit()))
	var cols := K.row(20)
	all.add_child(cols)
	_hold(cols)
	_middle(cols)
	_way(cols)
	_line = K.label(" ", 16, K.CHERRY)
	all.add_child(_line)
	refresh()

func _title(to: Control, text: String) -> void:
	to.add_child(K.label(text.to_upper(), 14, K.TEAL_L.darkened(0.15), true))

func _hold(cols: Control) -> void:
	var c := K.column(9)
	c.custom_minimum_size.x = 300
	cols.add_child(c)
	_title(c, "In the hold")
	for id in LIFE:
		var r := K.row(8)
		c.add_child(r)
		var n := K.label(str(id).capitalize(), 16)
		n.custom_minimum_size.x = 88
		r.add_child(n)
		var b := K.Bar.new(110, 12)
		r.add_child(b)
		var a := K.label("", 16)
		a.custom_minimum_size.x = 34
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(a)
		var w := K.label("", 13, K.INK_L)
		w.custom_minimum_size.x = 74
		r.add_child(w)
		_life[id] = {"bar": b, "n": a, "left": w}
	_status = K.label("", 15, K.INK_L)
	c.add_child(_status)
	_rad = K.button("", func() -> void: _ask("core.radiator"))
	c.add_child(_rad)
	c.add_child(K.button("Turn the hand crank", func() -> void: _ask("core.crank")))
	_title(c, "The log")
	for slot in ["slot1", "slot2", "slot3"]:
		var r := K.row(6)
		c.add_child(r)
		var l := K.label("", 13, K.INK_L)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		r.add_child(l)
		r.add_child(K.button("Save", _save.bind(slot), 13))
		var lb := K.button("Load", _load.bind(slot), 13)
		r.add_child(lb)
		_slots.append({"slot": slot, "label": l, "load": lb})
	_log_refresh()

func _middle(cols: Control) -> void:
	var c := K.column(6)
	c.custom_minimum_size.x = 390
	cols.add_child(c)
	_title(c, "Valves")
	var vs: Dictionary = Core.supplies()["valves"]
	for id in vs:
		var v: Dictionary = vs[id]
		var r := K.row(10)
		c.add_child(r)
		var b := K.button(v["name"], func() -> void: _ask("core.valve", {"id": id}), 14)
		b.custom_minimum_size.x = 138
		r.add_child(b)
		r.add_child(K.label("%s  →  %s" % [_sum(v["in"]), _sum(v["out"]) if not v["out"].is_empty() else "nothing at all"], 13, K.INK_L))
		_valves[id] = b
	_title(c, "Goods: aboard, and left here")
	_goods_none = K.label("Nothing but dust and good intentions.", 14, K.INK_L)
	c.add_child(_goods_none)
	_goods_box = GridContainer.new()
	_goods_box.columns = 2
	_goods_box.add_theme_constant_override("h_separation", 16)
	_goods_box.add_theme_constant_override("v_separation", 4)
	c.add_child(_goods_box)

func _sum(d: Dictionary) -> String:
	var parts: Array = []
	for id in d:
		parts.append("%s %s" % [String.num(float(d[id]), 1).trim_suffix(".0"), id])
	return " + ".join(parts)

func _way(cols: Control) -> void:
	var c := K.column(8)
	c.custom_minimum_size.x = 340
	cols.add_child(c)
	_title(c, "The way home")
	var names: Array = []
	for id in Core.regions():
		names.append(Core.regions()[id]["short"])
	_route = K.Route.new(names, 350, K.INK)
	c.add_child(_route)
	_next = K.label("", 21, K.INK, true)
	c.add_child(_next)
	_next_sub = K.para("", 14, K.INK_L, 340)
	c.add_child(_next_sub)
	_checks = K.column(4)
	c.add_child(_checks)
	_go_btn = K.button("", _leave, 18, true)
	c.add_child(_go_btn)

func _leave() -> void:
	if _ask("core.depart")["ok"]:
		closed.emit()

func _ask(action: String, args: Dictionary = {}) -> Dictionary:
	var r: Dictionary = Voyage.request(action, args, Voyage.me)
	_line.text = str(r.get("msg", "")) if str(r.get("msg", "")) != "" else " "
	_line.add_theme_color_override("font_color", K.TEAL if r.get("ok", false) else K.CHERRY)
	refresh()
	return r

func _save(slot: String) -> void:
	var ok: bool = Voyage.is_authority and Saves.write(slot, Voyage)
	_line.text = "Written in the log, in ink." if ok else "The log would not take it. Is the disk full?"
	if not Voyage.is_authority:
		_line.text = "Only the first capsule keeps the log."
	_log_refresh()

func _load(slot: String) -> void:
	if Voyage.is_authority and Saves.read(slot, Voyage):
		loaded.emit()
		closed.emit()
	else:
		_line.text = "That page of the log cannot be read."

func _log_refresh() -> void:
	for e in _slots:
		var i := Saves.info(e["slot"])
		e["label"].text = "Empty page" if i.is_empty() else ("Unreadable page" if i.has("broken") else "Day %d, %s" % [int(i["day"]), i["place"]])
		e["load"].disabled = not i.has("sum")

func _process(delta: float) -> void:
	_t += delta
	if _t >= 0.25:
		_t = 0.0
		refresh()

static func span(sec: float) -> String:
	if sec > 86400.0:
		return "steady"
	return "%d min left" % int(sec / 60.0) if sec >= 60.0 else "nearly gone"

func refresh() -> void:
	var s: Dictionary = Voyage.s
	if s.is_empty() or not s["sys"].has("core"):
		return
	var c: Dictionary = s["sys"]["core"]
	var on_leg: bool = not s["leg"].is_empty()
	var rates := Core.rates(s)
	for id in LIFE:
		var n := Core.amount(s, id)
		var e: Dictionary = _life[id]
		var low := int(c["warn"].get("cold" if id == "heat" else id, 0)) > 0
		e["bar"].put(n / Core.cap(s, id), K.CHERRY if low else TINT[id])
		e["n"].text = str(int(n))
		var r := float(rates.get(id, 0.0)) * (float(Core.LEG_X.get(id, 1.0)) if on_leg else 1.0)
		e["left"].text = "" if id == "propellant" else ("rising" if r > 0.0005 else span(n / maxf(-r, 0.000001)))
	var open: bool = c["radiator"]
	_status.text = "Cabin %d degrees    Film badge %d%%" % [roundi(float(c["temp"])), roundi(float(c["dose"]))]
	_rad.text = "Radiator is OPEN: shut it" if open else "Radiator is shut: open it"
	for id in _valves:
		_valves[id].disabled = not Voyage.has_res(s, Core.supplies()["valves"][id]["in"])
	_goods_refresh(s, c, on_leg)
	_way_refresh(s, c, on_leg)

func _goods_refresh(s: Dictionary, c: Dictionary, on_leg: bool) -> void:
	var box: Dictionary = c["caches"].get(str(s["region"]), {}) if not on_leg else {}
	var any := false
	for id in Core.supplies()["materials"]:
		var have := Core.amount(s, id)
		var left := float(box.get(id, 0.0))
		var show_ := have >= 0.05 or left >= 0.05
		any = any or show_
		if show_ and not _goods.has(id):
			var r := K.row(4)
			var l := K.label("", 14)
			l.custom_minimum_size.x = 122
			r.add_child(l)
			r.add_child(K.button("−", _shift.bind(id, "leave"), 13))
			r.add_child(K.button("+", _shift.bind(id, "take"), 13))
			_goods_box.add_child(r)
			_goods[id] = {"row": r, "label": l}
		if _goods.has(id):
			_goods[id]["row"].visible = show_
			_goods[id]["label"].text = "%s %d%s" % [str(id).capitalize(), roundi(have), "  (%d)" % roundi(left) if left >= 0.5 else ""]
			_goods[id]["row"].get_child(1).disabled = on_leg or have < 0.05
			_goods[id]["row"].get_child(2).disabled = on_leg or left < 0.05
	_goods_none.visible = not any

func _shift(id: String, way: String) -> void:
	_ask("core.pack", {way: {id: 1.0 if not Input.is_key_pressed(KEY_SHIFT) else 10.0}})

func _way_refresh(s: Dictionary, c: Dictionary, on_leg: bool) -> void:
	var order: Array = Core.regions().keys()
	var here := Core.region(s)
	_route.put(order.find(str(s["region"])) + Core.leg_part(s))
	var next := str(here["next"])
	if next == "" or on_leg:
		_next.text = "Home" if next == "" else "Under way to %s" % Core.region(s, next)["short"]
		_next_sub.text = str(here["line"]) if next == "" else "Day %d of the passage. Nothing to do but live here." % int(Core.leg_part(s) * float(here["days"]))
		_checks.visible = false
		_go_btn.visible = false
		return
	_checks.visible = true
	_go_btn.visible = true
	_next.text = "Next: %s" % Core.region(s, next)["short"]
	_next_sub.text = "%d days. You will not be coming back this way. Hold Shift to move goods by the ten." % int(here["days"])
	var list := Core.checks(s)
	while _check_rows.size() < list.size():
		var r := K.row(8)
		var dot := K.label("", 15, K.INK, true)
		dot.custom_minimum_size.x = 18
		r.add_child(dot)
		r.add_child(K.label("", 15))
		_checks.add_child(r)
		_check_rows.append(r)
	var ready := true
	for i in _check_rows.size():
		_check_rows[i].visible = i < list.size()
		if i >= list.size():
			continue
		var k: Dictionary = list[i]
		var dot: Label = _check_rows[i].get_child(0)
		dot.text = "✓" if k["ok"] else ("✗" if k["must"] else "!")
		dot.add_theme_color_override("font_color", K.TEAL_L if k["ok"] else K.CHERRY)
		_check_rows[i].get_child(1).text = k["text"]
		ready = ready and (k["ok"] or not k["must"])
	_go_btn.text = "Set out for %s" % Core.region(s, next)["short"] if ready else "Not ready to leave"
	_go_btn.disabled = not ready
