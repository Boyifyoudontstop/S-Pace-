extends RefCounted
## Beats fire once when their conditions hold: flags, time, resources, modules, stats, resolved events.
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const ED = preload("res://scripts/sim/event_director.gd")
const CR = preload("res://scripts/sim/crafting.gd")

static func check(s: Dictionary, w: Dictionary) -> bool:
	for k in w:
		var v: Variant = w[k]
		match k:
			"flag":
				if not s["flags"].get(v, false): return false
			"not_flag":
				if s["flags"].get(v, false): return false
			"time_gte":
				if float(s["time"]) < float(v): return false
			"act_time_gte":
				if float(s["time"]) - float(s["act_started"]) < float(v): return false
			"res_lt":
				if SS.get_res(s, v[0]) >= float(v[1]): return false
			"res_gte":
				if SS.get_res(s, v[0]) < float(v[1]): return false
			"module":
				if not SS.is_built(s, v): return false
			"stat_gte":
				if float(s["stats"].get(v[0], 0)) < float(v[1]): return false
			"event_resolved":
				if int(s["stats"]["events_resolved"].get(v, 0)) < 1: return false
			"recipe_known":
				if not CR.is_known(s, v): return false
			_:
				return false
	return true

static func apply(s: Dictionary, b: Dictionary, out: Array) -> void:
	var fx: Dictionary = b.get("effects", {})
	for f in fx.get("set_flags", []):
		s["flags"][f] = true
	for k in fx.get("add_res", {}):
		SS.add_res(s, k, float(fx["add_res"][k]))
	if fx.has("unlock_recipe"):
		CR.learn(s, str(fx["unlock_recipe"]), out)
	if fx.has("set_act"):
		s["act"] = int(fx["set_act"])
		s["act_started"] = s["time"]
		out.append({"type": "act_changed", "act": s["act"], "info": SD.story()["acts"].get(str(s["act"]), {})})
	if fx.has("trigger_event"):
		ED.trigger(s, str(fx["trigger_event"]), out)
	if fx.has("ending"):
		s["ending"] = str(fx["ending"])
		out.append({"type": "ending", "id": s["ending"]})

static func tick(s: Dictionary, out: Array) -> void:
	for b in SD.story().get("beats", []):
		if s["fired"].has(b["id"]) or int(b["act"]) > int(s["act"]):
			continue
		if check(s, b.get("when", {})):
			s["fired"].append(b["id"])
			SS.add_log(s, str(b["speaker"]), str(b["log"]), out)
			out.append({"type": "beat", "id": b["id"]})
			apply(s, b, out)

## Act 4 choice. option: "home" or "signal". Only valid while choice_pending.
static func choose(s: Dictionary, option: String, out: Array) -> Dictionary:
	if not s["flags"].get("choice_pending", false):
		return {"ok": false, "msg": "no choice to make"}
	if option != "home" and option != "signal":
		return {"ok": false, "msg": "unknown option"}
	s["flags"]["choice_pending"] = false
	s["flags"]["ending_" + option] = true
	return {"ok": true, "msg": "course set: " + option}
