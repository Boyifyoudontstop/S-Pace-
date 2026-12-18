extends RefCounted
## Shared 1950s control styling for the habitat UI.
const HT = preload("res://scripts/habitat/hab_theme.gd")

static func box(bg: Color, border: Color, bw := 2, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

static func panel_style() -> StyleBoxFlat:
	return box(Color(0.05, 0.13, 0.15, 0.94), HT.CREAM, 3, 14)

static func label(text: String, size := 16, col := HT.CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HT.font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func rich(bb: String, size := 15) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_override("normal_font", HT.font())
	r.add_theme_font_override("bold_font", HT.font())
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", HT.CREAM)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = bb
	return r

static func button(text: String, cb: Callable, col := HT.TEAL, disabled := false, size := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", HT.font())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", HT.CREAM)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.6, 0.55, 0.6))
	b.add_theme_stylebox_override("normal", box(col.darkened(0.35), HT.CREAM, 2, 8))
	b.add_theme_stylebox_override("hover", box(col, Color.WHITE, 2, 8))
	b.add_theme_stylebox_override("pressed", box(col.lightened(0.2), Color.WHITE, 2, 8))
	b.add_theme_stylebox_override("disabled", box(Color(0.15, 0.2, 0.2, 0.7), Color(0.4, 0.4, 0.4), 1, 8))
	b.pressed.connect(cb)
	return b

static func nice(k: String) -> String:
	return k.replace("_", " ").capitalize()

static func bar(frac: float, col: Color, w := 160.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 14)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.5)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(bg)
	var fg := ColorRect.new()
	fg.color = col
	fg.position = Vector2(1, 1)
	fg.size = Vector2((w - 2.0) * clampf(frac, 0.0, 1.0), 12)
	c.add_child(fg)
	return c
