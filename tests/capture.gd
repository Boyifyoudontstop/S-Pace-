extends Node
## Visual capture: run WINDOWED (needs a GPU) to save screenshots of the key moments.
## godot --path . --resolution 1280x720 res://tests/capture.tscn -- --out=C:/some/dir
## Teleports the (frozen) ship to scripted vantage points and saves PNGs.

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

func _wait(n := 8) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(name: String, pos: Vector3, basis_: Basis, dist := 1.0) -> void:
	var s: Node3D = game.ship
	s.frozen = true
	s.teleport(pos, basis_)
	game.cam.dist_scale = dist
	game.cam.snap()
	await _wait(10)
	game.cam.snap()
	await _wait(6)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("SHOT ", name, " alt=", int(game.altitude))

func _rel(name: String, center: Vector3, offset: Vector3, look_dir: Vector3, dist := 1.0) -> void:
	await _shot(name, center + offset, Basis.looking_at(look_dir.normalized(), Vector3.UP), dist)

func _run() -> void:
	await _wait(5)
	game.hud.show_title(true)
	await _wait(30)
	get_viewport().get_texture().get_image().save_png("%s/00_title.png" % out)
	game.hud.show_title(false)
	var up_basis := Basis(Vector3.RIGHT, PI / 2.0)
	await _shot("01_pad", Vector3(0, 8.4, 0), up_basis)
	await _shot("02_liftoff", Vector3(0, 90, 0), up_basis)
	# later shots are relative to the planet/giant: the floating origin keeps moving the world
	await _rel("03_climb", game.planet_center(), Vector3(0, 60000 + 900, 0), Vector3(0.3, 0.35, 0.9))
	await _rel("04_above_clouds", game.planet_center(), Vector3(0, 60000 + 2600, 0), Vector3(0.3, 0.3, 0.9))
	await _rel("05_thin_sky", game.planet_center(), Vector3(0, 60000 + 7500, 0), Vector3(0.3, 0.2, 0.9))
	await _rel("06_orbit_limb", game.planet_center(), Vector3(0, 60000 + 40000, 70000), Vector3(0, -0.5, -1))

	await _rel("07_giant_far", game.giant_center(), Vector3(-0.2, 0.05, 1.0).normalized() * 520000.0, Vector3(0.2, -0.05, -1))
	await _rel("08_giant_mid", game.giant_center(), Vector3(-0.35, 0.05, 1.0).normalized() * 230000.0, Vector3(0.35, -0.05, -1))
	await _rel("09_giant_rings", game.giant_center(), Vector3(-0.6, 0.25, 1.0).normalized() * 330000.0, Vector3(0.6, -0.25, -1))
	var sp: Vector3 = game.planet_center() + Vector3(0, 90000, 30000)
	await _rel("10_sun", sp, Vector3.ZERO, game.sun_dir())
	await _rel("11_nebula", sp, Vector3.ZERO, Vector3(-0.5, 0.2, -1.0))
	await _rel("12_galaxy", sp, Vector3.ZERO, Vector3(-0.6, 0.35, -0.7))
