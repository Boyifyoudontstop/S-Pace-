extends RefCounted
## Renderer-agnostic simulation core. Owns one state Dictionary; `step(dt)` advances it.
## Output events (log lines, event warnings, failures...) accumulate in `out`; drain with `drain()`.
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const LS = preload("res://scripts/sim/life_support.gd")
const HY = preload("res://scripts/sim/hydroponics.gd")
const SH = preload("res://scripts/sim/shields.gd")
const CR = preload("res://scripts/sim/crafting.gd")
const MN = preload("res://scripts/sim/mining.gd")
const ED = preload("res://scripts/sim/event_director.gd")
const SM = preload("res://scripts/sim/story_manager.gd")

const MAX_SUBSTEP := 1.0

var s: Dictionary = {}
var out: Array = []
var _story_acc := 0.0

func _init(difficulty: float = 1.0, seed_: int = 1, crew_ids: Array = [1]) -> void:
	s = SS.new_game(difficulty, seed_, crew_ids)

func drain() -> Array:
	var o: Array = out
	out = []
	return o

func step(dt: float) -> void:
	while dt > 0.0 and s["failed"] == "":
		var h: float = minf(dt, MAX_SUBSTEP)
		dt -= h
		_substep(h)

func _substep(dt: float) -> void:
	s["time"] = float(s["time"]) + dt
	ED.tick(s, dt, out)
	LS.power_tick(s, dt)
	CR.tick(s, dt, out)
	HY.tick(s, dt, out)
	SH.tick(s, dt)
	LS.atmosphere_tick(s, dt)
	LS.vitals_tick(s, dt, out)
	if float(s["hull"]) <= 0.0:
		SS.fail(s, "hull failure", out)
	_story_acc += dt
	if _story_acc >= 1.0:
		_story_acc = 0.0
		SM.tick(s, out)

## Single entry point for player actions (local or from a remote peer on the host).
func do_action(action: String, args: Dictionary = {}, who: String = "1") -> Dictionary:
	if s["failed"] != "":
		return {"ok": false, "msg": "game over"}
	match action:
		"mine": return MN.mine(s, str(args.get("debris", "")), out)
		"craft": return CR.craft(s, str(args.get("recipe", "")), out)
		"experiment": return CR.experiment(s, args.get("items", []), out)
		"use_item": return CR.use_item(s, str(args.get("item", "")))
		"build": return build(str(args.get("module", "")))
		"repair": return repair(str(args.get("module", "")))
		"toggle": return toggle(str(args.get("module", "")), bool(args.get("on", true)))
		"plant": return {"ok": HY.plant(s, int(args.get("plot", -1)), str(args.get("crop", "")))}
		"harvest":
			var y: Dictionary = HY.harvest(s, int(args.get("plot", -1)))
			return {"ok": not y.is_empty(), "yields": y}
		"scan": return scan(int(args.get("wreck", -1)), str(args.get("bp", "")))
		"suit_refill": return suit_refill(float(args.get("o2", 0.0)), float(args.get("prop", 0.0)))
		"suit_take": return suit_take(str(args.get("item", "")), int(args.get("n", 1)))
		"suit_give": return suit_give(args.get("items", {}))
		"blackout": return blackout(who)
		"eva_flag": return eva_flag(str(args.get("flag", "")))
		"choose": return SM.choose(s, str(args.get("option", "")), out)
		_: return ED.counter(s, action, who, out)

func build(id: String) -> Dictionary:
	var def: Dictionary = SD.modules().get(id, {})
	if def.is_empty():
		return {"ok": false, "msg": "unknown module"}
	for r in def.get("requires", []):
		if not SS.is_built(s, r):
			return {"ok": false, "msg": "requires " + str(r)}
	var lv: int = SS.mod_level(s, id)
	if lv >= int(def["max_level"]):
		return {"ok": false, "msg": "max level"}
	var mult: float = pow(float(def.get("upgrade_mult", 1.5)), lv)
	if not SS.spend(s, def["cost"], mult):
		return {"ok": false, "msg": "missing materials"}
	if lv == 0:
		s["modules"][id] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
	else:
		s["modules"][id]["level"] = lv + 1
	out.append({"type": "module_changed", "id": id, "level": lv + 1})
	return {"ok": true, "msg": "built " + str(def["name"])}

func repair(id: String) -> Dictionary:
	if not SS.is_built(s, id):
		return {"ok": false, "msg": "not built"}
	var m: Dictionary = s["modules"][id]
	var cost: float = ceilf((1.0 - float(m["cond"])) * 5.0)
	if cost <= 0.0:
		return {"ok": false, "msg": "already pristine"}
	if not SS.spend(s, {"metal": cost}):
		return {"ok": false, "msg": "need %d metal" % int(cost)}
	m["cond"] = 1.0
	out.append({"type": "module_changed", "id": id, "level": m["level"]})
	return {"ok": true, "msg": "repaired"}

func toggle(id: String, on: bool) -> Dictionary:
	if not SS.is_built(s, id):
		return {"ok": false, "msg": "not built"}
	s["modules"][id]["on"] = on
	if id == "shield_generator":
		SH.set_on(s, on)
	return {"ok": true}

func trigger_event(id: String, skip_warning: bool = false) -> int:
	return ED.trigger(s, id, out, skip_warning)

func to_dict() -> Dictionary:
	return SS.to_dict(s)

func load_dict(d: Dictionary) -> void:
	s = SS.from_dict(d)

func hud_summary() -> Dictionary:
	var crew: float = 0.0
	for id in s["crew"]:
		crew = maxf(crew, float(s["crew"][id]["health"]))
	return {"o2": SS.get_res(s, "o2"), "o2_cap": SS.cap(s, "o2"), "co2": SS.get_res(s, "co2"),
		"power": SS.get_res(s, "power"), "power_cap": SS.cap(s, "power"), "power_net": float(s["power_gen"]) - float(s["power_use"]),
		"food": SS.get_res(s, "food"), "water": SS.get_res(s, "water"), "hull": s["hull"], "temp": s["temp"],
		"shield": s["shield"]["charge"], "shield_max": s["shield"]["max"], "act": s["act"], "failed": s["failed"]}

# ---------------------------------------------------------------- EVA / suit (data/eva.json)

## Scanner: reveals one blueprint fragment from a wreck (each wreck index only once, shared by all crew).
func scan(wreck: int, bp: String) -> Dictionary:
	if wreck < 0 or CR.recipe(bp).is_empty():
		return {"ok": false, "msg": "nothing to learn"}
	if s["scanned"].has(wreck):
		return {"ok": false, "msg": "already scanned"}
	s["scanned"].append(wreck)
	s["stats"]["scans"] = int(s["stats"].get("scans", 0)) + 1
	var r: Dictionary = CR.add_fragment(s, bp, out)
	if r.get("learned", false):
		out.append({"type": "discovered", "recipe": bp, "msg": "Blueprint recovered: " + str(CR.recipe(bp)["name"])})
		SS.add_log(s, "LOG", "Scanner reassembled a blueprint: %s." % CR.recipe(bp)["name"], out)
	return {"ok": true, "bp": bp, "learned": r.get("learned", false), "have": r.get("have", 0), "need": r.get("need", 0), "known": r.get("known", false)}

## The airlock tops up the suit: costs station O2 (0.5 per suit unit) and a little power (compressors).
func suit_refill(o2_units: float, prop_units: float) -> Dictionary:
	var eva: Dictionary = SD.eva().get("suit", {})
	var o2_cost: float = float(eva.get("refill_o2_cost", 0.5))
	var p_cost: float = float(eva.get("refill_power_cost", 0.08))
	var give_o2: float = clampf(o2_units, 0.0, maxf(0.0, (SS.get_res(s, "o2") - 5.0) / maxf(o2_cost, 0.001)))
	SS.add_res(s, "o2", -give_o2 * o2_cost)
	var give_p: float = clampf(prop_units, 0.0, SS.get_res(s, "power") / maxf(p_cost, 0.001))
	SS.add_res(s, "power", -give_p * p_cost)
	return {"ok": true, "o2": give_o2, "prop": give_p, "short": give_o2 + 0.01 < o2_units or give_p + 0.01 < prop_units}

func suit_take(item: String, n: int) -> Dictionary:
	var have: int = int(SS.get_res(s, item))
	var k: int = clampi(n, 0, have)
	if k > 0:
		SS.spend(s, {item: float(k)})
	return {"ok": true, "item": item, "n": k}

func suit_give(items: Dictionary) -> Dictionary:
	for k in items:
		if str(k) in ["o2_canister", "prop_canister"]:
			SS.add_res(s, str(k), float(items[k]))
	return {"ok": true}

## The suit gave out: crew is hauled back to the airlock. Costs a little health and the crew's carried cargo (client side).
func blackout(who: String) -> Dictionary:
	s["stats"]["blackouts"] = int(s["stats"].get("blackouts", 0)) + 1
	if s["crew"].has(who):
		s["crew"][who]["health"] = maxf(10.0, float(s["crew"][who]["health"]) - 15.0)
	SS.add_log(s, "STATION", "Suit telemetry lost. Recovery drone towed you back to the airlock. Cargo not recovered. Please breathe.", out)
	return {"ok": true}

func eva_flag(flag: String) -> Dictionary:
	if flag.begins_with("eva_"):
		s["flags"][flag] = true
		if flag == "eva_out":
			s["stats"]["evas"] = int(s["stats"].get("evas", 0)) + 1
		return {"ok": true}
	return {"ok": false}
