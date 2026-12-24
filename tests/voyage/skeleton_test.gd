extends SceneTree
## The parts plug in, the clock runs, and a save comes back the same.
var fails := 0

func ck(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	fails += 0 if ok else 1

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	var v: Node = root.get_node("Voyage")
	var w: Node3D = load("res://scripts/voyage/voyage.tscn").instantiate()
	root.add_child(w)
	await process_frame
	ck("starts at Neptune", v.s["region"] == "triton" and w.region["name"].begins_with("Neptune"))
	for i in 40:
		v.step(0.25)
	ck("the clock runs", v.s["time"] >= 10.0)
	ck("every part has its state", v.s["sys"].size() == v.systems.size())
	ck("an unknown action is refused", not v.request("nobody.thing")["ok"])
	var t: String = v.save_json()
	v.new_game(5)
	ck("a save loads", v.load_json(t) and JSON.parse_string(v.save_json()) == JSON.parse_string(t))
	var id := "triton"
	while id != "":
		v.set_region(id)
		await process_frame
		ck("stop " + id, w.region["id"] == id)
		id = w.region["next"]
	w.queue_free()
	await process_frame
	print("HARNESS_RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
