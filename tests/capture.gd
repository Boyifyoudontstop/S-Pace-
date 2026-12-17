extends Node
## Visual capture: run WINDOWED (needs a GPU) to save screenshots of the key moments.
## godot --path . --resolution 1280x720 res://tests/capture.tscn -- --out=C:/some/dir
## Teleports the (frozen) ship to scripted vantage points and saves PNGs.

const GameScript = preload("res://scripts/game.gd")
var game: Node
var out := "user://shots"
var only: PackedStringArray = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	game = GameScript.new()
	game.autostart = true
	add_child(game)
	await _run()
	get_tree().quit(0)

func _wait(n := 8) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(name: String, pos: Vector3, basis_: Basis, dist := 1.0, orbit := false) -> void:
	if only.size() > 0 and not name.substr(0, 2) in only:
		return
	var s: Node3D = game.ship
	s.frozen = true
	s.teleport(pos, basis_)
	game.cam.dist_scale = dist
	game.cam.force_orbit = orbit
	game.cam.photo = 1.0 if orbit else 0.0
	game.cam.snap()
	await _wait(10)
	game.cam.snap()
	await _wait(6)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("SHOT ", name, " alt=", int(game.altitude), " cam=", game.cam.global_position, " fwd=", -game.cam.global_basis.z, " sun=", game.sun_dir())

func _rel(name: String, center: Vector3, offset: Vector3, look_dir: Vector3, dist := 1.0, orbit := false) -> void:
	await _shot(name, center + offset, Basis.looking_at(look_dir.normalized(), Vector3.UP), dist, orbit)

func _run() -> void:
	await _wait(5)
	game.hud.show_title(true)
	await _wait(30)
	get_viewport().get_texture().get_image().save_png("%s/00_title.png" % out)
	game.hud.show_title(false)
	if "--noshell" in OS.get_cmdline_user_args():
		game.celestial.shell.visible = false
	if "--nocloud" in OS.get_cmdline_user_args():
		game.celestial.clouds.visible = false
	if "--nogiant" in OS.get_cmdline_user_args():
		game.celestial.giant_root.visible = false
	var up_basis := Basis(Vector3.RIGHT, PI / 2.0)
	await _shot("01_pad", Vector3(0, 8.4, 0), up_basis)
	await _shot("02_liftoff", Vector3(0, 90, 0), up_basis)
	# later shots are relative to the planet/giant: the floating origin keeps moving the world
	await _rel("03_climb", game.planet_center(), Vector3(0, 60000 + 900, 0), Vector3(0.3, 0.35, 0.9))
	await _rel("04_above_clouds", game.planet_center(), Vector3(0, 60000 + 2600, 0), Vector3(0.3, 0.3, 0.9))
	await _rel("05_thin_sky", game.planet_center(), Vector3(0, 60000 + 7500, 0), Vector3(0.3, 0.2, 0.9))
	var h0 := Vector3(0.55, 0.0, 0.78).normalized()
	await _rel("06_orbit_limb", game.planet_center(), Vector3(0, 60000 + 45000, 0), h0 + Vector3(0, -0.55, 0))
	await _rel("06b_low_orbit", game.planet_center(), Vector3(0, 60000 + 22000, 0), h0 + Vector3(0, -0.4, 0))

	var sp: Vector3 = game.planet_center() + Vector3(0, 90000, 30000)
	await _rel("10_sun", sp, Vector3.ZERO, game.sun_dir())
	await _rel("11_nebula", sp, Vector3.ZERO, Vector3(-0.5, 0.2, -1.0))
	await _rel("12_galaxy", sp, Vector3.ZERO, Vector3(-0.6, 0.35, -0.7))
	await _shot("13_pad_orbit", Vector3(0, 8.4, 0), up_basis, 1.0, true)
	await _rel("14_comet", game.wonders.comet.global_position, Vector3(30000, -15000, 140000), Vector3(-0.2, 0.1, -1.0))
	await _giant("07_giant_far", 560000.0, 25.0)
	await _giant("08_giant_mid", 300000.0, 22.0)
	await _giant("09_giant_rings", 420000.0, 11.0)
	await _giant("15_giant_orbitcam", 330000.0, 30.0, true)

func _giant(name: String, dist: float, elev_deg: float, orbit := false) -> void:
	var n: Vector3 = game.celestial.giant_root.global_basis.y
	var a := Vector3(-260000, -150000, 620000).normalized()
	var ap := (a - n * a.dot(n)).normalized()
	var e := deg_to_rad(elev_deg)
	var dir := ap * cos(e) + n * sin(e)
	await _rel(name, game.giant_center(), dir * dist, -dir, 1.0, orbit)
