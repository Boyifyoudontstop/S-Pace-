extends RefCounted
## The way in from the title screen. start() opens the voyage; if there is a voyage to carry on with, its front page asks first.
const Saves = preload("res://scripts/voyage/core/saves.gd")
const SCENE := "res://scripts/voyage/voyage.tscn"

static func can_continue() -> bool:
	var i := Saves.info(Saves.AUTO)
	return i.has("sum") and not bool(i.get("ended", false))

static func any_save() -> bool:
	for slot in Saves.SLOTS:
		if Saves.info(slot).has("sum"):
			return true
	return false

static func start(tree: SceneTree) -> void:
	var v: Node = tree.root.get_node("Voyage")
	v.s = {}          # the scene starts a new voyage when it finds none
	v.autosave = true
	v.set_meta("front_page", false)
	if any_save():
		for slot in Saves.SLOTS:
			if Saves.read(slot, v):
				v.running = false      # the clock waits behind the front page
				v.set_meta("front_page", true)
				break
	tree.change_scene_to_file(SCENE)
