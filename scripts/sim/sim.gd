extends Node
## Autoload `Sim`: fixed-rate ticker around SimCore + signals for UI. Host-authoritative in co-op:
## clients call request(); the host runs do_action and broadcasts get_net_state(). (Wire-up lives in Net.)
const Core = preload("res://scripts/sim/sim_core.gd")

signal ticked(summary: Dictionary)
signal log_added(entry: Dictionary)
signal event_warned(info: Dictionary)
signal event_started(info: Dictionary)
signal event_resolved(info: Dictionary)
signal beat_triggered(id: String)
signal act_changed(act: int, info: Dictionary)
signal recipe_discovered(info: Dictionary)
signal module_changed(id: String, level: int)
signal crew_died(info: Dictionary)
signal failed(cause: String)
signal ending(id: String)
signal request_done(req: int, action: String, args: Dictionary, result: Dictionary)   ## client: the host answer
signal sim_event(info: Dictionary)   ## every output event, for anything not covered above

const TICK_HZ := 4.0
var core: Core = null
var running := false
var time_scale := 1.0   ## sim seconds per real second
var is_authority := true
var _acc := 0.0

func _ready() -> void:
	new_game()
	running = false   ## the game scene starts it

func new_game(difficulty: float = 1.0, seed_: int = 0, crew_ids: Array = [1]) -> void:
	if seed_ == 0:
		seed_ = int(Time.get_unix_time_from_system()) & 0xffff
	core = Core.new(difficulty, seed_, crew_ids)
	_acc = 0.0
	running = true

func _physics_process(delta: float) -> void:
	if not running or core == null or not is_authority:
		return
	_acc += delta
	var dt := 1.0 / TICK_HZ
	while _acc >= dt:
		_acc -= dt
		core.step(dt * time_scale)
		_dispatch(core.drain())
		ticked.emit(core.hud_summary())

func request(action: String, args: Dictionary = {}, who: String = "1") -> Dictionary:
	if not is_authority:   # co-op client: forward to the host (answer arrives via request_done)
		return Net.sim_remote_request(action, args, str(Net.local_id()) if who == "1" else who)
	var r: Dictionary = core.do_action(action, args, who)
	_dispatch(core.drain())
	return r

func add_crew(id: Variant) -> void:
	if core != null and not core.s["crew"].has(str(id)):
		Core.SS.add_crew(core.s, id)

## Client: replay an event the host emitted (state itself comes via apply_net_state).
func dispatch_remote(events: Array) -> void:
	_dispatch(events)

func state() -> Dictionary:
	return core.s

func get_net_state() -> Dictionary:
	return core.to_dict()

func apply_net_state(d: Dictionary) -> void:
	core.load_dict(d)

func save_json() -> String:
	return JSON.stringify(core.to_dict())

func load_json(t: String) -> bool:
	var v: Variant = JSON.parse_string(t)
	if v is Dictionary:
		core.load_dict(v)
		return true
	return false

func _dispatch(events: Array) -> void:
	for e in events:
		sim_event.emit(e)
		match e["type"]:
			"log": log_added.emit(e["entry"])
			"event_warned": event_warned.emit(e)
			"event_started": event_started.emit(e)
			"event_resolved": event_resolved.emit(e)
			"beat": beat_triggered.emit(e["id"])
			"act_changed": act_changed.emit(e["act"], e["info"])
			"discovered": recipe_discovered.emit(e)
			"module_changed": module_changed.emit(e["id"], e["level"])
			"crew_died": crew_died.emit(e)
			"failed": failed.emit(e["cause"]); running = false
			"ending": ending.emit(e["id"])
