extends Node3D
## The scene of the voyage: loads every part's view, and lets them find each other. Contract: docs/voyage.md.
signal noise_made(pos: Vector3, loudness: float, kind: String)
signal said(text: String)
signal passage_changed(on: bool)   ## a leg between stops has begun or ended

const VIEWS := ["regions", "capsule", "player", "habs", "life", "machines", "invent", "core"]
const PLACE_VIEWS := ["regions", "habs", "life", "machines"]   ## what stays behind when the capsule leaves
const FAR_AWAY := Vector3(0, 200000, 0)

var views: Dictionary = {}
var player: Node3D = null       ## set by the player view in setup()
var capsule: Node3D = null      ## set by the capsule view in setup()
var region: Dictionary = {}
var sun_dir := Vector3(0.6, 0.25, 0.75).normalized()
var sun := 0.02
var in_passage := false         ## between stops: the place views are asleep and out of reach
var menu_open := false          ## a board or page has the mouse: the player should not look or act
var mood := {"cold": 0.0, "hot": 0.0, "dark": 0.0, "dose": 0.0}   ## 0..1 each, kept by core for anyone who wants it

func _ready() -> void:
	for n in VIEWS:
		var path := "res://scripts/voyage/%s/view.gd" % n
		if ResourceLoader.exists(path):
			var v: Node3D = load(path).new()
			v.name = str(n).capitalize()
			views[n] = v
			add_child(v)
	for n in views:
		views[n].setup(self)
	Voyage.region_changed.connect(_on_region)
	if Voyage.s.is_empty():
		Voyage.new_game()
	else:
		_on_region(str(Voyage.s["region"]))

func _on_region(id: String) -> void:
	_set_passage(false)
	region = Voyage.table("regions").get(id, {})
	sun = float(region.get("sun", 0.02))
	for n in views:
		views[n].load_region(region, hash("%d/%s" % [int(Voyage.s["seed"]), id]))
	_set_passage(not Voyage.s["leg"].is_empty())

func _process(delta: float) -> void:
	if not Voyage.s.is_empty():
		_set_passage(not Voyage.s["leg"].is_empty())
	for n in views:
		if not (in_passage and n in PLACE_VIEWS):
			views[n].update(delta)

func _set_passage(on: bool) -> void:
	if on == in_passage:
		return
	in_passage = on
	for n in PLACE_VIEWS:
		if views.has(n):
			views[n].visible = not on
			views[n].process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
			views[n].position = FAR_AWAY if on else Vector3.ZERO
	passage_changed.emit(on)

func pressurised(pos: Vector3) -> bool:
	for n in views:
		if in_passage and n in PLACE_VIEWS:
			continue
		if views[n].has_method("pressurised") and views[n].pressurised(pos):
			return true
	return false

func noise(pos: Vector3, loudness: float, kind: String) -> void:
	noise_made.emit(pos, loudness, kind)

func lights() -> Array:
	return get_tree().get_nodes_in_group("beacon")

func say(text: String) -> void:
	said.emit(text)
