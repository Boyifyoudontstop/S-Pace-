extends RefCounted
## Plant growth stages: 0 seedling, 1 vegetative, 2 mature, 3 ready (harvestable, still breathes).
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const STAGE_NAMES := ["seedling", "vegetative", "mature", "ready"]

static func plot_count(s: Dictionary) -> int:
	if not SS.is_built(s, "hydroponics"):
		return 0
	return int(SD.modules()["hydroponics"]["plots_per_level"]) * SS.mod_level(s, "hydroponics")

static func plots(s: Dictionary) -> Array:
	if not SS.is_built(s, "hydroponics"):
		return []
	var m: Dictionary = s["modules"]["hydroponics"]
	if not m.has("plots"):
		m["plots"] = []
	while m["plots"].size() < plot_count(s):
		m["plots"].append({})
	return m["plots"]

static func stage_of(crop_id: String, progress: float) -> int:
	var secs: Array = SD.crops()[crop_id]["stage_secs"]
	var acc := 0.0
	for i in secs.size():
		acc += float(secs[i])
		if progress < acc:
			return i
	return 3

static func plant(s: Dictionary, idx: int, crop_id: String) -> bool:
	var ps: Array = plots(s)
	if idx < 0 or idx >= ps.size() or not SD.crops().has(crop_id) or not ps[idx].is_empty():
		return false
	ps[idx] = {"crop": crop_id, "progress": 0.0, "wilt": 0.0}
	return true

## Harvests a ready plot. Returns the yields, empty if not ready.
static func harvest(s: Dictionary, idx: int) -> Dictionary:
	var ps: Array = plots(s)
	if idx < 0 or idx >= ps.size() or ps[idx].is_empty():
		return {}
	var p: Dictionary = ps[idx]
	if stage_of(p["crop"], float(p["progress"])) < 3:
		return {}
	var def: Dictionary = SD.crops()[p["crop"]]
	var y: Dictionary = {"food": float(def["food"])}
	if float(def["fibre"]) > 0.0:
		y["plant_fibre"] = float(def["fibre"])
	for k in y:
		SS.add_res(s, k, float(y[k]))
	ps[idx] = {}
	return y

static func tick(s: Dictionary, dt: float, out: Array) -> void:
	var ps: Array = plots(s)
	if ps.is_empty():
		return
	var e: float = SS.mod_eff(s, "hydroponics")
	var stage_mult: Array = SD.recipes_table().get("stage_o2_mult", [0.15, 0.5, 1.0, 1.0])
	var lit: float = 1.0 if e > 0.0 else 0.0
	for p in ps:
		if p.is_empty():
			continue
		var def: Dictionary = SD.crops()[p["crop"]]
		var water_need: float = float(def["water"]) * dt
		var watered: bool = SS.get_res(s, "water") >= water_need
		if lit > 0.0 and watered:
			var before: int = stage_of(p["crop"], float(p["progress"]))
			SS.add_res(s, "water", -water_need)
			p["progress"] = float(p["progress"]) + dt * e
			p["wilt"] = maxf(0.0, float(p["wilt"]) - dt)
			var st: int = stage_of(p["crop"], float(p["progress"]))
			if st != before:
				out.append({"type": "plant_stage", "crop": p["crop"], "stage": STAGE_NAMES[st]})
			var m: float = float(stage_mult[st])
			SS.add_res(s, "o2", float(def["o2"]) * m * e * dt)
			SS.add_res(s, "co2", -float(def["co2"]) * m * e * dt)
		else:
			p["wilt"] = float(p["wilt"]) + dt
			if float(p["wilt"]) > 300.0:
				p.clear()
				out.append({"type": "plant_died"})
