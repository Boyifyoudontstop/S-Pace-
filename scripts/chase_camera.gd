extends Camera3D
## Third-person chase camera with smoothing, ground clamp (low-angle hero shot on the pad) and speed FOV.

var ship: Node3D
var game: Node
var _up := Vector3.UP
var base_fov := 70.0
var dist_scale := 1.0

func _want() -> Vector3:
	var b := ship.global_basis
	var w := ship.global_position + b * Vector3(5.5, 4.0, 24.0 * dist_scale)
	var alt: float = game.altitude_at(w)
	if alt < 4.0:
		var deficit := 4.0 - alt
		w += game.up_at(w) * deficit + b.y * deficit * 1.7
	return w

func snap() -> void:
	_up = ship.global_basis.y
	global_position = _want()
	_aim()

func _aim() -> void:
	var ahead := lerpf(6.0, 34.0, smoothstep(20.0, 400.0, game.altitude_at(ship.global_position)))
	var tgt := ship.global_position - ship.global_basis.z * ahead
	var d := (tgt - global_position)
	if d.length() < 0.01:
		return
	var up := _up
	if absf(up.normalized().dot(d.normalized())) > 0.98:
		up = ship.global_basis.x
	look_at(tgt, up)

func _process(delta: float) -> void:
	if ship == null:
		return
	var k := 1.0 - exp(-delta * 5.0)
	global_position = global_position.lerp(_want(), k)
	_up = _up.lerp(ship.global_basis.y, 1.0 - exp(-delta * 3.0)).normalized()
	_aim()
	var spd: float = ship.velocity.length()
	var tf := base_fov + clampf(spd / 9000.0, 0.0, 1.0) * 28.0
	fov = lerpf(fov, tf, 1.0 - exp(-delta * 3.0))
