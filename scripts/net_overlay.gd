extends Control
## Name tags over nearby remote ships; a faint marker (edge-clamped, with distance) when they are far away.

const CREAM := Color(0.97, 0.92, 0.78)
const TEAL := Color(0.25, 0.8, 0.75)
const NEAR := 600.0

var game: Node
var remote_ships: Node
var font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_d: float) -> void:
	visible = game != null and game.started and game.hud.hud_visible and not remote_ships.remotes.is_empty()
	if visible:
		queue_redraw()

func _draw() -> void:
	var cam: Camera3D = game.cam
	var s := size
	for id in remote_ships.remotes:
		var r: Dictionary = remote_ships.remotes[id]
		if not r.has_pose or not is_instance_valid(r.ship):
			continue
		var pos: Vector3 = r.ship.global_position
		var dist := cam.global_position.distance_to(pos)
		var name_: String = remote_ships.remote_name(id)
		var dist_s := ("%d m" % int(dist)) if dist < 2000.0 else ("%.1f km" % (dist / 1000.0))
		var behind := cam.is_position_behind(pos)
		var sp := cam.unproject_position(pos)
		var on_screen := not behind and sp.x > 20 and sp.x < s.x - 20 and sp.y > 20 and sp.y < s.y - 20
		if dist < NEAR and on_screen:
			var w := font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			sp.y -= 36.0
			draw_string(font, sp + Vector2(-w * 0.5 + 1, 1), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0, 0, 0, 0.6))
			draw_string(font, sp + Vector2(-w * 0.5, 0), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CREAM)
			draw_string(font, sp + Vector2(-w * 0.5, 16), dist_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(TEAL, 0.8))
			continue
		var col := Color(TEAL, 0.45)
		var c := sp
		if not on_screen:
			var dir := (sp - s * 0.5)
			if behind:
				dir = -dir
			if dir.length() < 1.0:
				dir = Vector2.UP
			dir = dir.normalized()
			var half := s * 0.5 - Vector2(40, 40)
			var sc := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			c = s * 0.5 + dir * sc
		var d := 7.0
		draw_polyline(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0), c + Vector2(0, -d)]), col, 2.0)
		var label := "%s  %s" % [name_, dist_s]
		var w2 := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var lx := clampf(c.x - w2 * 0.5, 8.0, s.x - w2 - 8.0)
		draw_string(font, Vector2(lx, c.y + 26), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(CREAM, 0.5))
