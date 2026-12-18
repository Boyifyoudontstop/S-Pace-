extends Camera3D
## First-person walker. No physics: station.floor_at() says where you may stand.
var station: Node3D
var feet := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var enabled := false
var on_cupola := false
var shake := 0.0
var bob_t := 0.0
var zoomed := false
var base_fov := 75.0
var speed_walk := 3.1
var speed_run := 5.4
var sens := 0.0024
var moving := 0.0
var scripted_move := Vector2.ZERO   ## tests: forward/strafe input
var _vel := Vector3.ZERO

func _ready() -> void:
	fov = base_fov
	near = 0.05
	far = 150000.0

func teleport(p: Vector3, y: float, cupola: bool) -> void:
	feet = p
	yaw = y
	on_cupola = cupola
	_apply()

func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * sens * (0.4 if zoomed else 1.0)
		pitch = clampf(pitch - e.relative.y * sens * (0.4 if zoomed else 1.0), -1.45, 1.45)

func _process(delta: float) -> void:
	if enabled:
		var inp := Vector2(
			Input.get_axis(&"hab_left", &"hab_right") + scripted_move.x,
			Input.get_axis(&"hab_back", &"hab_forward") + scripted_move.y)
		if inp.length() > 1.0:
			inp = inp.normalized()
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var sp := speed_run if Input.is_key_pressed(KEY_SHIFT) else speed_walk
		var want: Vector3 = (fwd * inp.y + right * inp.x) * sp
		_vel = _vel.lerp(want, 1.0 - exp(-delta * 10.0))
		var step := _vel * delta
		if step.length() > 0.0001:
			var np := feet + step
			if not is_nan(station.floor_at(np, on_cupola)):
				feet = np
			else:
				var nx := feet + Vector3(step.x, 0, 0)
				var nz := feet + Vector3(0, 0, step.z)
				if not is_nan(station.floor_at(nx, on_cupola)):
					feet = nx
				elif not is_nan(station.floor_at(nz, on_cupola)):
					feet = nz
		moving = _vel.length() / speed_walk
		bob_t += delta * (6.0 + _vel.length()) * clampf(moving, 0.0, 1.0)
	_apply()
	shake = maxf(0.0, shake - delta * 1.5)
	fov = lerpf(fov, 22.0 if zoomed else base_fov, 1.0 - exp(-delta * 8.0))

func _apply() -> void:
	var bob := sin(bob_t) * 0.025 * clampf(moving, 0.0, 1.0)
	var sh := Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.12
	position = feet + Vector3(0, 1.65 + bob, 0) + sh
	rotation = Vector3(pitch + sh.y * 0.1, yaw, sh.x * 0.2)
