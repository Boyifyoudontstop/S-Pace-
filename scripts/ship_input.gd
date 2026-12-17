extends Node
## Input source for a ship. Produces a plain Dictionary (get_state) so the simulation never touches
## the Input singleton: a networked/remote ship can be fed the same shape from the wire.
## W/S throttle, Z full, X cut, Shift boost, mouse or arrows pitch/yaw, A/D yaw, Q/E roll.

var throttle := 0.0
var pitch := 0.0   # + nose up
var yaw := 0.0     # + turn right
var roll := 0.0    # + roll right
var boost := false
var scripted := false   # tests/capture set the fields directly
var enabled := true
var _mouse := Vector2.ZERO
var _msm := Vector2.ZERO

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += (e as InputEventMouseMotion).relative

func _process(delta: float) -> void:
	if scripted or not enabled:
		return
	var k := func(key: int) -> bool: return Input.is_physical_key_pressed(key)
	if k.call(KEY_W): throttle += delta * 0.45
	if k.call(KEY_S): throttle -= delta * 0.45
	if k.call(KEY_Z): throttle = 1.0
	if k.call(KEY_X): throttle = 0.0
	throttle = clampf(throttle, 0.0, 1.0)
	boost = k.call(KEY_SHIFT)
	var target := _mouse / maxf(delta, 0.001) * 0.0012
	_mouse = Vector2.ZERO
	_msm = _msm.lerp(target, 1.0 - exp(-delta * 18.0))
	var p := -_msm.y
	var y := _msm.x
	if k.call(KEY_UP): p += 1.0
	if k.call(KEY_DOWN): p -= 1.0
	if k.call(KEY_RIGHT) or k.call(KEY_D): y += 1.0
	if k.call(KEY_LEFT) or k.call(KEY_A): y -= 1.0
	pitch = clampf(p, -1.0, 1.0)
	yaw = clampf(y, -1.0, 1.0)
	roll = (1.0 if k.call(KEY_E) else 0.0) - (1.0 if k.call(KEY_Q) else 0.0)

func get_state() -> Dictionary:
	return {"throttle": throttle, "pitch": pitch, "yaw": yaw, "roll": roll, "boost": boost}
