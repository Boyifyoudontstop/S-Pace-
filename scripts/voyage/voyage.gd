extends Node
## Autoload `Voyage`: the shared state of the journey home and the clock that runs it. Host-authoritative: a client's
## request() goes through `remote` (set by the co-op part) and its state arrives with apply_net_state().
## Contract: docs/voyage.md.
signal event(e: Dictionary)          ## everything the systems report (`type` says what)
signal region_changed(id: String)
signal state_loaded

const VERSION := 1
const TICK := 0.25
const SYSTEMS := ["core", "capsule", "player", "habs", "regions", "life", "machines", "invent"]
const START := "triton"
const LEG_SYSTEMS := ["core", "capsule", "player", "invent"]   ## the others belong to a place, and stand still between places
const Saves = preload("res://scripts/voyage/core/saves.gd")
const AUTOSAVE_EVERY := 180.0

var s: Dictionary = {}
var systems: Dictionary = {}         ## name -> system object
var running := false
var time_scale := 1.0
var is_authority := true
var remote := Callable()             ## client: func(action, args) -> Dictionary
var me := "1"                        ## this computer's crew id
var autosave := false                ## set by core/launch.gd, so tests never write a player's save
var _since_save := 0.0
var _acc := 0.0

func _ready() -> void:
	for n in SYSTEMS:
		var path := "res://scripts/voyage/%s/system.gd" % n
		if ResourceLoader.exists(path):
			systems[n] = load(path).new()

func new_game(seed_: int = 0, crew: Array = ["1"]) -> void:
	if seed_ == 0:
		seed_ = int(Time.get_unix_time_from_system()) & 0xffffff
	s = {"version": VERSION, "seed": seed_, "rolls": 0, "time": 0.0, "region": START, "leg": {}, "crew": {}, "res": {},
		"obs": [], "known": [], "flags": {}, "sys": {}}
	for id in crew:
		add_crew(str(id))
	for n in systems:
		s["sys"][n] = systems[n].new_state(s)
	_acc = 0.0
	running = true
	state_loaded.emit()
	set_region(START)

func add_crew(id: String) -> void:
	if not s["crew"].has(id):
		s["crew"][id] = {"health": 100.0, "name": "", "alive": true}

func _physics_process(delta: float) -> void:
	if not running or not is_authority or s.is_empty():
		return
	_acc += delta * time_scale
	while _acc >= TICK:
		_acc -= TICK
		step(TICK)
	_since_save += delta
	if autosave and _since_save >= AUTOSAVE_EVERY:
		save_now()

## Write the autosave now (arrivals, every few minutes, closing the window).
func save_now() -> bool:
	_since_save = 0.0
	return is_authority and not s.is_empty() and Saves.write(Saves.AUTO, self)

func step(dt: float) -> void:
	s["time"] = float(s["time"]) + dt
	var out: Array = []
	var on_leg: bool = not s["leg"].is_empty()
	for n in systems:
		if not on_leg or n in LEG_SYSTEMS:
			systems[n].tick(s, dt, out)
	_send(out)
	_go()

## A system asks for a move by writing the region's id to s["go"]; it happens once the tick or action is over.
func _go() -> void:
	if s.has("go"):
		var to := str(s["go"])
		s.erase("go")
		set_region(to)
		if autosave:
			save_now()

## Every change to shared state goes through here: "habs.place" asks the habs system to act.
func request(action: String, args: Dictionary = {}, who: String = "1") -> Dictionary:
	if not is_authority:
		return remote.call(action, args) if remote.is_valid() else {"ok": false, "msg": "no host"}
	var at := action.find(".")
	var part := action.substr(0, at)
	if at < 0 or not systems.has(part):
		return {"ok": false, "msg": "unknown action " + action}
	var out: Array = []
	var r: Dictionary = systems[part].act(s, action.substr(at + 1), args, who, out)
	_send(out)
	_go()
	return r

func set_region(id: String) -> void:
	s["region"] = id
	var out: Array = []
	for n in systems:
		systems[n].region_changed(s, id, out)
	_send(out)
	region_changed.emit(id)

func _send(out: Array) -> void:
	for e in out:
		event.emit(e)

# ---- helpers for systems (pass the state they were given) ----
static func roll(st: Dictionary, salt: String) -> float:
	st["rolls"] = int(st["rolls"]) + 1
	return float(absi(hash("%d/%d/%s" % [int(st["seed"]), int(st["rolls"]), salt])) % 100000) / 100000.0

static func add_res(st: Dictionary, id: String, n: float) -> void:
	st["res"][id] = maxf(0.0, float(st["res"].get(id, 0.0)) + n)

static func has_res(st: Dictionary, costs: Dictionary) -> bool:
	for id in costs:
		if float(st["res"].get(id, 0.0)) + 0.0001 < float(costs[id]):
			return false
	return true

static func spend(st: Dictionary, costs: Dictionary) -> bool:
	if not has_res(st, costs):
		return false
	for id in costs:
		add_res(st, id, -float(costs[id]))
	return true

static func observe(st: Dictionary, id: String) -> bool:
	return _once(st["obs"], id)

static func learn(st: Dictionary, id: String) -> bool:
	return _once(st["known"], id)

static func _once(list: Array, id: String) -> bool:
	if list.has(id):
		return false
	list.append(id)
	return true

static func flag(st: Dictionary, id: String) -> void:
	st["flags"][id] = true

static func table(file: String) -> Dictionary:   ## data/voyage/<file>.json
	var path := "res://data/voyage/%s.json" % file
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return v if v is Dictionary else {}

# ---- save and sync: the state is JSON safe ----
func save_json() -> String:
	return JSON.stringify(s, "", true, true)

func load_json(t: String) -> bool:
	var v: Variant = JSON.parse_string(t)
	if not valid(v):
		return false
	_take(v)
	_acc = 0.0
	running = true
	region_changed.emit(str(s["region"]))
	return true

## True for a state this version can run: a damaged or foreign one is refused before it replaces anything.
func valid(v: Variant) -> bool:
	if not v is Dictionary or not _num(v.get("version")) or int(v["version"]) != VERSION:
		return false
	for k in ["seed", "rolls", "time"]:
		if not _num(v.get(k)):
			return false
	for k in ["leg", "crew", "res", "flags", "sys"]:
		if not v.get(k) is Dictionary:
			return false
	for k in ["obs", "known"]:
		if not v.get(k) is Array:
			return false
	for id in v["crew"]:
		if not v["crew"][id] is Dictionary or not _num(v["crew"][id].get("health")):
			return false
	for id in v["res"]:
		if not _num(v["res"][id]):
			return false
	for n in v["sys"]:
		if not v["sys"][n] is Dictionary:
			return false
	return v.get("region") is String and table("regions").has(v["region"])

func _num(v: Variant) -> bool:
	return v is float or v is int

func get_net_state() -> Dictionary:
	return s

func apply_net_state(d: Dictionary) -> void:
	var was := str(s.get("region", ""))
	_take(d)
	if was != str(s["region"]):
		region_changed.emit(str(s["region"]))

func _take(d: Dictionary) -> void:
	s = d
	for n in systems:   # a part added since that save
		if not s["sys"].has(n):
			s["sys"][n] = systems[n].new_state(s)
	state_loaded.emit()
