extends SceneTree
## Headless EVA test: start EVA, fly to an ice chunk, mine it, fly back, dock, check resources rose.
## godot --headless --path . -s res://tests/eva_test.gd
var game: Node
var eva: Node
var phase := 0
var frames := 0
var ice0 := 0.0
var tgt: Dictionary = {}
var fails: Array[String] = []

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
	frames += 1
	if frames < 3:
		return false
	eva = game.eva
	var sim: Node = root.get_node("Sim")
	var s: Node3D = game.ship
	if frames > 4000:
		_check(false, "timeout in phase %d" % phase)
		_end()
		return false
	match phase:
		0:
			ice0 = float(sim.state()["res"].get("ice", 0.0))
			game.start_eva()
			eva.scripted = true
			eva.mine_speed = 30.0
			_check(eva.active, "EVA active")
			_check(s.get_net_state().get("e", false), "net state flags EVA")
			var best := 1.0e9
			for c in eva.field.chunks:
				if c["id"] == "ice_chunk" and c["alive"]:
					var d: float = s.global_position.distance_to(c["node"].global_position)
					if d < best:
						best = d
						tgt = c
			_check(not tgt.is_empty(), "found an ice chunk (%d m)" % int(best))
			phase = 1
		1:
			var p: Vector3 = tgt["node"].global_position
			eva.face(p)
			var d := s.global_position.distance_to(p)
			eva.cmd = {"fwd": 1.0 if d > 60.0 else 0.0, "brake": d <= 60.0, "mine": d <= 80.0}
			if not tgt["alive"]:
				_check(eva.cargo.size() > 0, "mined chunk went into cargo (%d units)" % eva.cargo.size())
				eva.cmd = {"brake": true}
				phase = 2
		2:
			var al: Vector3 = eva.airlock_global()
			eva.face(al)
			var d := s.global_position.distance_to(al)
			eva.cmd = {"fwd": 1.0 if d > 70.0 else 0.0, "brake": d <= 70.0}
			if d < 80.0 and s.velocity.length() < 15.0:
				var n: int = eva.cargo.size()
				var sum: Dictionary = eva.end_eva()
				_check(not eva.active, "docked, EVA ended")
				var ice1 := float(sim.state()["res"].get("ice", 0.0))
				print("deposited %d units: %s  ice %.1f -> %.1f" % [n, sum.get("deposit", {}), ice0, ice1])
				_check(ice1 > ice0, "ice resource increased")
				_check(not s.get_net_state().get("e", true), "net state clears EVA flag")
				game.start_eva()
				eva.scripted = true
				eva.cmd = {}
				eva.start_shower(30.0)
				frames = 3000
				phase = 3
		3:
			if frames > 3400:
				_check(eva.projectiles.size() > 0, "debris shower spawned projectiles (%d)" % eva.projectiles.size())
				_end()
	return false

func _end() -> void:
	print("HARNESS_RESULT %s fails=%d" % ["FAIL" if fails.size() else "PASS", fails.size()])
	quit(1 if fails.size() else 0)
