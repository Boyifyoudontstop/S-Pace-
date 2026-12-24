extends RefCounted
## The voyage's printed matter: cream cards, teal enamel, starbursts. Helpers for every panel the core shows.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const PAPER := Color(0.95, 0.91, 0.80)
const PAPER_D := Color(0.86, 0.81, 0.68)
const TEAL := Color(0.08, 0.33, 0.35)
const TEAL_L := Color(0.20, 0.60, 0.58)
const CHERRY := Color(0.76, 0.13, 0.15)
const AMBER := Color(1.0, 0.76, 0.38)
const INK := Color(0.10, 0.13, 0.15)
const INK_L := Color(0.36, 0.36, 0.33)

static var _body: SystemFont

static func body() -> SystemFont:
	if _body == null:
		_body = SystemFont.new()
		_body.font_names = PackedStringArray(["Rockwell", "Georgia", "serif"])
		_body.font_weight = 400
	return _body

static func box(c: Color, radius := 10, pad := 12, border := 0, border_c := TEAL) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(pad)
	b.set_border_width_all(border)
	b.border_color = border_c
	b.anti_aliasing = true
	return b

static func label(text: String, size := 16, c := INK, heavy := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HT.font() if heavy else body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func para(text: String, size: int, c: Color, width: float) -> Label:
	var l := label(text, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l

static func button(text: String, cb: Callable, size := 15, main := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", body())
	b.add_theme_font_size_override("font_size", size)
	var c := CHERRY if main else TEAL
	b.add_theme_stylebox_override("normal", box(c, 7, 7))
	b.add_theme_stylebox_override("hover", box(c.lightened(0.14), 7, 7))
	b.add_theme_stylebox_override("pressed", box(c.darkened(0.2), 7, 7))
	b.add_theme_stylebox_override("disabled", box(Color(PAPER_D, 0.8), 7, 7))
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", PAPER)
	b.add_theme_color_override("font_disabled_color", Color(INK_L, 0.7))
	b.pressed.connect(cb)
	return b

static func card(border := 3) -> PanelContainer:
	var p := PanelContainer.new()
	var b := box(PAPER, 16, 24, border, TEAL)
	b.shadow_color = Color(0, 0, 0, 0.45)
	b.shadow_size = 18
	p.add_theme_stylebox_override("panel", b)
	return p

static func column(gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v

static func row(gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## An eight-pointed atomic starburst with little balls on the long rays.
class Star extends Control:
	var c := CHERRY
	var dot := AMBER
	func _init(px := 40.0, col := CHERRY) -> void:
		custom_minimum_size = Vector2(px, px)
		size = custom_minimum_size
		c = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var o := size * 0.5
		var r := minf(o.x, o.y)
		for i in 16:
			var a := TAU * i / 16.0
			var d := Vector2.from_angle(a)
			var n := d.orthogonal()
			var l := r * (0.82 if i % 4 == 0 else (0.62 if i % 2 == 0 else 0.4))
			draw_colored_polygon(PackedVector2Array([o + d * l, o + n * r * 0.075, o - d * r * 0.05, o - n * r * 0.075]), c)
			if i % 4 == 0:
				draw_circle(o + d * r * 0.88, r * 0.09, dot, true, -1.0, true)
		draw_circle(o, r * 0.17, dot, true, -1.0, true)

## A flat bar with a rounded end, for the stores.
class Bar extends Control:
	var v := 0.0
	var c := TEAL_L
	func _init(w := 120.0, h := 12.0) -> void:
		custom_minimum_size = Vector2(w, h)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func put(value: float, col: Color) -> void:
		if absf(value - v) > 0.002 or col != c:
			v = clampf(value, 0.0, 1.0)
			c = col
			queue_redraw()
	func _draw() -> void:
		var r := size.y * 0.5
		_pill(size.x, PAPER_D.darkened(0.12), r)
		if v > 0.01:
			_pill(maxf(size.x * v, size.y), c, r)
	func _pill(w: float, col: Color, r: float) -> void:
		draw_circle(Vector2(r, r), r, col, true, -1.0, true)
		draw_circle(Vector2(w - r, r), r, col, true, -1.0, true)
		draw_rect(Rect2(r, 0, maxf(0.0, w - 2.0 * r), size.y), col)

## The line between two stops with the capsule on it; or the whole way home.
class Route extends Control:
	var names: Array = []
	var at := 0.0            ## 0 .. names.size()-1
	var ink := PAPER
	func _init(list: Array, w: float, col := PAPER) -> void:
		names = list
		ink = col
		custom_minimum_size = Vector2(w, 46)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func put(v: float) -> void:
		if absf(v - at) > 0.0005:
			at = v
			queue_redraw()
	func _draw() -> void:
		var f := Cards_font()
		var x0 := 34.0
		var w := size.x - 68.0
		var y := 14.0
		var k := maxf(1.0, names.size() - 1.0)
		draw_dashed_line(Vector2(x0, y), Vector2(x0 + w, y), Color(ink, 0.45), 2.0, 5.0, true, true)
		draw_line(Vector2(x0, y), Vector2(x0 + w * at / k, y), AMBER.darkened(0.1), 3.0, true)
		for i in names.size():
			var p := Vector2(x0 + w * i / k, y)
			draw_circle(p, 5.0, AMBER if i <= at + 0.001 else Color(ink, 0.55), true, -1.0, true)
			draw_string(f, p + Vector2(-40, 26), str(names[i]), HORIZONTAL_ALIGNMENT_CENTER, 80, 12, ink)
		var c := Vector2(x0 + w * at / k, y)
		draw_circle(c, 9.0, CHERRY, true, -1.0, true)
		draw_circle(c + Vector2(2.5, -1.5), 3.2, PAPER, true, -1.0, true)
	static func Cards_font() -> Font:
		return HT.font()
