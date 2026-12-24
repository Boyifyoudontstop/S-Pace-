extends Node
## Windowed screenshots of the EVA: godot --path . --resolution 1280x720 res://tests/eva_capture.tscn -- --out=DIR
const GameScript = preload("res://scripts/game.gd")
var game: Node
var out := "user://shots"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	game = GameScript.new()
	game.autostart = true
	add_child(game)
	await _run()
	get_tree().quit(0)

func _wait(n := 10) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(name: String) -> void:
	await _wait(14)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _place(c: Dictionary, back: float) -> void:
	var s: Node3D = game.ship
	var p: Vector3 = c["node"].global_position
	s.global_position = p - (p - s.global_position).normalized() * (float(c["rad"]) + back)
	game.eva.face(p)
	game.eva._cam_basis = s.global_basis

func _find(id: String, need_bp := false) -> Dictionary:
	var best := 1.0e9
	var r := {}
	for c in game.eva.field.chunks:
		if c["id"] == id and c["alive"] and (not need_bp or str(c.get("bp", "")) != ""):
			var d: float = game.ship.global_position.distance_to(c["node"].global_position)
			if d < best:
				best = d
				r = c
	return r

func _run() -> void:
	await _wait(5)
	var eva: Node = game.eva
	game.start_eva()
	eva.scripted = true
	eva.cmd = {}
	await _shot("e01_spawn")
	var z: Node3D = eva.zone
	var s: Node3D = game.ship
	s.global_transform = Transform3D(Basis.looking_at(z.global_basis * Vector3(0.2, 0.2, -1).normalized(), z.global_basis.y), s.global_position)
	await _shot("e02_saturnia")
	# cutter on the nearest ice chunk
	var tgt := _find("ice_chunk")
	_place(tgt, 10.0)
	eva.mine_speed = 0.05
	eva.cmd = {"mine": true, "brake": true}
	await _wait(40)
	await _shot("e03_cutting")
	eva.cmd = {}
	eva.mine_speed = 1.0
	# scanner on a wreck
	var w := _find("wreck_hull", true)
	_place(w, 14.0)
	eva.mine_speed = 0.05
	eva.cmd = {"scan": true, "brake": true}
	await _wait(40)
	await _shot("e04_scanning")
	eva.cmd = {}
	eva.mine_speed = 1.0
	# the station, from outside
	var al: Vector3 = eva.airlock_global()
	s.global_position = al + z.global_basis * Vector3(40, 10, 30)
	eva.face(al)
	await _shot("e05_station")
	# third person
	eva.third_person = true
	eva.pod.visible = true
	await _shot("e06_third_person")
	eva.third_person = false
	eva.pod.visible = false
	# the deep: far out, low oxygen, dust
	var dv := _find("deep_vault")
	if dv.is_empty():
		dv = _find("wreck_electronics")
	s.global_position = z.to_global(Vector3(700, 20, 500))
	eva.face(dv["node"].global_position)
	eva.o2 = 18.0
	eva.prop = 12.0
	await _wait(5)
	for i in 6:
		eva._spawn_projectile(0.4, 0.8, 4.0, 3.0)
	for pr in eva.projectiles:
		pr["node"].global_position = s.global_position + (pr["node"].global_position - s.global_position).normalized() * randf_range(25, 90)
	await _shot("e07_deep")
	# storm warning near home with HUD countdown
	eva.o2 = 80.0
	s.global_position = al + z.global_basis * Vector3(70, 10, 30)
	eva.face(al)
	Sim.core.trigger_event("micrometeoroid_storm")
	await _shot("e08_storm_warning")
	# hypoxia
	eva.o2 = 0.0
	eva.hypoxia = 3.0
	await _wait(2)
	await _shot("e09_hypoxia")
