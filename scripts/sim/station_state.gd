extends RefCounted
## Station state: a plain serialisable Dictionary plus static helpers. No nodes, no renderer.
const SD = preload("res://scripts/sim/sim_data.gd")

const ORBIT_PERIOD := 1800.0   ## seconds per orbit around the moon
const ECLIPSE_FRAC := 0.25

static func new_game(difficulty: float = 1.0, seed_: int = 1, crew_ids: Array = [1]) -> Dictionary:
	var s: Dictionary = {
		"version": 1, "time": 0.0, "act": 1, "act_started": 0.0, "difficulty": difficulty,
		"seed": seed_, "rng_ctr": 0, "failed": "", "ending": "",
		"res": {"o2": 90.0, "co2": 12.0, "power": 35.0, "food": 40.0, "water": 45.0,
			"metal": 6.0, "scrap": 8.0, "ice": 0.0},
		"temp": 18.0, "hull": 70.0, "armor": 0.0,
		"sun": 1.0, "power_gen": 0.0, "power_use": 0.0, "power_sat": 1.0,
		"modules": {
			"solar_array": {"level": 1, "cond": 0.55, "on": true, "busy": false},
			"co2_scrubber": {"level": 1, "cond": 0.5, "on": true, "busy": false},
			"electrolysis": {"level": 1, "cond": 0.3, "on": true, "busy": false}},
		"shield": {"on": false, "charge": 0.0, "max": 0.0, "cooldown": 0.0},
		"crew": {}, "jobs": [], "events": [], "fx": {},
		"director": {"cooldown": 0.0, "uid": 0},
		"known_recipes": [], "fragments": {}, "scanned": [], "journal": [], "flags": {}, "fired": [],
		"stats": {"mined_total": 0, "crafted_total": 0, "discoveries": 0, "salvaged_wrecks": 0, "blackouts": 0, "scans": 0, "evas": 0, "events_resolved": {}},
		"log": [],
	}
	for id in crew_ids:
		add_crew(s, id)
	var rt: Dictionary = SD.recipes_table()
	for rid in rt.get("recipes", {}):
		if rt["recipes"][rid].get("known", false):
			s["known_recipes"].append(rid)
	s["director"]["cooldown"] = float(SD.events_table().get("config", {}).get("grace", 240.0))
	return s

static func add_crew(s: Dictionary, id: Variant) -> void:
	s["crew"][str(id)] = {"health": 100.0, "alive": true, "shelter_until": -1.0}

static func cap(s: Dictionary, k: String) -> float:
	var caps: Dictionary = SD.recipes_table().get("caps", {})
	var c: float = float(caps.get(k, caps.get("default", 200)))
	var mods: Dictionary = SD.modules()
	for id in s["modules"]:
		var mc: Dictionary = mods.get(id, {}).get("caps", {})
		if mc.has(k):
			c += float(mc[k]) * int(s["modules"][id]["level"])
	return c

## Adds (or removes if negative) a resource, clamped to [0, cap]. Returns the amount actually applied.
static func add_res(s: Dictionary, k: String, amt: float) -> float:
	var cur: float = float(s["res"].get(k, 0.0))
	var top: float = cap(s, k)
	var nv: float = clampf(cur + amt, 0.0, top)
	s["res"][k] = nv
	return nv - cur

static func get_res(s: Dictionary, k: String) -> float:
	return float(s["res"].get(k, 0.0))

static func can_afford(s: Dictionary, cost: Dictionary, mult: float = 1.0) -> bool:
	for k in cost:
		if get_res(s, k) + 0.0001 < float(cost[k]) * mult:
			return false
	return true

static func spend(s: Dictionary, cost: Dictionary, mult: float = 1.0) -> bool:
	if not can_afford(s, cost, mult):
		return false
	for k in cost:
		s["res"][k] = get_res(s, k) - float(cost[k]) * mult
	return true

static func is_built(s: Dictionary, id: String) -> bool:
	return s["modules"].has(id)

static func mod_level(s: Dictionary, id: String) -> int:
	return int(s["modules"][id]["level"]) if s["modules"].has(id) else 0

## Efficiency 0..1 of a module: condition x power satisfaction, 0 if off or missing.
static func mod_eff(s: Dictionary, id: String) -> float:
	if not s["modules"].has(id):
		return 0.0
	var m: Dictionary = s["modules"][id]
	if not m.get("on", true):
		return 0.0
	return float(m["cond"]) * float(s["power_sat"])

static func alive_crew(s: Dictionary) -> int:
	var n := 0
	for id in s["crew"]:
		if s["crew"][id]["alive"]:
			n += 1
	return n

## Deterministic, serialisable randomness: each draw is hash(seed, counter). No generator state to save.
static func rf(s: Dictionary) -> float:
	s["rng_ctr"] = int(s["rng_ctr"]) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = (int(s["seed"]) * 7919 + int(s["rng_ctr"]) * 104729) & 0x7fffffff
	return rng.randf()

static func rrange(s: Dictionary, a: float, b: float) -> float:
	return lerpf(a, b, rf(s))

static func add_log(s: Dictionary, speaker: String, text: String, out: Array) -> void:
	var e: Dictionary = {"t": s["time"], "act": s["act"], "speaker": speaker, "text": text}
	s["log"].append(e)
	out.append({"type": "log", "entry": e})

static func fail(s: Dictionary, cause: String, out: Array) -> void:
	if s["failed"] == "":
		s["failed"] = cause
		out.append({"type": "failed", "cause": cause})

static func to_dict(s: Dictionary) -> Dictionary:
	return s.duplicate(true)

static func from_dict(d: Dictionary) -> Dictionary:
	return d.duplicate(true)

static func to_json(s: Dictionary) -> String:
	return JSON.stringify(s)

static func from_json(t: String) -> Dictionary:
	var v: Variant = JSON.parse_string(t)
	return v if v is Dictionary else {}
