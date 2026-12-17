extends Camera3D
## Cinematic chase camera. Offset three-quarter view with gentle lag, a pad-hugging hero shot for the
## first few hundred metres, speed FOV, and a slow orbiting "photo" drift when idle or while C is held.

const SpaceportScript = preload("res://scripts/spaceport.gd")

var ship: Node3D
var game: Node
var base_fov := 66.0
var dist_scale := 1.0
var force_orbit := false          # tests/capture
var orbit_angle := 0.6            # radians around the ship
var orbit_elev := 0.18
var orbit_dist := 44.0
var idle_t := 0.0
var photo := 0.0                  # 0 = chase, 1 = orbit (blended)
var _up := Vector3.UP
var _look := Vector3.ZERO
var _pos := Vector3.ZERO

const IDLE_SECONDS := 6.0

func _planet_up() -> Vector3:
	return game.up_at(ship.global_position)

func _frame_up(alt: float) -> Vector3:
	# near the ground the world is the reference (no roll); in space follow the ship's own up
	var w := smoothstep(3000.0, 14000.0, alt)
	return _planet_up().lerp(ship.global_basis.y, w).normalized()

func _hero_point(alt: float) -> Vector3:
	# a point beside the rocket, low and wide, anchored near the pad; slides up with the ship
	var up := _planet_up()
	var cd2 := SpaceportScript.cam_dir()
	var h := Vector3(cd2.x, 0, cd2.y)
	var base: Vector3 = game.planet_center() + up * (game.PLANET_R + 5.0 + alt * 0.3)
	# keep the horizontal azimuth fixed in planet-local terms (pad frame == world frame at the pad)
	var hz := (h - up * h.dot(up)).normalized()
	var ship_ground: Vector3 = ship.global_position - up * (alt + ship.CLEARANCE)
	var _b := ship_ground
	return _b + up * (3.2 + alt * 0.3) + hz * (31.0 + alt * 0.12) * dist_scale

func _chase_point(alt: float) -> Vector3:
	var b := ship.global_basis
	var w := ship.global_position + b * Vector3(8.0, 4.2, 26.0 * dist_scale)
	var a: float = game.altitude_at(w)
	if a < 4.0:
		w += game.up_at(w) * (4.0 - a)
	return w

func _orbit_point() -> Vector3:
	var up := _frame_up(game.altitude)
	var ref := ship.global_basis.x
	ref = (ref - up * ref.dot(up)).normalized()
	var side := up.cross(ref)
	var dir := (ref * cos(orbit_angle) + side * sin(orbit_angle)) * cos(orbit_elev) + up * sin(orbit_elev)
	var p := ship.global_position + dir * orbit_dist * dist_scale
	var a: float = game.altitude_at(p)
	if a < 3.0:
		p += game.up_at(p) * (3.0 - a)
	return p

func _targets() -> Array:
	var alt: float = game.altitude
	var g := 1.0 - smoothstep(120.0, 700.0, alt)       # hero shot weight
	if game.ship.on_ground and alt < 60.0:
		g = 1.0
	var c := _chase_point(alt)
	var pos := c
	var look := ship.global_position - ship.global_basis.z * lerpf(6.0, 34.0, smoothstep(20.0, 400.0, alt))
	if g > 0.0:
		var hp := _hero_point(alt)
		pos = c.lerp(hp, g)
		look = look.lerp(ship.global_position + _planet_up() * 5.5, g)
	if photo > 0.001:
		var op := _orbit_point()
		pos = pos.lerp(op, photo)
		look = look.lerp(ship.global_position, photo)
	return [pos, look]

func snap() -> void:
	_up = _frame_up(game.altitude)
	var t := _targets()
	_pos = t[0]
	_look = t[1]
	_apply()

func _apply() -> void:
	global_position = _pos
	var d := _look - _pos
	if d.length() < 0.01:
		return
	var up := _up
	if absf(up.dot(d.normalized())) > 0.98:
		up = ship.global_basis.x
	look_at(_look, up)

func _process(delta: float) -> void:
	if ship == null:
		return
	var alt: float = game.altitude
	# idle detection -> photo drift
	var active: bool = ship.throttle > 0.02 or absf(game.ship_input.pitch) + absf(game.ship_input.yaw) + absf(game.ship_input.roll) > 0.05
	if active:
		idle_t = 0.0
	else:
		idle_t += delta
	var want_photo: bool = force_orbit or (Input.is_physical_key_pressed(KEY_C)) or (game.started and idle_t > IDLE_SECONDS)
	photo = move_toward(photo, 1.0 if want_photo else 0.0, delta * 0.35)
	if game.hud and not game.hud.title.visible:
		game.hud.panel.visible = game.hud.hud_visible and photo < 0.5
	if photo > 0.0:
		orbit_angle += delta * 0.09 * photo
		orbit_elev = 0.2 + 0.14 * sin(orbit_angle * 0.7)
	var t := _targets()
	var lag := 1.0 - exp(-delta * lerpf(3.2, 1.6, photo))
	_pos = _pos.lerp(t[0], lag)
	_look = _look.lerp(t[1], 1.0 - exp(-delta * 5.0))
	_up = _up.lerp(_frame_up(alt), 1.0 - exp(-delta * 3.0)).normalized()
	_apply()
	var spd: float = ship.velocity.length()
	var tf := base_fov + clampf(spd / 9000.0, 0.0, 1.0) * 26.0
	fov = lerpf(fov, tf, 1.0 - exp(-delta * 3.0))
