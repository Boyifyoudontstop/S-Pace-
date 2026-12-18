extends SceneTree
## Headless integration: Begin -> station airlock (E) -> EVA -> mine one chunk -> dock (G) -> back inside, resources up.
## godot --headless --path . -s res://tests/eva_integration_test.gd   (SPACE_NO_STEAM=1)
var game: Node
var eva: Node
var sim: Node
var phase := 0
var frames := 0
var ice0 := 0.0
var tgt: Dictionary = {}
var fails: Array[String] = []

func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		fails.append(msg)

func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)

func _finish() -> void:
	print("HARNESS_RESULT %s fails=%d" % ["FAIL" if fails.size() else "PASS", fails.size()])
	quit(1 if fails.size() else 0)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		sim = root.get_node("Sim")
		game = load("res://scripts/game.gd").new()
		root.add_child(game)
		return false
	if frames == 5:
		game.begin_habitat()
		return false
	if frames < 60:
		return false
	if frames > 5000:
		_check(false, "timeout in phase %d" % phase)
		_finish()
		return false
	eva = game.eva
	var s: Node3D = game.ship
	match phase:
		0:
			_check(game.habitat != null and game.habitat.station != null, "habitat running")
			_check(sim.running, "Sim.running after Begin")
			ice0 = float(sim.state()["res"].get("ice", 0.0))
			var hab: Node = game.habitat
			var hp: Vector3 = hab.station.rpos(4, Vector3(0, 0, 4.5))
			var tp: Vector3 = hab.station.rpos(4, Vector3(0, 1.3, 6.6))
			hab.player.teleport(hp, atan2(-(tp.x - hp.x), -(tp.z - hp.z)), false)
			phase = 1
		1:
			var hab: Node = game.habitat
			if not hab.panels.is_open:
				_key(KEY_E)   # E on the hatch
				if frames % 20 != 0:
					return false
			_check(hab.panels.is_open and hab.panels.kind == "airlock", "E opens the airlock panel")
			hab.panels.eva_requested.emit()   # the SUIT UP button
			phase = 2
		2:
			_check(eva.active, "EVA active")
			_check(not game.habitat.visible, "interior hidden during EVA")
			_check(game.cam.current, "flight camera current")
			eva.scripted = true
			eva.mine_speed = 30.0
			var best := 1.0e9
			for c in eva.field.chunks:
				if c["id"] == "ice_chunk" and c["alive"]:
					var d: float = s.global_position.distance_to(c["node"].global_position)
					if d < best:
						best = d
						tgt = c
			_check(not tgt.is_empty(), "found an ice chunk (%d m)" % int(best))
			phase = 3
		3:
			var p: Vector3 = tgt["node"].global_position
			eva.face(p)
			var d := s.global_position.distance_to(p)
			eva.cmd = {"fwd": 1.0 if d > 60.0 else 0.0, "brake": d <= 60.0, "mine": d <= 80.0}
			if not tgt["alive"]:
				_check(eva.cargo.size() > 0, "mined one chunk into cargo (%d)" % eva.cargo.size())
				eva.cmd = {"brake": true}
				phase = 4
		4:
			var al: Vector3 = eva.airlock_global()
			eva.face(al)
			var d := s.global_position.distance_to(al)
			eva.cmd = {"fwd": 1.0 if d > 70.0 else 0.0, "brake": d <= 70.0}
			if d < 80.0 and s.velocity.length() < 15.0:
				_key(KEY_G)   # dock
				phase = 5
		5:
			var hab: Node = game.habitat
			_check(not eva.active, "docked, EVA ended")
			_check(hab.visible and hab.player.current, "back inside the station")
			_check(hab.player.feet.distance_to(hab.station.rpos(4, Vector3(0, 0, 4.5))) < 1.0, "player at the airlock room")
			_check(not game.world.visible, "flight world hidden again")
			var ice1 := float(sim.state()["res"].get("ice", 0.0))
			print("ice %.1f -> %.1f" % [ice0, ice1])
			_check(ice1 > ice0, "ice increased after docking")
			_finish()
	return false
