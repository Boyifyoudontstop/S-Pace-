extends SceneTree
## Pictures of the capsule in the dark at Neptune, inside and out.
var w: Node3D
var v: Node
var cam: Camera3D

func _initialize() -> void:
	_run()

func _shot(name: String, frames: int = 6) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + name + ".png")
	print("SHOT " + name)

func _look(from: Vector3, to: Vector3, fov: float = 50.0) -> void:
	cam.current = true
	cam.fov = fov
	cam.look_at_from_position(from, to)

func _run() -> void:
	await process_frame
	v = root.get_node("Voyage")
	v.new_game(7, ["1", "2"])
	w = load("res://scripts/voyage/voyage.tscn").instantiate()
	for k in v.table("supplies")["start"]:
		v.s["res"][k] = float(v.table("supplies")["start"][k])
	root.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.007, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.38, 0.6)
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.55
	sun.light_color = Color(0.95, 0.97, 1.0)
	sun.shadow_enabled = true
	w.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -Vector3(-0.75, 0.45, -0.35))
	var planet := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 900.0
	pm.height = 1800.0
	planet.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.13, 0.32, 0.75)
	planet.material_override = pmat
	planet.position = Vector3(-900, 300, -3200)
	w.add_child(planet)
	for i in 5:
		var rock := StaticBody3D.new()
		rock.collision_layer = 1
		var rm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 2.0 + i
		sm.height = 3.0 + i * 1.6
		rm.mesh = sm
		var rr := StandardMaterial3D.new()
		rr.albedo_color = Color(0.5, 0.55, 0.62)
		rm.material_override = rr
		rock.add_child(rm)
		rock.position = Vector3(-9 + i * 5, -4 + 2 * (i % 3), -22 - 7 * i)
		w.add_child(rock)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 9000
	w.add_child(cam)
	var c: Node3D = w.capsule
	c.grab_mouse = false
	var hands := Node3D.new()
	w.add_child(hands)
	c.next_radio()
	_look(Vector3(-4.6, 1.6, -6.0), Vector3(0, 0.1, 0))
	await _shot("01_front", 40)
	_look(Vector3(3.4, 1.4, 5.6), Vector3(0, 0.1, 0))
	await _shot("02_back")
	c.eye.current = true
	await _shot("03_seat_broken", 30)
	_look(Vector3(0.7, 0.75, 1.2), Vector3(-0.5, -0.1, -1.2), 85)
	await _shot("04_cabin_broken")
	for f in ["fan", "valve", "cable", "glass"]:
		var n: Node3D = c.parts["faults"][f]
		c.lean(n, hands)
		n.grip = f != "valve"
		n.at = {"fan": Vector2(0.1, -0.06), "valve": Vector2(-0.09, 0.06), "cable": Vector2(0.03, -0.13), "glass": Vector2(0.07, 0.03)}[f]
		c.eye.current = true
		await _shot("05_fix_" + f, 60)
		c.stop_leaning()
		v.request("capsule.fix", {"id": f, "work": 1.0})
	for i in 500:
		v.step(0.25)
	v.s["res"]["heat"] = 25.0
	v.s["res"]["charge"] = 30.0
	c.eye.current = true
	await _shot("06_seat_mended", 80)
	_look(Vector3(0.7, 0.75, 1.2), Vector3(-0.5, -0.1, -1.2), 85)
	await _shot("07_cabin_mended")
	_look(Vector3(0.3, 0.6, -0.9), Vector3(-0.25, -0.1, 1.5), 85)
	await _shot("08_cabin_back")
	v.request("capsule.hatch", {"open": true})
	_look(Vector3(1.6, 0.9, 5.2), Vector3(0, -0.1, 0))
	await _shot("09_hatch_open", 70)
	v.request("capsule.hatch", {"open": false})
	for id in c.FT.ALL:
		v.s["known"].append(id)
	for m in ["iron", "copper", "cloth", "carbon", "silicate", "scrap", "tube"]:
		v.s["res"][m] = 40.0
	for id in ["radiator_fins", "solar_petals", "arc_lamp", "second_port", "grapple_line"]:
		v.request("capsule.fit", {"id": id})
	_look(Vector3(7.0, 3.0, -6.5), Vector3(0, 0.1, 0))
	await _shot("10_fitted", 30)
	for id in ["radiator_fins", "solar_petals"]:
		v.request("capsule.unfit", {"id": id})
	for id in ["insulation_quilt", "big_tanks"]:
		v.request("capsule.fit", {"id": id})
	c.flight.jets = Vector3(0, 0, -1)
	_look(Vector3(5.0, 1.8, 5.5), Vector3(0, 0, 0))
	c.cmd = {"move": Vector3(0, 0, -1)}
	c.set_physics_process(false)
	await _shot("11_quilt_tanks", 30)
	c.cmd = {}
	c.flight.jets = Vector3.ZERO
	c.set_physics_process(true)
	# two capsules nose about for each other and join
	v.request("capsule.pose", {"ship": "2", "pos": [0.3, 0.2, 7.2], "rot": [0.0, 1.0, 0.0, 0.0], "vel": [0.0, 0.0, 0.0]})
	c.place()
	w.views["capsule"].ships["2"].place()
	for i in 400:
		await physics_frame
	print("SHOT docked=%s" % c.docked())
	_look(Vector3(-9.5, 3.0, 2.3), Vector3(0, 0, 2.4))
	await _shot("12_docked")
	await create_timer(0.3).timeout
	quit()
