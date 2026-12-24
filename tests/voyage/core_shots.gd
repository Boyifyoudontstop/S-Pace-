extends SceneTree
## Pictures of waking, the stores board, a passage with its choice, arrivals and the ending. Only the core part is needed.
var v: Node
var w: Node3D

func _initialize() -> void:
	_run()

func wait(sec: float) -> void:   ## real time, whatever the frame rate
	await create_timer(sec).timeout
	await process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + name + ".png")
	print("SHOT " + name)

func _run() -> void:
	await process_frame
	v = root.get_node("Voyage")
	load("res://scripts/voyage/core/saves.gd").dir = "user://voyage_core_shots"
	w = load("res://scripts/voyage/voyage.tscn").instantiate()
	root.add_child(w)
	await wait(0.0833333333333333)
	var c: Node3D = w.views["core"]
	c._seq_t = 5.0
	await wait(1)
	await shot("1_wake")
	c._seq_t = 101.2
	await wait(0.333333333333333)
	await shot("2_lamp_opens")
	c._seq_t = 104.0
	await wait(0.5)
	v.s["res"].merge({"ice": 14.0, "iron": 6.0, "tholin": 3.0, "carbon": 5.0, "ammonia": 4.0, "isotope": 1.0}, true)
	v.request("core.pack", {"leave": {"iron": 4}})
	for i in 1600:
		v.step(0.25)
	await wait(7.5)
	await shot("3_cold_tape")
	c.open_board()
	await wait(0.333333333333333)
	await shot("4_board")
	c._close_board()
	v.s["res"].merge({"air": 95.0, "water": 40.0, "food": 20.0, "heat": 45.0, "charge": 80.0, "propellant": 150.0}, true)
	v.s["sys"]["core"]["temp"] = 20.0
	var tour := [["triton", 0.1, "5_leaving_neptune"], ["miranda", 0.93, "6_nearing_saturn"], ["saturn", 0.95, "7_nearing_jupiter"], ["mars", 0.93, "8_nearing_earth"]]
	for t in tour:
		v.set_region(t[0])
		c._title_t = -1.0
		c._queue.clear()
		for i in 5:
			v.observe(v.s, "x%s%d" % [t[0], i])
		v.s["res"].merge({"air": 95.0, "water": 40.0, "food": 20.0, "heat": 45.0, "charge": 80.0, "propellant": 200.0}, true)
		print(v.request("core.depart"))
		var l: Dictionary = v.s["leg"]
		if t[0] == "triton":
			l["events"] = [{"id": "rider", "at": 0.3, "choice": -1, "text": ""}]
		else:
			l["events"] = []
		l["t"] = float(l["secs"]) * float(t[1])
		await wait(2)
		await shot(t[2])
		if t[0] == "triton":
			l["t"] = float(l["secs"]) * 0.31
			await wait(1)
			await shot("5b_choice")
		v.s["leg"] = {}
	v.set_region("saturn")
	await wait(2.5)
	await shot("9_arrival_card")
	v.s["sys"]["core"]["dose"] = 70.0
	v.s["sys"]["core"]["temp"] = 44.0
	await wait(2.5)
	await shot("a_hot")
	v.learn(v.s, "warm_wall")
	v.request("core.remember", {"kind": "built", "text": "a round room off Triton, with a proper door"})
	v.set_region("earth")
	await wait(4)
	await shot("b_ending")
	c._turn_page()
	await wait(7.0)
	await shot("c_ending_2")
	var S: GDScript = load("res://scripts/voyage/core/saves.gd")
	v.new_game(4)
	v.request("core.wake")
	S.write("auto", v)
	S.write("slot2", v)
	c._front_page()
	await wait(1)
	await shot("d_front_page")
	for f in DirAccess.get_files_at(S.dir):
		DirAccess.remove_absolute(S.dir + "/" + f)
	DirAccess.remove_absolute(S.dir)
	quit()
