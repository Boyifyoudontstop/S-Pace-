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

func _run() -> void:
	await _wait(5)
	var eva: Node = game.eva
	game.start_eva()
	eva.scripted = true
	eva.cmd = {}
	await _shot("e01_spawn")
	# turn to look at Saturnia
	var z: Node3D = eva.zone
	var s: Node3D = game.ship
	s.global_transform = Transform3D(Basis.looking_at(z.global_basis * Vector3(0.2, 0.2, -1).normalized(), z.global_basis.y), s.global_position)
	eva._cam_basis = s.global_basis
	await _shot("e02_saturnia")
	# mining beam on nearest ice
	var best := 1.0e9
	var tgt: Dictionary = {}
	for c in eva.field.chunks:
		if c["id"] == "ice_chunk" and c["alive"]:
			var d: float = s.global_position.distance_to(c["node"].global_position)
			if d < best:
				best = d
				tgt = c
	var p: Vector3 = tgt["node"].global_position
	s.global_position = p - (p - s.global_position).normalized() * 45.0
	eva.face(p)
	eva._cam_basis = s.global_basis
	eva.mine_speed = 0.05
	eva.cmd = {"mine": true, "brake": true}
	await _wait(40)
	await _shot("e03_mining")
	eva.cmd = {}
	eva.mine_speed = 1.0
	# look back at the station
	var al: Vector3 = eva.airlock_global()
	s.global_position = al + z.global_basis * Vector3(60, 10, 30)
	eva.face(al)
	eva._cam_basis = s.global_basis
	await _shot("e04_station")
	# debris shower
	eva.start_shower(60.0)
	for i in 14:
		eva._spawn_projectile()
	for pr in eva.projectiles:
		pr["node"].global_position = s.global_position + (pr["node"].global_position - s.global_position).normalized() * randf_range(60, 200)
	s.global_transform = Transform3D(Basis.looking_at(z.global_basis * Vector3(0.6, 0.1, -0.8), z.global_basis.y), s.global_position)
	eva._cam_basis = s.global_basis
	await _shot("e05_shower")
