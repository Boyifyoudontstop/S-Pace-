extends SceneTree
## Headless: the title card's Begin path (Game.begin_habitat), then the F5 debug flight path.
var game: Node
var frames := 0
var fails: Array[String] = []

func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		fails.append(msg)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		game = load("res://scripts/game.gd").new()
		root.add_child(game)
	elif frames == 5:
		game.begin_habitat()
	elif frames == 90:
		_check(game.habitat != null and game.habitat.station != null, "Begin builds the habitat")
		_check(game.cam.current == false or game.habitat.player.current, "habitat camera is current")
		game.debug_flight()
	elif frames == 150:
		_check(game.habitat == null and game.started, "F5 debug flight leaves the habitat")
		print("HARNESS_RESULT %s fails=%d" % ["FAIL" if fails.size() else "PASS", fails.size()])
		quit(1 if fails.size() else 0)
	return false
