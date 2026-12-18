extends CanvasLayer
## Retro-futurist HUD + title card. Minimal on purpose: quiet moments matter.

const LobbyUI = preload("res://scripts/lobby_ui.gd")
const CREAM := Color(0.97, 0.92, 0.78)
const CHERRY := Color(0.85, 0.12, 0.16)
const TEAL := Color(0.25, 0.8, 0.75)

var font: SystemFont
var title: Control
var panel: Control
var banner: Label
var banner_sub: Label
var readout: Label
var throttle_bar: Control
var hint: Label
var _thr := 0.0
var _boost := false
var hud_visible := true
var _banner_tween: Tween

class Title extends Control:
	var font: SystemFont
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.12, 0.16, 0.45))
		var c := Vector2(s.x * 0.5, s.y * 0.40)
		# starburst
		for k in 32:
			var a := TAU * k / 32.0 + t * 0.03
			var l := (s.y * 0.62) if k % 2 == 0 else (s.y * 0.42)
			var col := Color(0.97, 0.85, 0.5, 0.18) if k % 2 == 0 else Color(0.85, 0.12, 0.16, 0.16)
			draw_line(c + Vector2(cos(a), sin(a)) * 60.0, c + Vector2(cos(a), sin(a)) * l, col, 5.0 if k % 2 == 0 else 3.0)
		draw_arc(c, s.y * 0.30, 0, TAU, 96, Color(0.97, 0.92, 0.78, 0.5), 3.0)
		draw_arc(c, s.y * 0.33, 0, TAU, 96, Color(0.25, 0.8, 0.75, 0.4), 2.0)
		draw_string(font, Vector2(0, c.y - 40), "TOMORROW'S", HORIZONTAL_ALIGNMENT_CENTER, s.x, 64, Color(0.97, 0.92, 0.78))
		draw_string(font, Vector2(0, c.y + 50), "FUTURE", HORIZONTAL_ALIGNMENT_CENTER, s.x, 108, Color(0.9, 0.14, 0.18))
		draw_string(font, Vector2(2, c.y + 52), "FUTURE", HORIZONTAL_ALIGNMENT_CENTER, s.x, 108, Color(0.97, 0.92, 0.78, 0.35))
		draw_rect(Rect2(s.x * 0.5 - 300, c.y + 78, 600, 4), Color(0.25, 0.8, 0.75))
		draw_string(font, Vector2(0, c.y + 118), "THE LAST CREW OF STATION TOMORROW", HORIZONTAL_ALIGNMENT_CENTER, s.x, 26, Color(0.97, 0.92, 0.78, 0.9))
		var blink := 0.55 + 0.45 * sin(t * 3.0)
		draw_string(font, Vector2(0, s.y * 0.88), "PRESS  ENTER  TO  BEGIN", HORIZONTAL_ALIGNMENT_CENTER, s.x, 30, Color(0.97, 0.92, 0.78, blink))
		draw_string(font, Vector2(0, s.y * 0.93), "WASD walk   mouse look   E use   B brace   J log   H hide HUD   (F5: flight debug)", HORIZONTAL_ALIGNMENT_CENTER, s.x, 16, Color(0.97, 0.92, 0.78, 0.6))

class Gauge extends Control:
	var owner_hud
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.12, 0.15, 0.55))
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.97, 0.92, 0.78, 0.7), false, 2.0)
		var h: float = (s.y - 8.0) * owner_hud._thr
		var col: Color = Color(0.85, 0.12, 0.16) if owner_hud._boost else Color(0.25, 0.8, 0.75)
		draw_rect(Rect2(4, s.y - 4 - h, s.x - 8, h), col)
		for i in 5:
			var y := 4 + (s.y - 8.0) * i / 4.0
			draw_line(Vector2(0, y), Vector2(6, y), Color(0.97, 0.92, 0.78), 2.0)

func _ready() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Rockwell Extra Bold", "Rockwell", "Bauhaus 93", "Impact", "Arial Black"])
	font.font_weight = 800
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	readout = _label(panel, 20, CREAM)
	readout.position = Vector2(34, 560)
	readout.size = Vector2(500, 130)
	throttle_bar = Gauge.new()
	throttle_bar.owner_hud = self
	throttle_bar.position = Vector2(1200, 470)
	throttle_bar.size = Vector2(26, 200)
	panel.add_child(throttle_bar)
	var tl := _label(panel, 14, CREAM)
	tl.text = "THRUST"
	tl.position = Vector2(1180, 676)
	hint = _label(panel, 14, Color(0.97, 0.92, 0.78, 0.55))
	hint.position = Vector2(34, 20)
	hint.size = Vector2(900, 24)
	hint.text = "W/S throttle · Z full · X cut · mouse/arrows steer · Q/E roll · SHIFT cruise · hold C photo orbit · H hide HUD"
	banner = _label(panel, 46, CREAM)
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(0, 150)
	banner.size = Vector2(1280, 70)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.modulate.a = 0.0
	banner_sub = _label(panel, 22, TEAL)
	banner_sub.position = Vector2(0, 215)
	banner_sub.size = Vector2(1280, 40)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.modulate.a = 0.0
	title = Title.new()
	title.font = font
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	var lobby := LobbyUI.new()
	lobby.font = font
	title.add_child(lobby)
	panel.visible = false

func _label(parent: Control, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func show_title(on: bool) -> void:
	title.visible = on
	panel.visible = not on and hud_visible

func toggle_hud() -> void:
	hud_visible = not hud_visible
	panel.visible = hud_visible and not title.visible

func announce(text: String, sub := "") -> void:
	banner.text = text
	banner_sub.text = sub
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 1.5)
	_banner_tween.parallel().tween_property(banner_sub, "modulate:a", 1.0, 2.5)
	_banner_tween.tween_interval(4.0)
	_banner_tween.tween_property(banner, "modulate:a", 0.0, 3.0)
	_banner_tween.parallel().tween_property(banner_sub, "modulate:a", 0.0, 3.0)

func update_readout(alt: float, speed: float, throttle: float, boost: bool, body_info: String) -> void:
	_thr = throttle
	_boost = boost
	var a := ("%d m" % int(alt)) if alt < 10000.0 else ("%.1f km" % (alt / 1000.0))
	var v := ("%d m/s" % int(speed)) if speed < 2000.0 else ("%.2f km/s" % (speed / 1000.0))
	readout.text = "ALTITUDE  %s\nVELOCITY  %s%s\n%s" % [a, v, "  CRUISE" if boost else "", body_info]
	throttle_bar.queue_redraw()
