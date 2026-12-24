extends RefCounted
## Data-driven recipes, timed jobs, free-form experiments and the blueprint journal.
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")

static func recipe(id: String) -> Dictionary:
	return SD.recipes_table().get("recipes", {}).get(id, {})

static func is_known(s: Dictionary, id: String) -> bool:
	return s["known_recipes"].has(id)

static func learn(s: Dictionary, id: String, out: Array) -> void:
	if not is_known(s, id) and not recipe(id).is_empty():
		s["known_recipes"].append(id)
		out.append({"type": "recipe_learned", "id": id})

## Starts a craft. Inputs are consumed up front. Hand recipes finish instantly.
static func craft(s: Dictionary, id: String, out: Array) -> Dictionary:
	var r: Dictionary = recipe(id)
	if r.is_empty() or not is_known(s, id):
		return {"ok": false, "msg": "unknown recipe"}
	var st: String = str(r["station"])
	if st != "hand" and not SS.is_built(s, st):
		return {"ok": false, "msg": "needs a %s" % st}
	if not SS.spend(s, r["inputs"]):
		return {"ok": false, "msg": "missing materials"}
	if st == "hand" or float(r["time"]) <= 0.0:
		_finish(s, id, out)
	else:
		s["jobs"].append({"recipe": id, "left": float(r["time"]), "station": st})
	return {"ok": true, "msg": "crafting " + str(r["name"])}

static func _finish(s: Dictionary, id: String, out: Array) -> void:
	var r: Dictionary = recipe(id)
	for k in r["outputs"]:
		SS.add_res(s, k, float(r["outputs"][k]))
	s["stats"]["crafted_total"] = int(s["stats"]["crafted_total"]) + 1
	out.append({"type": "crafted", "id": id})

static func tick(s: Dictionary, dt: float, out: Array) -> void:
	var busy := {}
	for j in s["jobs"]:
		busy[j["station"]] = true
	for id in ["refinery", "fabricator"]:
		if s["modules"].has(id):
			s["modules"][id]["busy"] = busy.has(id)
	if s["jobs"].is_empty():
		return
	var remaining: Array = []
	for j in s["jobs"]:
		var e: float = SS.mod_eff(s, str(j["station"]))
		j["left"] = float(j["left"]) - dt * e
		if float(j["left"]) <= 0.0:
			_finish(s, str(j["recipe"]), out)
		else:
			remaining.append(j)
	s["jobs"] = remaining

static func _key(items: Array) -> String:
	var a: Array = items.duplicate()
	a.sort()
	return "+".join(a)

## Free-form experiment: combine 2-4 held items (one unit of each). A match discovers a recipe.
static func experiment(s: Dictionary, items: Array, out: Array) -> Dictionary:
	var uniq: Array = []
	for i in items:
		if not uniq.has(str(i)):
			uniq.append(str(i))
	if uniq.size() < 2 or uniq.size() > 4:
		return {"ok": false, "msg": "combine two to four different items"}
	var cost := {}
	for i in uniq:
		cost[i] = 1.0
	if not SS.spend(s, cost):
		return {"ok": false, "msg": "you do not have those"}
	var key: String = _key(uniq)
	var table: Dictionary = SD.recipes_table().get("experiments", {})
	if table.has(key):
		var rid: String = str(table[key]["recipe"])
		var first: bool = not is_known(s, rid)
		learn(s, rid, out)
		for k in recipe(rid)["outputs"]:
			SS.add_res(s, k, float(recipe(rid)["outputs"][k]))
		if first:
			s["stats"]["discoveries"] = int(s["stats"]["discoveries"]) + 1
			s["journal"].append({"key": key, "recipe": rid, "t": s["time"], "result": "success"})
			out.append({"type": "discovered", "recipe": rid, "msg": table[key]["msg"]})
		return {"ok": true, "discovered": first, "recipe": rid, "msg": table[key]["msg"]}
	# miss: scrap slag; a hint if any pair is part of a real combination
	SS.add_res(s, "scrap", 1.0)
	var hint := "Nothing happens. Slag."
	for k in table:
		var parts: PackedStringArray = k.split("+")
		var shared := 0
		for p in parts:
			if uniq.has(p):
				shared += 1
		if shared >= 1:
			hint = "The mixture fizzes... close."
	s["journal"].append({"key": key, "recipe": "", "t": s["time"], "result": "fail"})
	return {"ok": true, "discovered": false, "msg": hint}

static func use_item(s: Dictionary, id: String) -> Dictionary:
	var u: Dictionary = SD.recipes_table().get("item_use", {}).get(id, {})
	if u.is_empty() or SS.get_res(s, id) < 1.0:
		return {"ok": false, "msg": "cannot use that"}
	s["res"][id] = SS.get_res(s, id) - 1.0
	if u.has("hull"):
		s["hull"] = minf(100.0, float(s["hull"]) + float(u["hull"]))
	if u.has("food"):
		SS.add_res(s, "food", float(u["food"]))
	return {"ok": true, "msg": "used " + id}

## Blueprint fragments (EVA scanner). A recipe with a "bp" entry is learned once it has collected all its fragments.
## Returns {learned, have, need}.
static func add_fragment(s: Dictionary, id: String, out: Array) -> Dictionary:
	var r: Dictionary = recipe(id)
	if r.is_empty():
		return {"learned": false, "have": 0, "need": 0}
	if is_known(s, id):
		return {"learned": false, "have": 0, "need": 0, "known": true}
	var need: int = int(r.get("bp", {}).get("fragments", 1))
	var fr: Dictionary = s["fragments"]
	var have: int = int(fr.get(id, 0)) + 1
	fr[id] = have
	var learned := have >= need
	if learned:
		learn(s, id, out)
		s["stats"]["discoveries"] = int(s["stats"]["discoveries"]) + 1
		s["journal"].append({"key": "scan", "recipe": id, "t": s["time"], "result": "success"})
	return {"learned": learned, "have": have, "need": need}
