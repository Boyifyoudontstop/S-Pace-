extends CanvasLayer
## Diegetic-feeling 1950s HUD: bakelite dial dashboard, event warning plate, directive card, computer voice
## typewriter, log ticker, interaction prompt, alarm vignette.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const UI = preload("res://scripts/ui/hab_ui.gd")

class Dash extends Control:
	var items: Array = []   # {name, v, text, red_low, danger}
	var t := 0.0
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	func _draw() -> void:
		var s := size
		var f := HT.font()
		draw_rect(Rect2(0, 18, s.x, s.y - 18), Color(0.17, 0.09, 0.06))
		draw_rect(Rect2(0, 18, s.x, 4), HT.CHROME)
		draw_rect(Rect2(0, 22, s.x, 3), Color(0.5, 0.52, 0.55))
		for i in int(s.x / 40.0):
			draw_circle(Vector2(20 + i * 40, 32), 3.0, Color(0.85, 0.85, 0.8))
		var n := items.size()
		var r := minf((s.y - 52.0) * 0.5, s.x / (n + 1.0) * 0.46)
		for i in n:
			var it: Dictionary = items[i]
			var c := Vector2(s.x * (i + 1.0) / (n + 1.0), 42 + r + 4)
			var danger: bool = bool(it["danger"])
			var flash := 0.5 + 0.5 * sin(t * 8.0)
			draw_circle(c, r + 7, Color(0.1, 0.05, 0.03))
			draw_circle(c, r + 5, HT.CHROME.darkened(0.15 if not danger else 0.0 + 0.35 * (1.0 - flash)))
			if danger:
				draw_arc(c, r + 5, 0, TAU, 40, Color(1, 0.1, 0.1, flash), 4.0)
			draw_circle(c, r, HT.CREAM)
			var a0 := deg_to_rad(135.0)
			var span := deg_to_rad(270.0)
			if it["red_low"]:
				draw_arc(c, r * 0.9, a0, a0 + span * 0.2, 10, HT.CHERRY, 4.0)
			else:
				draw_arc(c, r * 0.9, a0 + span * 0.8, a0 + span, 10, HT.CHERRY, 4.0)
			for k in 21:
				var a := a0 + span * k / 20.0
				var d := Vector2(cos(a), sin(a))
				var maj := k % 5 == 0
				draw_line(c + d * r * (0.62 if maj else 0.74), c + d * r * 0.84, HT.INK, 2.0 if maj else 1.0)
			var v: float = clampf(float(it["v"]), 0.0, 1.0)
			var na := a0 + span * v
			var nd := Vector2(cos(na), sin(na))
			draw_line(c - nd * r * 0.12, c + nd * r * 0.8, HT.CHERRY, 3.0)
			draw_circle(c, r * 0.1, HT.INK)
			draw_string(f, c + Vector2(-r, r * 0.55), it["name"], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 13, HT.INK)
			draw_string(f, c + Vector2(-r, r * 0.9 + 14), it["text"], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 15, HT.CREAM)

var dash: Dash
var banner: PanelContainer
var banner_l: Label
var banner_sub: Label
var objective: Label
var obj_head: Label
var stores: Label
var voice_panel: PanelContainer
var voice_l: Label
var voice_who: Label
var ticker: Label
var prompt: Label
var toast: Label
var vignette: ColorRect
var fade: ColorRect
var cross: Control
var _vq: Array = []
var _vtext := ""
var _vshown := 0.0
var _vhold := 0.0
var _ticker_lines: Array = []
var _toast_t := 0.0
var alarm := false
var flash := 0.0
var t := 0.0
var on_voice_char: Callable = Callable()

func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	vignette = ColorRect.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform vec4 col : source_color = vec4(1.0,0.05,0.05,1.0); uniform float amt = 0.0;\nvoid fragment(){ vec2 p = UV*2.0-1.0; float v = smoothstep(0.35, 1.25, length(p*vec2(0.9,1.0))); COLOR = vec4(col.rgb, v*amt); }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	vignette.material = sm
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vignette)
	cross = Control.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.draw.connect(func():
		cross.draw_circle(Vector2.ZERO, 2.5, Color(HT.CREAM, 0.7))
		cross.draw_arc(Vector2.ZERO, 7.0, 0, TAU, 20, Color(HT.CREAM, 0.25), 1.5))
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)
	# dashboard
	dash = Dash.new()
	dash.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dash.offset_top = -142
	dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for nm in [["O2", true], ["CO2", false], ["POWER", true], ["FOOD", true], ["WATER", true], ["HULL", true], ["HEAT", true]]:
		dash.items.append({"name": nm[0], "v": 0.0, "text": "--", "red_low": nm[1], "danger": false})
	root.add_child(dash)
	# directive card
	var oc := PanelContainer.new()
	oc.add_theme_stylebox_override("panel", UI.box(Color(0.05, 0.12, 0.14, 0.85), HT.TEAL, 2, 10))
	oc.position = Vector2(18, 16)
	oc.custom_minimum_size = Vector2(380, 0)
	oc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(oc)
	var ov := VBoxContainer.new()
	oc.add_child(ov)
	obj_head = UI.label("DIRECTIVE", 13, HT.TEAL)
	ov.add_child(obj_head)
	objective = UI.label("", 17, HT.CREAM)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.custom_minimum_size = Vector2(360, 0)
	ov.add_child(objective)
	stores = UI.label("", 12, Color(HT.CREAM, 0.75))
	stores.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stores.custom_minimum_size = Vector2(360, 0)
	ov.add_child(stores)
	# event banner
	banner = PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.box(Color(0.5, 0.04, 0.07, 0.92), HT.CREAM, 3, 12))
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(0, 14)
	banner.visible = false
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	var bv := VBoxContainer.new()
	banner.add_child(bv)
	banner_l = UI.label("", 26, HT.CREAM)
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(banner_l)
	banner_sub = UI.label("", 15, HT.AMBER)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(banner_sub)
	# log ticker (top right)
	ticker = UI.label("", 13, Color(HT.CREAM, 0.8))
	ticker.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ticker.position = Vector2(-430, 18)
	ticker.size = Vector2(412, 120)
	ticker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ticker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(ticker)
	# computer voice
	voice_panel = PanelContainer.new()
	voice_panel.add_theme_stylebox_override("panel", UI.box(Color(0.02, 0.09, 0.09, 0.88), HT.TEAL, 2, 10))
	voice_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	voice_panel.position = Vector2(-380, -300)
	voice_panel.custom_minimum_size = Vector2(760, 0)
	voice_panel.visible = false
	voice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(voice_panel)
	var vv := VBoxContainer.new()
	voice_panel.add_child(vv)
	voice_who = UI.label("STATION", 13, HT.AMBER)
	vv.add_child(voice_who)
	voice_l = UI.label("", 19, Color(0.7, 1.0, 0.85))
	voice_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	voice_l.custom_minimum_size = Vector2(730, 0)
	vv.add_child(voice_l)
	# prompt and toast
	prompt = UI.label("", 22, HT.CREAM)
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.position = Vector2(-300, 40)
	prompt.size = Vector2(600, 40)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	prompt.add_theme_constant_override("shadow_offset_x", 2)
	prompt.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(prompt)
	toast = UI.label("", 20, HT.AMBER)
	toast.set_anchors_preset(Control.PRESET_CENTER)
	toast.position = Vector2(-400, 100)
	toast.size = Vector2(800, 30)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.modulate.a = 0.0
	root.add_child(toast)
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)

func say(who: String, text: String) -> void:
	_vq.append([who, text])

func ticker_add(who: String, text: String, tsec: float) -> void:
	_ticker_lines.append("%d:%02d  %s: %s" % [int(tsec) / 60, int(tsec) % 60, who, text])
	while _ticker_lines.size() > 5:
		_ticker_lines.pop_front()
	ticker.text = "\n".join(_ticker_lines)

func show_toast(text: String, good := true) -> void:
	toast.text = text
	toast.add_theme_color_override("font_color", HT.AMBER if good else Color(1.0, 0.45, 0.4))
	_toast_t = 3.0

func set_dials(s: Dictionary) -> void:
	var vals := [
		[float(s["o2"]) / maxf(1.0, float(s["o2_cap"])), "%d%%" % int(100.0 * float(s["o2"]) / maxf(1.0, float(s["o2_cap"]))), float(s["o2"]) / maxf(1.0, float(s["o2_cap"])) < 0.2],
		[float(s["co2"]) / 100.0, "%d" % int(s["co2"]), float(s["co2"]) > 50.0],
		[float(s["power"]) / maxf(1.0, float(s["power_cap"])), "%+.1f/s" % float(s["power_net"]), float(s["power"]) < 4.0],
		[float(s["food"]) / 100.0, "%d" % int(s["food"]), float(s["food"]) < 8.0],
		[float(s["water"]) / 100.0, "%d" % int(s["water"]), float(s["water"]) < 8.0],
		[float(s["hull"]) / 100.0, "%d%%" % int(s["hull"]), float(s["hull"]) < 30.0],
		[clampf((float(s["temp"]) + 40.0) / 100.0, 0.0, 1.0), "%d C" % int(s["temp"]), float(s["temp"]) < 2.0 or float(s["temp"]) > 38.0]]
	for i in vals.size():
		var it: Dictionary = dash.items[i]
		it["v"] = lerpf(float(it["v"]), float(vals[i][0]), 0.5)
		it["text"] = vals[i][1]
		it["danger"] = vals[i][2]

func set_event(info: Dictionary) -> void:
	if info.is_empty():
		banner.visible = false
		return
	banner.visible = true
	banner_l.text = info["text"]
	banner_sub.text = info.get("sub", "")
	banner.reset_size()
	banner.position.x = -banner.size.x * 0.5

func _process(delta: float) -> void:
	t += delta
	# typewriter
	if _vtext == "" and not _vq.is_empty():
		var q: Array = _vq.pop_front()
		voice_who.text = str(q[0])
		_vtext = str(q[1])
		_vshown = 0.0
		_vhold = 0.0
		voice_l.text = ""
		voice_panel.visible = true
	if _vtext != "":
		var before := int(_vshown)
		_vshown = minf(float(_vtext.length()), _vshown + delta * 42.0)
		var now := int(_vshown)
		voice_l.text = _vtext.substr(0, now)
		if now > before and on_voice_char.is_valid() and now % 3 == 0:
			on_voice_char.call()
		if now >= _vtext.length():
			_vhold += delta
			if _vhold > 4.0 + _vtext.length() * 0.025:
				_vtext = ""
				if _vq.is_empty():
					voice_panel.visible = false
	if _toast_t > 0.0:
		_toast_t -= delta
		toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	flash = maxf(0.0, flash - delta * 2.0)
	var am := flash * 0.8
	if alarm:
		am = maxf(am, 0.25 + 0.2 * sin(t * 6.0))
	(vignette.material as ShaderMaterial).set_shader_parameter("amt", am)
	if banner.visible:
		banner.modulate.a = 0.75 + 0.25 * sin(t * 7.0)
