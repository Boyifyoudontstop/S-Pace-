extends RefCounted
## Mining yield model per debris type. EVA/pod trips cost station O2 (suit refill).
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")

static func tool_level(s: Dictionary) -> int:
	return 1 if SS.get_res(s, "mining_laser") >= 1.0 else 0

static func yield_mult(s: Dictionary) -> float:
	return (1.0 + 0.35 * tool_level(s)) * float(s["fx"].get("mining_mult", 1.0))

## Mines one deposit. Returns {ok, yields, msg}.
static func mine(s: Dictionary, debris_id: String, out: Array) -> Dictionary:
	var def: Dictionary = SD.debris().get(debris_id, {})
	if def.is_empty():
		return {"ok": false, "msg": "unknown debris"}
	if tool_level(s) < int(def["tool_min"]):
		return {"ok": false, "msg": "needs a mining laser"}
	var cost: float = float(def["eva_o2"])
	if SS.get_res(s, "o2") < cost + 5.0:
		return {"ok": false, "msg": "not enough O2 for the trip"}
	SS.add_res(s, "o2", -cost)
	var mult: float = yield_mult(s)
	var got: Dictionary = {}
	for k in def["yields"]:
		var r: Array = def["yields"][k]
		var amt: float = roundf(SS.rrange(s, float(r[0]), float(r[1])) * mult)
		got[k] = amt
	for k in def.get("rare", {}):
		if SS.rf(s) < float(def["rare"][k]) * (1.0 + 0.5 * float(s["fx"].get("wreck_bonus", 0.0))):
			got[k] = float(got.get(k, 0.0)) + 1.0
	var total := 0.0
	for k in got:
		total += SS.add_res(s, k, float(got[k]))
	s["stats"]["mined_total"] = int(s["stats"]["mined_total"]) + 1
	if debris_id.begins_with("wreck"):
		s["stats"]["salvaged_wrecks"] = int(s["stats"]["salvaged_wrecks"]) + 1
	out.append({"type": "mined", "debris": debris_id, "yields": got})
	return {"ok": true, "yields": got, "msg": "hauled in %s" % def["name"]}
