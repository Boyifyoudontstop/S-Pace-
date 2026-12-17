extends RefCounted
## Weighted random events scaled by act and difficulty. Each event: warn (telegraph) -> active -> end.
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const SH = preload("res://scripts/sim/shields.gd")

static func def(id: String) -> Dictionary:
	return SD.events_table().get("events", {}).get(id, {})

## Queues an event right now (story, tests, debug). Returns the new uid.
static func trigger(s: Dictionary, id: String, out: Array, skip_warning: bool = false) -> int:
	var d: Dictionary = def(id)
	if d.is_empty():
		return -1
	s["director"]["uid"] = int(s["director"]["uid"]) + 1
	var ev: Dictionary = {"uid": s["director"]["uid"], "id": id, "phase": "warn",
		"left": float(d["warn"]), "acc": 0.0}
	s["events"].append(ev)
	out.append({"type": "event_warned", "id": id, "uid": ev["uid"], "lead": ev["left"], "text": d["warn_text"]})
	if skip_warning:
		ev["left"] = 0.0
	return int(ev["uid"])

static func _pick(s: Dictionary) -> String:
	var cfg: Dictionary = SD.events_table().get("config", {})
	var scale: float = float(cfg.get("act_weight_scale", 0.25))
	var total := 0.0
	var cands: Array = []
	for id in SD.events_table().get("events", {}):
		var d: Dictionary = def(id)
		if int(s["act"]) < int(d["min_act"]) or float(d["weight"]) <= 0.0:
			continue
		if d.get("one_shot", false) and s["flags"].get("seen_" + id, false):
			continue
		var w: float = float(d["weight"])
		if d.get("hazard", false):
			w *= 1.0 + scale * (int(s["act"]) - 1) * float(s["difficulty"])
		cands.append([id, w])
		total += w
	if total <= 0.0:
		return ""
	var r: float = SS.rf(s) * total
	for c in cands:
		r -= float(c[1])
		if r <= 0.0:
			return str(c[0])
	return str(cands[-1][0])

static func _recompute_fx(s: Dictionary) -> void:
	var fx := {}
	for ev in s["events"]:
		if ev["phase"] != "active":
			continue
		var f: Dictionary = def(ev["id"]).get("fx", {})
		for k in f:
			if k.ends_with("_mult"):
				fx[k] = float(fx.get(k, 1.0)) * float(f[k])
			elif k == "mining_mult":
				fx[k] = float(fx.get(k, 1.0)) * float(f[k])
			else:
				fx[k] = float(fx.get(k, 0.0)) + float(f[k])
	s["fx"] = fx

static func _start(s: Dictionary, ev: Dictionary, out: Array) -> void:
	var d: Dictionary = def(ev["id"])
	ev["phase"] = "active"
	ev["left"] = float(d["duration"])
	var st: Dictionary = d.get("start", {})
	if st.has("power_loss"):
		SS.add_res(s, "power", -float(st["power_loss"]))
	if st.has("module_damage"):
		for id in s["modules"]:
			s["modules"][id]["cond"] = maxf(0.1, float(s["modules"][id]["cond"]) - float(st["module_damage"]))
	if st.has("set_flag"):
		s["flags"][st["set_flag"]] = true
	if d.get("one_shot", false):
		s["flags"]["seen_" + str(ev["id"])] = true
	SS.add_log(s, "STATION", str(d["start_text"]), out)
	out.append({"type": "event_started", "id": ev["id"], "uid": ev["uid"]})

static func _end(s: Dictionary, ev: Dictionary, resolved_early: bool, out: Array) -> void:
	var d: Dictionary = def(ev["id"])
	if not resolved_early and d.has("unresolved"):
		s["hull"] = maxf(0.0, float(s["hull"]) + float(d["unresolved"].get("hull", 0.0)))
	var er: Dictionary = s["stats"]["events_resolved"]
	er[ev["id"]] = int(er.get(ev["id"], 0)) + 1
	SS.add_log(s, "STATION", str(d["end_text"]), out)
	out.append({"type": "event_resolved", "id": ev["id"], "uid": ev["uid"], "early": resolved_early})

## Player counterplay. Returns {ok, msg}.
static func counter(s: Dictionary, action: String, who: String, out: Array) -> Dictionary:
	if action == "brace":
		if s["crew"].has(who):
			s["crew"][who]["shelter_until"] = float(s["time"]) + 60.0
			return {"ok": true, "msg": "bracing in the core for 60s"}
		return {"ok": false, "msg": "no such crew"}
	for ev in s["events"]:
		var c: Dictionary = def(ev["id"]).get("counter", {})
		if c.get("action", "") != action:
			continue
		var when: String = str(c.get("when", "any"))
		if when != "any" and when != ev["phase"]:
			continue
		if c.has("cost") and not SS.spend(s, c["cost"]):
			return {"ok": false, "msg": "missing materials"}
		if c.get("resolves", false):
			ev["left"] = 0.0
			ev["early"] = true
		return {"ok": true, "msg": "done"}
	return {"ok": false, "msg": "nothing to do"}

static func tick(s: Dictionary, dt: float, out: Array) -> void:
	var keep: Array = []
	for ev in s["events"]:
		ev["left"] = float(ev["left"]) - dt
		var d: Dictionary = def(ev["id"])
		if ev["phase"] == "warn":
			if float(ev["left"]) <= 0.0:
				if ev.get("early", false):
					_end(s, ev, true, out)
					continue
				_start(s, ev, out)
		elif ev["phase"] == "active":
			var imp: Dictionary = d.get("impact", {})
			if not imp.is_empty():
				ev["acc"] = float(ev["acc"]) + float(imp["rate"]) * dt
				while float(ev["acc"]) >= 1.0:
					ev["acc"] = float(ev["acc"]) - 1.0
					SH.impact(s, SS.rrange(s, float(imp["min"]), float(imp["max"])), out)
			if float(ev["left"]) <= 0.0:
				_end(s, ev, ev.get("early", false), out)
				continue
		keep.append(ev)
	s["events"] = keep
	_recompute_fx(s)
	# spawn new hazards
	var dir: Dictionary = s["director"]
	dir["cooldown"] = float(dir["cooldown"]) - dt
	if float(dir["cooldown"]) <= 0.0 and s["events"].is_empty() and float(s["time"]) > 0.0:
		var cfg: Dictionary = SD.events_table().get("config", {})
		var id: String = _pick(s)
		if id != "":
			trigger(s, id, out)
		dir["cooldown"] = SS.rrange(s, float(cfg.get("interval_min", 240)), float(cfg.get("interval_max", 520))) / maxf(0.25, float(s["difficulty"]))
