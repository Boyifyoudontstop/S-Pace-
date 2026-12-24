extends RefCounted
## The rules of the capsule: what is broken, what is fitted, whether the cabin holds air and warmth, and what is docked.
## State: s.sys.capsule.ships[crew id] = {pos, rot, vel, hull 0..100, air 0..100 (cabin), temp (dial, 50 is right), hatch {port: open},
## fit [ids], faults {id: work done 0..1} (gone when mended), lamp, assist, joined {port: {kind: "ship"|"hab", id, port, open, air}}}
const FT = preload("res://scripts/voyage/capsule/fits.gd")
const V = preload("res://scripts/voyage/voyage.gd")
const FAULTS := ["fan", "valve", "cable", "glass"]
const FILL := 0.04             ## air from the hold per 1% of cabin: 4 for a whole cabin
const FILL_RATE := 9.0         ## % per second with the fan running, a quarter of that without
const VENT_RATE := 55.0        ## % per second through an open hatch
const BREATHABLE := 30.0       ## % of cabin pressure
const HEAT_UNIT := 10.0        ## degrees one unit of stored warmth gives the cabin
const LAMP := 0.010            ## charge per second
const ARC := 0.028
const FAN := 0.003
const SAFE_SPEED := 2.0        ## m/s: bumps below this only make a noise
const HARD_KNOCK := 6.0        ## m/s: bumps above this break something inside
const LEAK_BELOW := 35.0       ## hull
const PATCH := 20.0
const MENDED := {
	"fan": "Air is moving! I had begun to taste the wallpaper.",
	"valve": "Warmth in the pipes. Do keep your mittens on for now.",
	"cable": "Oh! There I am. Lamp, dials, everything. Thank you.",
	"glass": "That needle tells the truth again. I shall try to do the same.",
}
const BROKE := {
	"fan": "That knock jammed the fan. The air will go stale.",
	"valve": "The warmth valve has iced shut. Rub it, then turn it.",
	"cable": "A plug has come loose. I can hardly see.",
	"glass": "A dial has cracked. Don't trust the propellant needle.",
}

func new_state(s: Dictionary) -> Dictionary:
	var d := {"ships": {}}
	for id in s["crew"]:
		_add_ship(s, d, str(id))
	return d

func _add_ship(s: Dictionary, d: Dictionary, id: String) -> void:
	var n: int = d["ships"].size()
	var pos := Vector3.ZERO
	if n > 0:   # everyone wakes alone, out of sight of the others
		pos = Vector3.FORWARD.rotated(Vector3.UP, TAU * (n * 0.382 + 0.1 * V.roll(s, "wake"))) * (420.0 + 90.0 * n)
		pos.y = lerpf(-60.0, 60.0, V.roll(s, "wake_y"))
	d["ships"][id] = {"pos": _a(pos), "rot": [0.0, 0.0, 0.0, 1.0], "vel": [0.0, 0.0, 0.0], "hull": 64.0, "air": 72.0, "temp": 24.0,
		"hatch": {"0": false}, "fit": [], "faults": {"fan": 0.0, "valve": 0.0, "cable": 0.0, "glass": 0.0}, "lamp": true, "assist": true,
		"joined": {}, "iced": 0.0}

static func _a(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

static func ports_of(ship: Dictionary) -> Array:
	return ["0", "1"] if ship["fit"].has("second_port") else ["0"]

## Is this hatch open to nothing?
static func to_space(ship: Dictionary, port: String) -> bool:
	return bool(ship["hatch"].get(port, false)) and not ship["joined"].has(port)

static func venting(ship: Dictionary) -> bool:
	for p in ship["hatch"]:
		if to_space(ship, p):
			return true
	return false

## Per second, for the one hold: what the hulls take (-) and give (+). If the core part wants to do this sum itself it can set
## s.flags.core_does_hulls = true, and call this.
static func rates(s: Dictionary, sun: float) -> Dictionary:
	var r := {"air": 0.0, "heat": 0.0, "charge": 0.0}
	for id in s["sys"]["capsule"]["ships"]:
		var ship: Dictionary = s["sys"]["capsule"]["ships"][id]
		var wired: bool = not ship["faults"].has("cable")
		if wired:
			r["charge"] += FT.solar(sun, ship["fit"])
			if ship["lamp"]:
				r["charge"] -= ARC if ship["fit"].has("arc_lamp") else LAMP
			if not ship["faults"].has("fan"):
				r["charge"] -= FAN
		if ship["faults"].has("fan"):
			r["air"] -= 0.006   # stale air has to be thrown away
		if float(ship["hull"]) < LEAK_BELOW and float(ship["air"]) > 1.0:
			r["air"] -= 0.0008 * (LEAK_BELOW - float(ship["hull"]))
		if _heats(s, ship) and float(ship["temp"]) >= FT.COMFORT - 1.0:
			r["heat"] += minf(0.0, FT.heat_flow(FT.COMFORT, sun, ship["fit"])) / HEAT_UNIT
	return r

static func _heats(s: Dictionary, ship: Dictionary) -> bool:
	return not ship["faults"].has("valve") and float(s["res"].get("heat", 0.0)) > 0.0 and not venting(ship)

func _sun(s: Dictionary) -> float:
	if _suns.is_empty():
		_suns = V.table("regions")
	var here := float(_suns.get(s["region"], {}).get("sun", 0.02))
	if not s["leg"].is_empty() and s["leg"].has("sun"):
		return float(s["leg"]["sun"])
	return here
var _suns := {}

func tick(s: Dictionary, dt: float, out: Array) -> void:
	var me: Dictionary = s["sys"]["capsule"]
	for id in s["crew"]:
		if not me["ships"].has(id):
			_add_ship(s, me, str(id))
	var sun := _sun(s)
	var r := rates(s, sun)
	if not s["flags"].get("core_does_hulls", false):
		for k in ["air", "charge", "heat"]:
			if float(r[k]) != 0.0 and (float(r[k]) > 0.0 or float(s["res"].get(k, 0.0)) > 0.0):
				V.add_res(s, k, float(r[k]) * dt)
	var room := 0.0
	for id in me["ships"]:
		var ship: Dictionary = me["ships"][id]
		room += FT.tank(ship["fit"])
		_air(s, id, ship, dt, out)
		_warmth(s, id, ship, sun, dt, out)
	_share(me["ships"], dt)
	if float(s["res"].get("propellant", 0.0)) > room:
		s["res"]["propellant"] = room

func _air(s: Dictionary, id: String, ship: Dictionary, dt: float, out: Array) -> void:
	var before := float(ship["air"])
	if venting(ship):
		ship["air"] = maxf(0.0, before - VENT_RATE * dt)
	elif before < 100.0:
		var rate := FILL_RATE * (0.25 if ship["faults"].has("fan") else 1.0)
		var up := minf(minf(rate * dt, 100.0 - before), float(s["res"].get("air", 0.0)) / FILL)
		if up > 0.0:
			V.add_res(s, "air", -up * FILL)
			ship["air"] = before + up
	if before < BREATHABLE and float(ship["air"]) >= BREATHABLE:
		out.append({"type": "capsule_air", "ship": id, "ok": true})
	elif before >= BREATHABLE and float(ship["air"]) < BREATHABLE:
		out.append({"type": "capsule_air", "ship": id, "ok": false})

func _warmth(s: Dictionary, id: String, ship: Dictionary, sun: float, dt: float, out: Array) -> void:
	var t := float(ship["temp"])
	t += FT.heat_flow(t, sun, ship["fit"]) * dt * (5.0 if venting(ship) else 1.0)
	if t < FT.COMFORT and _heats(s, ship):
		var warm := minf(FT.COMFORT - t, 0.6 * dt)
		if t < FT.COMFORT - 1.0:   # climbing back up costs extra; holding steady is already in rates()
			warm = minf(warm, float(s["res"]["heat"]) * HEAT_UNIT)
			V.add_res(s, "heat", -warm / HEAT_UNIT)
		t += warm
	ship["temp"] = clampf(t, -60.0, 140.0)
	# a cold pipe freezes, slowly
	if t < 2.0 and not ship["faults"].has("valve"):
		ship["iced"] = float(ship["iced"]) + dt
		if float(ship["iced"]) > 150.0:
			_break(id, ship, "valve", out)
	else:
		ship["iced"] = 0.0

## Rooms joined by two open hatches become one room.
func _share(ships: Dictionary, dt: float) -> void:
	for id in ships:
		var ship: Dictionary = ships[id]
		for p in ship["joined"]:
			var j: Dictionary = ship["joined"][p]
			if not ship["hatch"].get(p, false):
				continue
			if j["kind"] == "ship":
				if not ships.has(j["id"]) or str(id) > str(j["id"]):   # each pair once
					continue
				var o: Dictionary = ships[j["id"]]
				if o["hatch"].get(j["port"], false):
					var mid := (float(ship["air"]) + float(o["air"])) * 0.5
					var warm := (float(ship["temp"]) + float(o["temp"])) * 0.5
					var k := minf(1.0, dt * 1.5)
					ship["air"] = lerpf(float(ship["air"]), mid, k)
					o["air"] = lerpf(float(o["air"]), mid, k)
					ship["temp"] = lerpf(float(ship["temp"]), warm, k * 0.2)
					o["temp"] = lerpf(float(o["temp"]), warm, k * 0.2)
			elif j.get("open", false):   # the hab keeps its own books: it tells us its air with capsule.neighbour
				ship["air"] = lerpf(float(ship["air"]), float(j.get("air", 0.0)), minf(1.0, dt * 1.5))

func _break(id: String, ship: Dictionary, what: String, out: Array) -> void:
	ship["faults"][what] = 0.0
	ship["iced"] = 0.0
	out.append({"type": "capsule_fault", "ship": id, "id": what})
	out.append({"type": "log", "who": "COMPUTER", "text": BROKE[what]})

func act(s: Dictionary, action: String, args: Dictionary, who: String, out: Array) -> Dictionary:
	var ships: Dictionary = s["sys"]["capsule"]["ships"]
	var id := str(args.get("ship", who))
	if not ships.has(id):
		return _no("There is no such capsule.")
	var ship: Dictionary = ships[id]
	match action:
		"pose":
			for k in ["pos", "rot", "vel"]:
				if args.get(k) is Array and args[k].size() == ship[k].size():
					ship[k] = args[k].duplicate()
			return _ok()
		"burn":
			var prop := maxf(0.0, float(args.get("prop", 0.0)))
			var air := maxf(0.0, float(args.get("air", 0.0)))
			var had := float(s["res"].get("propellant", 0.0)) + 0.0001 >= prop and float(s["res"].get("air", 0.0)) + 0.0001 >= air
			var was := float(s["res"].get("propellant", 0.0))
			V.add_res(s, "propellant", -prop)
			V.add_res(s, "air", -air)
			if was > 10.0 and float(s["res"]["propellant"]) <= 10.0:
				out.append(_say("Propellant is low. Drifting is free, if you have the nerve."))
			elif was > 0.0 and float(s["res"]["propellant"]) <= 0.0:
				out.append(_say("Tanks dry. The jets can sip our air instead. Small sips, please."))
			return _ok() if had else _no("Not enough left.")
		"lamp", "assist":
			ship[action] = bool(args.get("on", not ship[action]))
			if action == "assist":
				out.append(_say("I'll help with the braking." if ship["assist"] else "Hands off. What you start, you must stop."))
			return _ok()
		"hatch": return _hatch(id, ship, args, out)
		"fix": return _fix(id, ship, args, out)
		"spark":
			V.add_res(s, "charge", -0.3)
			return _ok()
		"fit": return _fit(s, id, ship, args, out)
		"unfit": return _unfit(s, id, ship, args, out)
		"hit": return _hit(s, id, ship, args, out)
		"patch":
			if float(ship["hull"]) >= 99.0:
				return _no("The hull is sound.")
			if not V.spend(s, {"scrap": 1}):
				return _no("A patch needs 1 scrap.")
			ship["hull"] = minf(100.0, float(ship["hull"]) + PATCH)
			out.append({"type": "capsule_patch", "ship": id})
			return _ok("Patched. It isn't pretty.")
		"dock": return _dock(ships, id, ship, args, out)
		"undock": return _undock(ships, id, ship, args, out)
		"neighbour":
			var p := str(args.get("port", "0"))
			if not ship["joined"].has(p) or ship["joined"][p]["kind"] != "hab":
				return _no("Nothing is joined there.")
			ship["joined"][p]["open"] = bool(args.get("open", false))
			ship["joined"][p]["air"] = clampf(float(args.get("air", 0.0)), 0.0, 100.0)
			return {"ok": true, "msg": "", "open": ship["hatch"].get(p, false), "air": ship["air"]}
	return _no("The capsule doesn't know how to do that.")

func _ok(msg: String = "") -> Dictionary:
	return {"ok": true, "msg": msg}

func _no(msg: String) -> Dictionary:
	return {"ok": false, "msg": msg}

func _say(t: String) -> Dictionary:
	return {"type": "log", "who": "COMPUTER", "text": t}

func _hatch(id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var p := str(args.get("port", "0"))
	if not ports_of(ship).has(p):
		return _no("There is no door there.")
	var open := bool(args.get("open", not ship["hatch"].get(p, false)))
	if open == bool(ship["hatch"].get(p, false)):
		return _ok()
	ship["hatch"][p] = open
	out.append({"type": "capsule_hatch", "ship": id, "port": p, "open": open, "rush": float(ship["air"]) / 100.0 if to_space(ship, p) else 0.0})
	return _ok()

func _fix(id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var f := str(args.get("id", ""))
	if not ship["faults"].has(f):
		return _no("That isn't broken.")
	var w := clampf(float(args.get("work", 0.0)), 0.0, 1.0)
	ship["faults"][f] = maxf(float(ship["faults"][f]), w)
	if float(ship["faults"][f]) < 0.999:
		return _ok()
	ship["faults"].erase(f)
	out.append({"type": "capsule_fixed", "ship": id, "id": f})
	out.append(_say(MENDED[f]))
	return {"ok": true, "msg": "", "done": true}

func _fit(s: Dictionary, id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var f := str(args.get("id", ""))
	if not FT.ALL.has(f):
		return _no("Nothing like that fits.")
	var d: Dictionary = FT.ALL[f]
	if ship["fit"].has(f):
		return _no("It is already fitted.")
	if not s["known"].has(d["known"]):
		return _no("Nobody has worked out how to make one.")
	if not V.spend(s, d["costs"]):
		return _no("Needs " + costs_text(d["costs"]) + ".")
	ship["fit"].append(f)
	if f == "second_port":
		ship["hatch"]["1"] = false
	out.append({"type": "capsule_fit", "ship": id, "id": f, "on": true})
	out.append(_say(d["on"]))
	return _ok()

func _unfit(s: Dictionary, id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var f := str(args.get("id", ""))
	if not ship["fit"].has(f):
		return _no("It isn't fitted.")
	if f == "second_port":
		if ship["joined"].has("1"):
			return _no("Something is docked there.")
		if ship["hatch"].get("1", false):
			return _no("Shut its hatch first.")
	if f == "big_tanks":
		var room := -FT.TANK_BIG
		for o in s["sys"]["capsule"]["ships"].values():
			room += FT.tank(o["fit"])
		if float(s["res"].get("propellant", 0.0)) > room:
			return _no("They are too full to take off.")
	ship["fit"].erase(f)
	if f == "second_port":
		ship["hatch"].erase("1")
	for m in FT.ALL[f]["costs"]:   # bolts get lost
		V.add_res(s, m, floorf(float(FT.ALL[f]["costs"][m]) * 0.75))
	out.append({"type": "capsule_fit", "ship": id, "id": f, "on": false})
	out.append(_say(FT.ALL[f]["off"]))
	return _ok()

static func costs_text(costs: Dictionary) -> String:
	var parts: Array[String] = []
	var names: Dictionary = V.table("supplies").get("materials", {})
	for m in costs:
		parts.append("%d %s" % [int(costs[m]), names.get(m, m)])
	return ", ".join(parts)

func _hit(s: Dictionary, id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var v := float(args.get("speed", 0.0))
	if v <= SAFE_SPEED:
		return {"ok": true, "msg": "", "damage": 0.0}
	var dmg := 1.3 * pow(v - SAFE_SPEED, 1.4) * pow(FT.mass(s["res"], ship["fit"]) / 2000.0, 0.3)
	var was := float(ship["hull"])
	ship["hull"] = maxf(2.0, was - dmg)
	out.append({"type": "capsule_hit", "ship": id, "damage": dmg, "speed": v})
	if was >= LEAK_BELOW and float(ship["hull"]) < LEAK_BELOW:
		out.append(_say("We are leaking. A little scrap over the dent would be welcome."))
	if v >= HARD_KNOCK:
		var whole := FAULTS.filter(func(f: String) -> bool: return not ship["faults"].has(f) and f != "valve")
		if not whole.is_empty():
			_break(id, ship, whole[mini(int(V.roll(s, "knock") * whole.size()), whole.size() - 1)], out)
	return {"ok": true, "msg": "", "damage": dmg}

func _dock(ships: Dictionary, id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var p := str(args.get("port", "0"))
	var to: Dictionary = args.get("to", {})
	if not ports_of(ship).has(p) or to.is_empty():
		return _no("There is no port there.")
	if ship["joined"].has(p):
		return _no("That port is taken.")
	var kind := str(to.get("kind", "hab"))
	var oid := str(to.get("id", ""))
	var op := str(to.get("port", "0"))
	if kind == "ship":
		if oid == id or not ships.has(oid) or not ports_of(ships[oid]).has(op):
			return _no("There is no port there.")
		var o: Dictionary = ships[oid]
		if o["joined"].has(op):
			return _no("That port is taken.")
		for j in ship["joined"].values():
			if j["kind"] == "ship" and str(j["id"]) == oid:
				return _no("We are already joined.")
		o["joined"][op] = {"kind": "ship", "id": id, "port": p}
	else:
		for other in ships.values():
			for j in other["joined"].values():
				if j["kind"] == "hab" and j["id"] == oid and j["port"] == op:
					return _no("That port is taken.")
	ship["joined"][p] = {"kind": kind, "id": oid, "port": op}
	if kind == "hab":
		ship["joined"][p]["open"] = bool(to.get("open", false))
		ship["joined"][p]["air"] = float(to.get("air", 0.0))
	ship["vel"] = [0.0, 0.0, 0.0]
	out.append({"type": "capsule_dock", "ship": id, "port": p, "to": {"kind": kind, "id": oid, "port": op}})
	out.append(_say("Clunk. How do you do."))
	return _ok()

func _undock(ships: Dictionary, id: String, ship: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var p := str(args.get("port", "0"))
	if not ship["joined"].has(p):
		return _no("Nothing is joined there.")
	var j: Dictionary = ship["joined"][p]
	var theirs_open: bool = ships[j["id"]]["hatch"].get(j["port"], false) if j["kind"] == "ship" and ships.has(j["id"]) else false
	if ship["hatch"].get(p, false) or theirs_open:
		return _no("Shut both hatches first. I insist.")
	ship["joined"].erase(p)
	if j["kind"] == "ship" and ships.has(j["id"]):
		ships[j["id"]]["joined"].erase(j["port"])
	out.append({"type": "capsule_undock", "ship": id, "port": p, "to": {"kind": j["kind"], "id": j["id"], "port": j["port"]}})
	return _ok("Off we go.")

## A new stop: habs stay behind, and the capsules arrive side by side near the origin. Joined capsules stay joined.
func region_changed(s: Dictionary, _region: String, _out: Array) -> void:
	if float(s["time"]) <= 0.0:
		return   # the very first morning: everyone is where they woke
	var ships: Dictionary = s["sys"]["capsule"]["ships"]
	var n := 0
	for id in ships:
		var ship: Dictionary = ships[id]
		for p in ship["joined"].keys():
			if ship["joined"][p]["kind"] == "hab":
				ship["joined"].erase(p)
				ship["hatch"][p] = false   # we did not fly here with the door open
		ship["pos"] = [n * 14.0, 0.0, 0.0]
		ship["rot"] = [0.0, 0.0, 0.0, 1.0]
		ship["vel"] = [0.0, 0.0, 0.0]
		n += 1
