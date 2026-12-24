extends Node3D
## What the player sees of the journey itself: waking up, the computer's tape, frost and glare, the passages, arrivals, the end.
## Rules live in system.gd. Public: open_board(), tape(text, who), tape_on (a HUD part may take the tape over), skip().
const K = preload("res://scripts/voyage/core/cards.gd")
const Core = preload("res://scripts/voyage/core/system.gd")
const Passage = preload("res://scripts/voyage/core/passage.gd")
const Saves = preload("res://scripts/voyage/core/saves.gd")
const Sky_ = preload("res://scripts/voyage/core/passage_sky.gd")
const Board = preload("res://scripts/voyage/core/board.gd")

const MOOD := "
shader_type canvas_item;
uniform float cold = 0.0; uniform float hot = 0.0; uniform float dark = 0.0; uniform float dose = 0.0; uniform float t = 0.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 a = UV * vec2(1.78, 1.0);
	vec2 e = min(UV, 1.0 - UV) * vec2(1.78, 1.0);
	float edge = min(e.x, e.y) + 0.10 * length(max(vec2(0.25) - e, 0.0)) * -1.0;
	float fern = n(a * 9.0) * 0.5 + abs(n(a * 26.0 + n(a * 7.0) * 4.0) - 0.5) * 0.9 + n(a * 90.0) * 0.2;
	float frost = smoothstep(cold * 0.30, 0.0, edge + (fern - 0.5) * 0.16 * min(cold * 3.0, 1.0)) * cold;
	vec4 c = vec4(mix(vec3(0.62, 0.78, 0.90), vec3(0.95), fern), frost * (0.45 + 0.5 * fern));
	float v = length((UV - 0.5) * vec2(1.25, 1.0));
	float haze = smoothstep(0.35, 0.95, v + 0.04 * n(vec2(a.x * 5.0, a.y * 5.0 - t * 0.35))) * hot * 0.6;
	c = mix(c, vec4(1.0, 0.55, 0.18, 1.0), haze * (1.0 - c.a));
	float dim = dark * (0.35 + 0.6 * smoothstep(0.15, 0.8, v));
	c = mix(c, vec4(0.0, 0.0, 0.01, 1.0), dim);
	vec2 g = floor(FRAGCOORD.xy / 2.0);
	uvec2 u = uvec2(g) + uint(t * 14.0) * uvec2(7919u, 104729u);
	uint k = u.x * 1597334677u ^ u.y * 3812015801u;
	k = (k ^ (k >> 15u)) * 2654435769u;
	float fleck = step(1.0 - dose * 0.0016, float((k ^ (k >> 13u)) & 0xffffu) / 65536.0);
	COLOR = mix(c, vec4(1.0), fleck * 0.8);
}"
## Darkness with one lamp in it. `open` widens the lamplight until the room is simply there.
const LAMP := "
shader_type canvas_item;
uniform float open = 0.0; uniform float glow = 0.0; uniform float shut = 1.0; uniform vec2 at = vec2(0.5, 0.40);
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 q = (UV - at) * vec2(1.78, 1.0);
	float r = length(q);
	float hole = open * smoothstep(open * 1.9 + 0.001, open * 0.5, r);
	hole = max(hole, smoothstep(0.75, 1.0, open));
	float halo = glow * (0.55 * exp(-r * 6.0) + 0.16 * exp(-r * 2.3));
	float bulb = glow * smoothstep(0.034, 0.022, length(q * vec2(1.0, 0.86)));
	float cap = smoothstep(0.003, 0.0, max(abs(q.x) - 0.017, abs(q.y + 0.042) - 0.014)) * glow;
	float wire = smoothstep(0.0022, 0.0008, abs(q.x)) * step(q.y, -0.05) * glow * 0.5;
	vec3 c = vec3(1.0, 0.66, 0.28) * halo + vec3(1.0, 0.90, 0.66) * bulb;
	c = mix(c, vec3(0.30, 0.17, 0.10), max(cap, wire));
	c += (h(FRAGCOORD.xy) - 0.5) / 255.0 * 2.0;
	float keep = 1.0 - smoothstep(0.35, 0.8, open);
	COLOR = vec4(c * keep, shut * max(1.0 - hole, max(bulb, max(cap, wire)) * keep));
}"
const WAKE := [
	"Oh. You are awake. Good. I had begun talking to the kettle.",
	"One moment. My valves are warming. One. Two. Three. Four is sulking.",
	"You are off Neptune. I have checked it twice, and I am sorry.",
	"Earth is inward. It is that bright star's third pebble. We have a small engine and a good deal of time.",
	"First things first. It is cold, and I believe I left something open.",
]

var world: Node3D
var tape_on := true
var sky: Node3D
var _cam: Camera3D                 ## only for pages that need no player: front page, ending, or a world with no player in it
var _ui: CanvasLayer
var _mood: ShaderMaterial
var _lamp: ShaderMaterial
var _lamp_rect: ColorRect
var _tape: PanelContainer
var _tape_who: Label
var _tape_text: Label
var _queue: Array = []
var _tape_t := 0.0
var _leg_box: Control
var _leg_route: K.Route
var _leg_day: Label
var _leg_hint: Label
var _choice: Control
var _choice_id := ""
var _choice_btns: Array = []
var _title: Control
var _title_big: Label
var _title_small: Label
var _title_sun: Label
var _title_t := -1.0
var _board: Control
var _page: Control                 ## front page or ending
var _page_kind := ""
var _pages: Array = []
var _page_i := 0
var _page_t := 0.0
var _seq := ""                     ## "wake", "rescue" or ""
var _seq_t := 0.0
var _seq_i := -1
var _wake_line: Label
var _leg_key := ""
var _aboard := true
var _smooth := {"cold": 0.0, "hot": 0.0, "dark": 0.0, "dose": 0.0}
var _clock := 0.0

func setup(w: Node3D) -> void:
	world = w
	sky = Sky_.new()
	add_child(sky)
	_cam = Camera3D.new()
	_cam.far = 4000.0
	_cam.fov = 62.0
	add_child(_cam)
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	_mood = _rect(MOOD)
	_build_leg()
	_build_title()
	_build_tape()
	_lamp = _rect(LAMP)
	_lamp_rect = _ui.get_child(_ui.get_child_count() - 1)
	_lamp_rect.visible = false
	_wake_line = K.label("", 24, K.PAPER)
	_wake_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wake_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anchor(_wake_line, 0.2, 0.70, 0.8, 0.86)
	_wake_line.visible = false
	_ui.add_child(_wake_line)
	Voyage.event.connect(_on_event)
	Voyage.state_loaded.connect(_on_state)
	world.said.connect(func(t: String) -> void: tape(t, ""))
	if Voyage.get_meta("front_page", false):
		Voyage.set_meta("front_page", false)
		_front_page.call_deferred()
	else:
		_on_state.call_deferred()

func _rect(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	var r := ColorRect.new()
	r.material = m
	_ui.add_child(K.full(r))
	return m

func _anchor(c: Control, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = l
	c.anchor_top = t
	c.anchor_right = r
	c.anchor_bottom = b
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0

func load_region(_def: Dictionary, _seed: int) -> void:
	_leg_key = ""

func _core() -> Dictionary:
	return Voyage.s["sys"].get("core", {}) if not Voyage.s.is_empty() else {}

## A new or loaded state: decide what is on screen.
func _on_state() -> void:
	_queue.clear()
	_close_choice()
	_leg_key = ""
	_title_t = -1.0
	_title.visible = false
	if _page_kind == "end":
		_close_page()
	var c := _core()
	if c.is_empty() or _page_kind == "front":
		return
	if c["ended"]:
		_begin_ending()
	elif not c["awake"]:
		_begin_wake()
	else:
		_end_sequence()

func _on_event(e: Dictionary) -> void:
	match str(e["type"]):
		"log":
			if _seq != "wake":
				tape(str(e["text"]), str(e.get("who", "")))
		"arrived": _arrival(str(e["region"]))
		"ending": _begin_ending.call_deferred()
		"rescue":
			if str(e["who"]) == Voyage.me:
				_begin_rescue()
		"departed":
			_board_everyone()

# ---- the computer's tape ----
func _build_tape() -> void:
	_tape = PanelContainer.new()
	var b := K.box(Color(0.05, 0.16, 0.18, 0.92), 22, 14, 2, Color(0.82, 0.62, 0.28))
	b.content_margin_left = 22
	b.content_margin_right = 24
	_tape.add_theme_stylebox_override("panel", b)
	_tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tape.anchor_left = 0.5
	_tape.anchor_right = 0.5
	_tape.anchor_top = 1.0
	_tape.anchor_bottom = 1.0
	_tape.offset_bottom = -28
	_tape.offset_top = -28
	_tape.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tape.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var r := K.row(14)
	_tape.add_child(r)
	_tape_who = K.label("", 13, K.AMBER, true)
	_tape_who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(_tape_who)
	_tape_text = K.para("", 18, K.PAPER, 100)
	r.add_child(_tape_text)
	_tape.visible = false
	_ui.add_child(_tape)

func tape(text: String, who := "COMPUTER") -> void:
	if not tape_on or text == "":
		return
	if _queue.size() < 6 and (_queue.is_empty() or _queue.back()[0] != text):
		_queue.append([text, who])

func _run_tape(delta: float) -> void:
	if _tape.visible:
		_tape_t += delta
		var n := _tape_text.text.length()
		_tape_text.visible_characters = mini(n, int(_tape_t * 48.0))
		var hold := 2.6 + n * 0.055
		_tape.modulate.a = clampf(minf(_tape_t * 5.0, (hold - _tape_t) * 3.0), 0.0, 1.0)
		if _tape_t >= hold or (_queue.size() > 2 and _tape_t > hold * 0.6):
			_tape.visible = false
			_queue.pop_front()
	elif not _queue.is_empty() and _page == null and _seq == "":
		_tape_text.text = _queue[0][0]
		var w := K.body().get_string_size(_queue[0][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 8.0
		_tape_text.custom_minimum_size.x = minf(w, 620.0)
		_tape_who.text = _queue[0][1]
		_tape_who.visible = _tape_who.text != ""
		_tape_text.visible_characters = 0
		var half := _tape.get_combined_minimum_size().x * 0.5
		_tape.offset_left = -half
		_tape.offset_right = half
		_tape.offset_top = _tape.offset_bottom
		_tape_t = 0.0
		_tape.modulate.a = 0.0
		_tape.visible = true

# ---- passages ----
func _build_leg() -> void:
	_leg_box = VBoxContainer.new()
	_leg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_leg_box, 0.25, 0.035, 0.75, 0.2)
	_leg_box.visible = false
	_ui.add_child(_leg_box)

func _open_leg(l: Dictionary) -> void:
	_leg_key = "%s>%s" % [l["from"], l["to"]]
	for ch in _leg_box.get_children():
		ch.queue_free()
	_leg_route = K.Route.new([Core.region(Voyage.s, str(l["from"]))["short"], Core.region(Voyage.s, str(l["to"]))["short"]], 600)
	_leg_box.add_child(_leg_route)
	_leg_day = K.label("", 20, K.AMBER, true)
	_leg_day.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leg_box.add_child(_leg_day)
	_leg_hint = K.label("", 14, Color(K.PAPER, 0.75))
	_leg_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leg_box.add_child(_leg_hint)
	var cam := get_viewport().get_camera_3d()
	sky.face(cam.global_basis if cam != null else Basis.IDENTITY)

func _run_leg() -> void:
	var l: Dictionary = Voyage.s["leg"]
	if l.is_empty() or _page != null:
		_leg_box.visible = false
		_close_choice()
		if _page == null:
			sky.visible = false
		return
	if _leg_key != "%s>%s" % [l["from"], l["to"]]:
		_open_leg(l)
	var p := Core.leg_part(Voyage.s)
	world.sun = Core.sun_now(Voyage.s)
	sky.show_leg(str(l["from"]), str(l["to"]), p, world.sun)
	_leg_box.visible = true
	_leg_route.put(p)
	_leg_day.text = "Day %d of %d" % [mini(int(p * float(l["days"])) + 1, int(l["days"])), int(l["days"])]
	if p >= 1.0:
		_leg_day.text = "%s, dead ahead" % Core.region(Voyage.s, str(l["to"]))["short"]
		_leg_hint.text = "Enter: light the engine and slow down"
	elif str(l["pending"]) != "":
		_leg_hint.text = ""
	else:
		_leg_hint.text = "Asleep. Enter: get up" if l["asleep"] else "Enter: turn in, and let the days go by"
	if str(l["pending"]) != _choice_id:
		_close_choice()
		if str(l["pending"]) != "":
			_open_choice(str(l["pending"]))

func _open_choice(id: String) -> void:
	_choice_id = id
	var e: Dictionary = Passage.EVENTS[id]
	_choice = CenterContainer.new()
	_ui.add_child(K.full(_choice))
	_ui.move_child(_choice, _tape.get_index())
	var card := K.card()
	_choice.add_child(card)
	var v := K.column(12)
	card.add_child(v)
	var head := K.row(12)
	v.add_child(head)
	head.add_child(K.Star.new(38))
	head.add_child(K.label(e["title"], 26, K.TEAL, true))
	v.add_child(K.para(e["text"], 18, K.INK, 540))
	_choice_btns = []
	for i in e["choices"].size():
		var ch: Dictionary = e["choices"][i]
		var b := K.button("%d.  %s" % [i + 1, ch["label"]], _pick.bind(i), 17)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var r := K.row(12)
		b.custom_minimum_size.x = 330
		b.disabled = not Passage.affordable(Voyage.s, ch)
		r.add_child(b)
		r.add_child(K.label(_price(ch), 14, K.INK_L))
		v.add_child(r)
		_choice_btns.append(b)
	v.add_child(K.label("Press the number, or click. The days will wait.", 13, K.INK_L))
	_choice.modulate.a = 0.0
	create_tween().tween_property(_choice, "modulate:a", 1.0, 0.35)

## What the crew is told before choosing: prices exactly, gambles as gambles.
func _price(ch: Dictionary) -> String:
	var parts: Array = []
	for id in ch.get("cost", {}):
		parts.append("%d %s" % [int(ch["cost"][id]), id])
	for id in ch.get("lose", {}):
		parts.append("about %d %s" % [int(ch["lose"][id]), id])
	var t := "" if parts.is_empty() else "costs " + ", ".join(parts)
	for id in ch.get("gain", {}):
		t += ("; " if t != "" else "") + "gives %d %s" % [int(ch["gain"][id]), id]
	if float(ch.get("dose", 0.0)) > 0.0:
		t += "; %s dose" % ("a large" if float(ch["dose"]) > 10.0 else "a small")
	if ch.has("maybe"):
		t += ("; " if t != "" else "") + "it might not go well"
	return t if t != "" else "costs nothing"

func _pick(i: int) -> void:
	var r: Dictionary = Voyage.request("core.choose", {"choice": i}, Voyage.me)
	if r["ok"]:
		_close_choice()
	elif str(r.get("msg", "")) != "":
		tape(str(r["msg"]))

func _close_choice() -> void:
	_choice_id = ""
	_choice_btns = []
	if _choice != null:
		_choice.queue_free()
		_choice = null

# ---- arrival card ----
func _build_title() -> void:
	_title = VBoxContainer.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_constant_override("separation", 6)
	_anchor(_title, 0.1, 0.20, 0.9, 0.6)
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(K.Star.new(64))
	_title.add_child(c)
	_title_big = K.label("", 56, K.PAPER, true)
	_title_small = K.label("", 21, K.AMBER)
	_title_sun = K.label("", 15, Color(K.PAPER, 0.8))
	for l in [_title_big, _title_small, _title_sun]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("shadow_offset_y", 2)
		_title.add_child(l)
	_title.visible = false
	_ui.add_child(_title)

func _arrival(id: String) -> void:
	if id == "earth":
		return
	var d := Core.region(Voyage.s, id)
	_title_big.text = d["name"]
	_title_small.text = d["line"]
	_title_sun.text = "Day %d.   Sunlight %s of what it is at home." % [int(float(_core()["days"])), _share(float(d["sun"]))]
	_title_t = 0.0
	_board_everyone()

static func _share(sun: float) -> String:
	return "a fiftieth" if sun < 0.03 else ("a twentieth" if sun < 0.08 else ("an eighth" if sun < 0.2 else ("a third" if sun < 0.4 else ("half" if sun < 0.7 else "four fifths"))))

func _run_title(delta: float) -> void:
	if _title_t < 0.0 or _page != null:
		_title.visible = false
		return
	_title_t += delta
	_title.visible = true
	_title.modulate.a = clampf(minf(_title_t * 0.8, 7.5 - _title_t), 0.0, 1.0)
	if _title_t > 7.5:
		_title_t = -1.0

## Legs and arrivals begin inside the capsule, whoever was where.
func _board_everyone() -> void:
	if world.player != null and world.capsule != null and world.player.get("aboard") == false and world.capsule.has_method("board"):
		world.capsule.board(world.player)

# ---- waking, and being reeled in ----
func _begin_wake() -> void:
	_seq = "wake"
	_seq_t = 0.0
	_seq_i = -1
	_lamp_rect.visible = true
	_lamp.set_shader_parameter("shut", 1.0)
	_lamp.set_shader_parameter("open", 0.0)
	_lamp.set_shader_parameter("glow", 0.0)
	_wake_line.text = ""
	_wake_line.visible = true

func _begin_rescue() -> void:
	_seq = "rescue"
	_seq_t = 0.0
	_close_board()
	_lamp_rect.visible = true
	_wake_line.visible = false
	_board_everyone()

func _end_sequence() -> void:
	_seq = ""
	_lamp_rect.visible = false
	_wake_line.visible = false

func skip() -> void:
	if _seq == "wake" and _seq_t < 100.0:
		_seq_t = 100.0

func _run_sequence(delta: float) -> void:
	if _seq == "":
		return
	_seq_t += delta
	if _seq == "rescue":
		_lamp.set_shader_parameter("glow", smoothstep(1.5, 3.0, _seq_t))
		_lamp.set_shader_parameter("shut", smoothstep(0.0, 0.5, _seq_t))
		_lamp.set_shader_parameter("open", smoothstep(4.0, 7.0, _seq_t))
		if _seq_t > 7.0:
			_end_sequence()
		return
	var t := _seq_t
	# the lamp catches at the third try
	var g := 0.0
	if t > 2.0:
		g = 1.0
		if t < 3.6:
			g = 0.7 if fposmod(t * 3.1, 1.0) < 0.22 or fposmod(t * 1.7, 1.0) < 0.1 else 0.03
	g *= 0.96 + 0.04 * sin(t * 13.0) * sin(t * 5.3)
	_lamp.set_shader_parameter("glow", g)
	var at := 4.6
	var line := -1
	var into := 0.0
	for i in WAKE.size():
		var len_: float = 1.9 + WAKE[i].length() * 0.052
		if t >= at and t < at + len_:
			line = i
			into = t - at
		at += len_
	if t >= 100.0:
		at = 100.0
		line = -1
	if line >= 0:
		if line != _seq_i:
			_seq_i = line
			_wake_line.text = WAKE[line]
		_wake_line.visible_characters = int(into * 40.0)
		_wake_line.modulate.a = 1.0
	else:
		_wake_line.modulate.a = maxf(0.0, _wake_line.modulate.a - delta * 2.0)
	if t >= at:
		_lamp.set_shader_parameter("open", smoothstep(0.0, 3.2, t - at))
		if not _core().get("awake", true):
			Voyage.request("core.wake", {}, Voyage.me)
		if t > at + 3.2:
			_end_sequence()
			tape("Tab opens the stores board. The radiator is on it, and so is the hand crank.")

# ---- front page and ending ----
func _page_base(kind: String) -> void:
	_close_page()
	_close_board()
	_end_sequence()
	_queue.clear()
	_tape.visible = false
	_page_kind = kind
	_page = Control.new()
	_ui.add_child(K.full(_page))
	_cam.global_position = Vector3(0, -50000, 0)
	_cam.global_basis = Basis.IDENTITY
	_cam.current = true
	sky.face(Basis.IDENTITY)
	_mouse(true)

func _close_page() -> void:
	if _page != null:
		_page.queue_free()
		_page = null
		_page_kind = ""
		_cam.clear_current()
		sky.visible = false
		_mouse(false)

func _front_page() -> void:
	_page_base("front")
	var card := K.card()
	card.anchor_left = 0.08
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_page.add_child(card)
	var v := K.column(12)
	v.custom_minimum_size.x = 380
	card.add_child(v)
	var head := K.row(12)
	v.add_child(head)
	head.add_child(K.Star.new(52))
	head.add_child(K.label("The Voyage Home", 32, K.TEAL, true))
	v.add_child(K.para("The log was left open at these pages.", 16, K.INK_L, 380))
	for slot in Saves.SLOTS:
		var i := Saves.info(slot)
		if i.has("sum"):
			var what := "%s,  day %d" % [i["place"], int(i["day"])] if not i.get("ended", false) else "Home,  day %d" % int(i["day"])
			v.add_child(K.button(("Carry on:  " if slot == "auto" else "Page %s:  " % slot.right(1)) + what, _carry_on.bind(slot), 17, slot == "auto"))
	v.add_child(K.button("Wake up again, from the beginning", _start_over, 17))
	v.add_child(K.para("A new voyage writes over the Carry on page. The numbered pages are kept.", 13, K.INK_L, 380))

func _carry_on(slot: String) -> void:
	_close_page()
	if not Saves.read(slot, Voyage):
		tape("That page of the log cannot be read.")
		_front_page()

func _start_over() -> void:
	_close_page()
	Voyage.new_game()

func _begin_ending() -> void:
	if _page_kind == "end" or not _core().get("ended", false):
		return
	_page_base("end")
	_pages = _ending_pages(_core()["ending"])
	_page_i = -1
	for y in [0.0, 0.9]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		_anchor(bar, 0, y, 1, y + 0.1)
		_page.add_child(bar)
	var text := VBoxContainer.new()
	text.name = "Text"
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 10)
	_anchor(text, 0.07, 0.12, 0.45, 0.88)
	_page.add_child(text)
	var hint := K.label("Enter", 14, Color(K.PAPER, 0.6))
	hint.name = "Hint"
	_anchor(hint, 0.93, 0.93, 0.99, 0.98)
	_page.add_child(hint)
	_turn_page()

static func _count(n: int, one: String, many: String) -> String:
	var words := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
	return "%s %s" % [words[n] if n < words.size() else str(n), one if n == 1 else many]

static func _cap(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)

## [[heading, line, line...], ...] made from what this crew really did.
static func _ending_pages(e: Dictionary) -> Array:
	var out: Array = [["Earth", "Day %d." % int(e["days"]), "It is the blue one. I kept its place in the chart with a bit of string."]]
	var a: Array = ["You woke in the cold", "It was dark, and there was one lamp.",
		"Since then we have made %s." % _count(int(e["stops"]), "stop", "stops"),
		"You wrote down %s about how it all works." % _count(int(e["seen"]), "thing", "things")]
	if int(e["crew"]) > 1:
		a.append("%s of you, in the end, on one supply of air." % _cap(_count(int(e["crew"]), "", "").strip_edges()))
	out.append(a)
	if not e["built"].is_empty():
		out.append(["You built"] + _some(e["built"], 6))
	if not e["learned"].is_empty():
		out.append(["You worked out"] + _some(e["learned"], 6))
	if not e["met"].is_empty():
		out.append(["You met"] + _some(e["met"], 6))
	if not e["passage"].is_empty():
		out.append(["On the long days"] + _some(e["passage"], 6))
	var c: Array = ["Behind us"]
	c.append("%s kilos of useful things, left where somebody will find them." % int(e["left"]) if int(e["left"]) > 0 else "Not one thing left lying about. I am proud of that.")
	var n := int(e["rescues"])
	c.append("You never once needed the line. I had it ready the whole way." if n == 0 else "I reeled you in %s. I did not mind." % ("once" if n == 1 else ("twice" if n == 2 else _count(n, "time", "times"))))
	out.append(c)
	out.append(["That is the end of my list", "It is a fine evening down there. Light winds.", "You go first. I will see to the lamp."])
	return out

static func _some(list: Array, n: int) -> Array:
	var out: Array = []
	for x in list.slice(0, n):
		out.append(_cap(str(x)))
	if list.size() > n:
		out.append("And %d more." % (list.size() - n))
	return out

func _turn_page() -> void:
	_page_i += 1
	if _page_i >= _pages.size():
		_finish()
		return
	_page_t = 0.0
	var text: VBoxContainer = _page.get_node("Text")
	for ch in text.get_children():
		text.remove_child(ch)
		ch.queue_free()
	var p: Array = _pages[_page_i]
	for i in p.size():
		var l := K.label(str(p[i]), 46 if i == 0 else 22, K.PAPER if i > 0 else K.AMBER, i == 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.modulate.a = 0.0
		text.add_child(l)

func _finish() -> void:
	Voyage.running = false
	Voyage.s = {}
	_mouse(true)
	get_tree().change_scene_to_file("res://main.tscn")

func _run_page(delta: float) -> void:
	if _page == null:
		return
	_page_t += delta
	if _page_kind == "front":
		var id := str(Voyage.s["region"]) if not Voyage.s.is_empty() else "triton"
		sky.show_world(id, -22.0, -2.0, 20.0, Core.sun_now(Voyage.s) if not Voyage.s.is_empty() else 0.02)
		return
	sky.show_world("earth", -21.0 - 1.5 * sin(_clock * 0.03), -4.0, 24.0 + minf(_clock * 0.02, 3.0), 1.0, Vector3(-0.8, 0.3, 0.12))
	var i := 0
	for l in _page.get_node("Text").get_children():
		l.modulate.a = clampf((_page_t - 0.3 - i * 0.9) * 1.2, 0.0, 1.0)
		i += 1
	_page.get_node("Hint").modulate.a = clampf(_page_t - 1.0 - i * 0.9, 0.0, 1.0)

# ---- the stores board ----
func open_board() -> void:
	if _board != null or _page != null or _seq != "" or Voyage.s.is_empty():
		return
	_board = Board.new()
	_board.closed.connect(_close_board)
	_ui.add_child(_board)
	_ui.move_child(_board, _tape.get_index())
	world.menu_open = true
	_mouse(true)

func _close_board() -> void:
	if _board != null:
		_board.queue_free()
		_board = null
		world.menu_open = false
		_mouse(false)

func _mouse(free_: bool) -> void:
	if DisplayServer.get_name() != "headless" and (free_ or world.player != null):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free_ else Input.MOUSE_MODE_CAPTURED

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and _page_kind == "end":
		_next_page()
	if not e is InputEventKey or not e.pressed or e.echo:
		return
	var key: int = e.physical_keycode
	var used := true
	if _seq == "wake":
		skip()
	elif _page_kind == "end" and key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_next_page()
	elif _page != null:
		used = false
	elif key == KEY_TAB:
		if _board != null:
			_close_board()
		else:
			open_board()
	elif key == KEY_ESCAPE and _board != null:
		_close_board()
	elif _choice != null and key >= KEY_1 and key <= KEY_9 and key - KEY_1 < _choice_btns.size():
		_pick(key - KEY_1)
	elif key in [KEY_ENTER, KEY_KP_ENTER] and not Voyage.s.is_empty() and not Voyage.s["leg"].is_empty() and _choice == null:
		if Core.leg_part(Voyage.s) >= 1.0:
			Voyage.request("core.arrive", {}, Voyage.me)
		else:
			Voyage.request("core.sleep", {"on": not Voyage.s["leg"]["asleep"]}, Voyage.me)
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()

## The first press finishes the lines, the next turns the page.
func _next_page() -> void:
	var need: float = 0.3 + _pages[_page_i].size() * 0.9
	if _page_t < need:
		_page_t = need + 1.0
	else:
		_turn_page()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and Voyage.autosave and Voyage.running:
		Voyage.save_now()

# ---- every frame ----
func update(delta: float) -> void:
	if Voyage.s.is_empty() or not Voyage.s["sys"].has("core"):
		return
	_clock += delta
	_run_mood(delta)
	_run_leg()
	_run_title(delta)
	_run_sequence(delta)
	_run_page(delta)
	_run_tape(delta)
	_tell_aboard()
	var cam := get_viewport().get_camera_3d()
	if cam == null and world.player == null:   # a world without a player still wants an eye
		_cam.current = true
		cam = _cam
	if sky.visible:
		sky.follow(cam, delta)

func _tell_aboard() -> void:
	if world.player == null or world.in_passage:
		return
	var a: bool = world.player.get("aboard") != false
	if a != _aboard:
		_aboard = a
		Voyage.request("core.aboard", {"aboard": a}, Voyage.me)

func _run_mood(delta: float) -> void:
	var c := _core()
	var t := float(c["temp"])
	var n := float(Core.heads(Voyage.s))
	var want := {"cold": clampf((12.0 - t) / 24.0, 0.0, 1.0), "hot": clampf((t - 28.0) / 16.0, 0.0, 1.0),
		"dark": 0.55 if Core.amount(Voyage.s, "charge") <= 0.01 * n else 0.0, "dose": clampf((float(c["dose"]) - 15.0) / 60.0, 0.0, 1.0)}
	if _page != null or c["ended"]:
		want = {"cold": 0.0, "hot": 0.0, "dark": 0.0, "dose": 0.0}
	for k in want:
		_smooth[k] = lerpf(_smooth[k], want[k], 1.0 - exp(-delta * 1.2))
		_mood.set_shader_parameter(k, _smooth[k])
		world.mood[k] = _smooth[k]
	_mood.set_shader_parameter("t", _clock)
