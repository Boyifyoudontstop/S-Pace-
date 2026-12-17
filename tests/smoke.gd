extends SceneTree
## Headless smoke test: build the game, hold full throttle upward, expect to leave the atmosphere
## without NaNs, trigger the floating origin, and report a result line.
## Run: godot --headless --path . -s res://tests/smoke.gd

var game: Node
var frames := 0
var fails: Array[String] = []
const FRAMES := 5400

func _initialize() -> void:
	var G = load("res://scripts/game.gd")
	game = G.new()
	game.autostart = true
	root.add_child(game)

func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		fails.append(msg)

func _process(_d: float) -> bool:
	frames = Engine.get_physics_frames()
	var inp = game.ship_input
	if frames >= 2 and not inp.scripted:
		inp.scripted = true
		inp.throttle = 1.0
	if frames >= 1800:
		inp.boost = true
	if frames >= 2400:
		inp.pitch = 0.2
	if frames >= FRAMES:
		var p: Vector3 = game.ship.global_position
		_check(not is_nan(p.x) and not is_nan(p.y) and not is_nan(p.z), "ship position finite")
		_check(game.altitude > 20000.0, "reached space (altitude %d m)" % int(game.altitude))
		_check(game.ship.velocity.length() > 500.0, "moving fast (%d m/s)" % int(game.ship.velocity.length()))
		_check(game.origin_shifts > 0, "floating origin shifted (%d)" % game.origin_shifts)
		_check(game.atmosphere < 0.01, "sky is space")
		var s: Dictionary = game.ship.get_net_state()
		_check(s.has("p") and s.has("q") and s.has("v"), "net state shape")
		print("HARNESS_RESULT %s fails=%d" % ["FAIL" if fails.size() else "PASS", fails.size()])
		quit(1 if fails.size() else 0)
	return false
