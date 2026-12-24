extends RefCounted
## The life-support clock of the shared hold, and the journey from stop to stop. Contract: docs/voyage.md.
## Actions: core.wake, .radiator{open}, .valve{id,times}, .crank, .aboard{aboard}, .hurt{amount,cause}, .join{id},
## .set_mod{source,name,value}, .pack{leave|take: {id: n}}, .depart, .choose{choice}, .sleep{on}, .arrive, .remember{kind,text}.
## The static functions only read (rates, checks, forecast...), so views may use them freely.
const Passage = preload("res://scripts/voyage/core/passage.gd")

const DAY := 1200.0              ## seconds of play in a day at a stop
const INTRO_MAX := 60.0          ## the clock waits for core.wake, but not longer than this
const DOWN_TIME := 6.0           ## seconds in the dark after the line reels someone in
const RESCUE_TIME := 600.0       ## half a day lost
const FLASK := {"air": 12.0, "water": 2.0, "food": 1.0, "heat": 12.0, "charge": 8.0}   ## the emergency locker, per head
const CAPSULE_MASS := 100.0
const STANDARD_LOAD := 60.0      ## the load a stop's propellant figure is quoted for
const LIFT_LIMIT := 260.0        ## cargo mass one capsule can carry at all
const LEG_X := {"air": 4.0, "water": 6.0, "food": 10.0, "heat": 3.0, "charge": 3.0, "dose": 3.0}   ## supplies run faster on a leg
const SLEEP_X := 4.0
const BRAKE_WAIT := 30.0         ## the computer lights the engine itself after this
const COLD := 3.0                ## cabin degrees C at which cold begins to harm
const HOT := 37.0
const DOSE_HARM := 60.0
const WALL_WATER := 20.0         ## this much water per head halves radiation

static var _regions: Dictionary = {}
static var _supplies: Dictionary = {}

static func regions() -> Dictionary:
	if _regions.is_empty():
		_regions = Voyage.table("regions")
	return _regions

static func supplies() -> Dictionary:
	if _supplies.is_empty():
		_supplies = Voyage.table("supplies")
	return _supplies

static func region(s: Dictionary, id: String = "") -> Dictionary:
	return regions().get(id if id != "" else str(s["region"]), {})

static func heads(s: Dictionary) -> int:
	return maxi(1, s["crew"].size())

static func amount(s: Dictionary, id: String) -> float:
	return float(s["res"].get(id, 0.0))

# ---- state ----
func new_state(s: Dictionary) -> Dictionary:
	var c := {"awake": false, "waited": 0.0, "radiator": true, "temp": 8.0, "dose": 0.0, "days": 0.0, "warn": {}, "mods": {}, "joined": [],
		"out": {}, "loose": {}, "seen": {}, "down": {}, "cranked": {}, "caches": {}, "met": [], "base": 0, "rescues": 0, "valves": 0,
		"journal": [], "memories": [], "ended": false, "ending": {}}
	if float(s["time"]) <= 0.0:
		for id in s["crew"]:
			_share(s, c, str(id))
	c["base"] = s["obs"].size() + s["known"].size()
	return c

## One capsule's own stores, once per crew member.
func _share(s: Dictionary, c: Dictionary, id: String) -> void:
	if c["joined"].has(id):
		return
	c["joined"].append(id)
	var st: Dictionary = supplies()["start"]
	for r in st:
		Voyage.add_res(s, r, float(st[r]))

# ---- reading the state ----
## Other parts improve life support by naming a multiplier: solar, insulation, radiator, air, water, food, shield, engine, tank.
static func mod(s: Dictionary, name: String) -> float:
	var m := 1.0
	var mods: Dictionary = s["sys"]["core"]["mods"]
	for src in mods:
		m *= float(mods[src].get(name, 1.0))
	return maxf(m, 0.01)

static func cap(s: Dictionary, id: String) -> float:
	var caps: Dictionary = supplies()["cap"]
	return float(caps[id]) * heads(s) * mod(s, "tank") if caps.has(id) else INF

static func leg_part(s: Dictionary) -> float:
	var l: Dictionary = s["leg"]
	return 0.0 if l.is_empty() else clampf(float(l["t"]) / maxf(float(l["secs"]), 1.0), 0.0, 1.0)

static func sun_now(s: Dictionary) -> float:
	var l: Dictionary = s["leg"]
	if l.is_empty():
		return float(region(s).get("sun", 0.02))
	return lerpf(float(region(s, str(l["from"]))["sun"]), float(region(s, str(l["to"]))["sun"]), leg_part(s))

## Net change of each supply per second at a stop. On a leg multiply by LEG_X.
static func rates(s: Dictionary, sun: float = -1.0) -> Dictionary:
	var c: Dictionary = s["sys"]["core"]
	if sun < 0.0:
		sun = sun_now(s)
	var n := float(heads(s))
	var iso := minf(amount(s, "isotope"), 6.0 * n)
	var powered := amount(s, "charge") > 0.0
	var open: bool = c["radiator"]
	var heat := 0.10 * sun * n + 0.004 * n + 0.010 * iso - 0.030 * n / mod(s, "insulation")
	if open:
		heat -= 0.075 * n * clampf(amount(s, "heat") / (40.0 * n), 0.25, 1.0) * mod(s, "radiator") * (1.0 if powered else 0.4)
	return {
		"air": -0.04 * n / mod(s, "air") * (1.0 if powered else 1.6),
		"water": -0.006 * n / mod(s, "water"),
		"food": -0.0015 * n / mod(s, "food"),
		"heat": heat,
		"charge": 0.12 * sun * n * mod(s, "solar") + 0.004 * iso - (0.015 + (0.01 if open else 0.0)) * n,
	}

static func dose_rate(s: Dictionary) -> float:
	var l: Dictionary = s["leg"]
	var r := float(region(s).get("radiation", 0.0))
	if not l.is_empty():
		r = lerpf(float(region(s, str(l["from"]))["radiation"]), float(region(s, str(l["to"]))["radiation"]), leg_part(s)) * 0.4
	if amount(s, "water") >= WALL_WATER * heads(s):
		r *= 0.5
	return r / mod(s, "shield") - 0.012

static func cabin_target(heat: float, n: float) -> float:
	var h := heat / n
	if h < 20.0:
		return lerpf(-25.0, 19.0, h / 20.0)
	return 19.0 + (h - 20.0) * 0.06 if h < 70.0 else lerpf(22.0, 50.0, (h - 70.0) / 45.0)

static func cargo_mass(s: Dictionary) -> float:
	var kg: Dictionary = supplies()["mass"]
	var m := 0.0
	for id in s["res"]:
		m += float(s["res"][id]) * float(kg.get(id, 1.0))
	return m

## Propellant to leave this stop with the hold as it is: heavier wants more.
static func burn_needed(s: Dictionary) -> float:
	var n := float(heads(s))
	var k := (CAPSULE_MASS * n + cargo_mass(s)) / (CAPSULE_MASS + STANDARD_LOAD)
	return ceilf(float(region(s).get("propellant", 0.0)) * k / mod(s, "engine"))

## What the next passage will use up (positive numbers), with a tenth to spare.
static func forecast(s: Dictionary) -> Dictionary:
	var here := region(s)
	if str(here.get("next", "")) == "":
		return {}
	var r := rates(s, (float(here["sun"]) + float(region(s, str(here["next"]))["sun"])) * 0.5)
	var out := {}
	for id in r:
		out[id] = maxf(0.0, -float(r[id]) * float(LEG_X[id]) * float(here["secs"]) * 1.1)
	return out

static func learned_here(s: Dictionary) -> int:
	return maxi(0, s["obs"].size() + s["known"].size() - int(s["sys"]["core"]["base"]))

## Everything asked before leaving: [{id, ok, must, text}].
static func checks(s: Dictionary) -> Array:
	var here := region(s)
	var out: Array = []
	if str(here.get("next", "")) == "":
		return out
	var burn := burn_needed(s)
	out.append({"id": "propellant", "must": true, "ok": amount(s, "propellant") >= burn,
		"text": "Propellant for this load: %d of %d" % [int(amount(s, "propellant")), int(burn)]})
	var want := int(here["learn"])
	out.append({"id": "learn", "must": true, "ok": learned_here(s) >= want, "text": "Things learned here: %d of %d" % [mini(learned_here(s), want), want]})
	var limit := LIFT_LIMIT * heads(s)
	out.append({"id": "mass", "must": true, "ok": cargo_mass(s) <= limit, "text": "Load: %d of %d kilos" % [int(cargo_mass(s)), int(limit)]})
	var f := forecast(s)
	for id in ["air", "water", "food", "heat", "charge"]:
		var must: bool = id in ["air", "water", "food"]
		if must or float(f[id]) > 0.5:
			out.append({"id": id, "must": must, "ok": amount(s, id) >= float(f[id]),
				"text": "%s for the passage: %d of %d" % [str(id).capitalize(), int(amount(s, id)), ceili(float(f[id]))]})
	var outside: Dictionary = s["sys"]["core"]["out"]
	out.append({"id": "aboard", "must": true, "ok": outside.is_empty(), "text": "Everyone aboard" if outside.is_empty() else "Somebody is still outside"})
	return out

# ---- the clock ----
func tick(s: Dictionary, dt: float, out: Array) -> void:
	var c: Dictionary = s["sys"]["core"]
	if c["ended"]:
		return
	if not c["awake"]:
		c["waited"] = float(c["waited"]) + dt
		if float(c["waited"]) < INTRO_MAX:
			return
		c["awake"] = true
	_watch_goods(s, c)
	_tend_fallen(s, c, dt, out)
	var l: Dictionary = s["leg"]
	var on_leg := not l.is_empty()
	if on_leg:
		if str(l["pending"]) != "":
			return   # the days wait for an answer
		if float(l["t"]) >= float(l["secs"]):
			l["wait"] = float(l["wait"]) + dt
			if float(l["wait"]) >= BRAKE_WAIT:
				_arrive(s, c)
			return
		if l["asleep"]:
			dt *= SLEEP_X
		dt = minf(dt, float(l["secs"]) - float(l["t"]))
	_use(s, c, dt, on_leg)
	_harm(s, c, dt, out)
	_warnings(s, c, on_leg, out)
	if on_leg:
		_travel(s, c, l, dt, out)
	else:
		c["days"] = float(c["days"]) + dt / DAY

func _use(s: Dictionary, c: Dictionary, dt: float, on_leg: bool) -> void:
	var r := rates(s)
	var dose := dose_rate(s)
	for id in r:
		var had := amount(s, id)
		Voyage.add_res(s, id, float(r[id]) * dt * (float(LEG_X[id]) if on_leg else 1.0))
		if had > 0.0 and amount(s, id) > cap(s, id):
			s["res"][id] = cap(s, id)
	s["res"]["propellant"] = minf(amount(s, "propellant"), cap(s, "propellant"))
	c["dose"] = clampf(float(c["dose"]) + dose * dt * (float(LEG_X["dose"]) if on_leg else 1.0), 0.0, 100.0)
	var target := cabin_target(amount(s, "heat"), float(heads(s)))
	c["temp"] = lerpf(float(c["temp"]), target, 1.0 - exp(-dt / 120.0))

## What hurts right now: {cause: health per second}. Nothing here is sudden.
static func harms(s: Dictionary) -> Dictionary:
	var c: Dictionary = s["sys"]["core"]
	var n := float(heads(s))
	var h := {}
	var air := amount(s, "air") / n
	if air < 3.0:
		h["air"] = 0.6 * (1.0 - air / 3.0)
	if amount(s, "water") <= 0.0:
		h["water"] = 0.12
	if amount(s, "food") <= 0.0:
		h["food"] = 0.06
	var t := float(c["temp"])
	if t < COLD:
		h["cold"] = clampf((COLD - t) / 20.0, 0.0, 1.2) * 0.25
	elif t > HOT:
		h["hot"] = clampf((t - HOT) / 12.0, 0.0, 1.2) * 0.25
	if float(c["dose"]) > DOSE_HARM:
		h["dose"] = (float(c["dose"]) - DOSE_HARM) / 40.0 * 0.15
	return h

func _harm(s: Dictionary, c: Dictionary, dt: float, out: Array) -> void:
	var h := harms(s)
	var sum := 0.0
	var worst := ""
	for id in h:
		sum += float(h[id])
		if worst == "" or float(h[id]) > float(h[worst]):
			worst = id
	for id in s["crew"]:
		var m: Dictionary = s["crew"][id]
		if c["down"].has(id):
			continue
		if float(m["health"]) <= 0.0:
			_fall(s, c, str(id), out)   # another part's doing: a fall, a bite
			continue
		if sum > 0.0:
			m["health"] = maxf(0.0, float(m["health"]) - sum * dt)
			m["cause"] = worst
		else:
			m["health"] = minf(100.0, float(m["health"]) + 0.05 * dt)
		if float(m["health"]) <= 0.0:
			_fall(s, c, str(id), out)

# ---- the rescue line ----
func _tend_fallen(s: Dictionary, c: Dictionary, dt: float, out: Array) -> void:
	for id in c["down"].keys():
		c["down"][id] = float(c["down"][id]) - dt
		if float(c["down"][id]) <= 0.0:
			c["down"].erase(id)
			if s["crew"].has(id):
				s["crew"][id]["alive"] = true
			out.append({"type": "revived", "who": id})

func _fall(s: Dictionary, c: Dictionary, id: String, out: Array) -> void:
	var m: Dictionary = s["crew"][id]
	var lost := {}
	var sharers := maxi(1, c["out"].size())
	if c["out"].has(id):
		for r in c["loose"]:
			var n := minf(float(c["loose"][r]) / sharers, amount(s, r))
			if n >= 0.05:
				lost[r] = n
				Voyage.add_res(s, r, -n)
			c["loose"][r] = float(c["loose"][r]) - n
	c["out"].erase(id)
	if c["out"].is_empty():
		c["loose"] = {}
	m["alive"] = false
	m["health"] = 40.0
	c["down"][id] = DOWN_TIME
	c["rescues"] = int(c["rescues"]) + 1
	if s["leg"].is_empty():   # half a day gone, and what the crew used in it
		s["time"] = float(s["time"]) + RESCUE_TIME
		c["days"] = float(c["days"]) + RESCUE_TIME / DAY
		var r2 := rates(s)
		for r in ["water", "food"]:
			Voyage.add_res(s, r, float(r2[r]) * RESCUE_TIME)
	for r in FLASK:
		s["res"][r] = maxf(amount(s, r), float(FLASK[r]) * heads(s))
	if amount(s, "heat") > 70.0 * heads(s):
		s["res"]["heat"] = 60.0 * heads(s)
	c["temp"] = clampf(float(c["temp"]), 10.0, 28.0)
	c["dose"] = minf(float(c["dose"]), 50.0)
	c["seen"] = {}
	var text := "I have you. The line has you. Half a day has gone by, and what you were carrying has gone with it." if not lost.is_empty() \
		else "I have you. You have been asleep for half a day. I opened the emergency locker. Please do not make a habit of it."
	if not s["leg"].is_empty():
		text = "You fell over. I opened the emergency locker and turned the lamp down. Please sit still a while."
	out.append({"type": "rescue", "who": id, "cause": str(m.get("cause", "")), "lost": lost, "text": text})
	_say(out, text)

## Goods taken in while somebody is outside count as carried until they are back aboard.
func _watch_goods(s: Dictionary, c: Dictionary) -> void:
	if c["out"].is_empty():
		return
	for id in supplies()["materials"]:
		var now := amount(s, id)
		var was := float(c["seen"].get(id, now))
		if now > was:
			c["loose"][id] = float(c["loose"].get(id, 0.0)) + now - was
		elif c["loose"].has(id):
			c["loose"][id] = minf(float(c["loose"][id]), now)
		c["seen"][id] = now

# ---- warnings ----
func _warnings(s: Dictionary, c: Dictionary, on_leg: bool, out: Array) -> void:
	var r := rates(s)
	var n := float(heads(s))
	var t := float(c["temp"])
	for id in ["air", "water", "food", "charge"]:
		var x := float(LEG_X[id]) if on_leg else 1.0
		var left := INF if float(r[id]) >= 0.0 else amount(s, id) / (-float(r[id]) * x)
		var a := 480.0 if id == "air" else 900.0
		_level(s, c, id, left, a, a * 0.35, out)
	var hr := float(r["heat"]) * (float(LEG_X["heat"]) if on_leg else 1.0)
	var cold_left := INF if hr >= 0.0 or amount(s, "heat") > 26.0 * n else maxf(0.0, amount(s, "heat") - 8.0 * n) / -hr
	_level(s, c, "cold", minf(cold_left, 0.0 if t < COLD + 4.0 and hr < 0.0 else INF), 300.0, 60.0, out)
	var hot_left := INF if hr <= 0.0 else maxf(0.0, 90.0 * n - amount(s, "heat")) / hr
	if t > HOT - 4.0:
		hot_left = 0.0
	_level(s, c, "hot", hot_left if amount(s, "heat") > 60.0 * n else INF, 600.0, 120.0, out)
	_level(s, c, "dose", DOSE_HARM - float(c["dose"]), 30.0, 10.0, out)

func _level(s: Dictionary, c: Dictionary, id: String, v: float, first: float, second: float, out: Array) -> void:
	var was := int(c["warn"].get(id, 0))
	var now := 2 if v < second else (1 if v < first else 0)
	if now < was and v < (second if was == 2 else first) * 1.25:
		now = was   # no chattering at the edge
	if now == was:
		return
	c["warn"][id] = now
	if now > was:
		var text := _warning_text(s, c, id, now)
		out.append({"type": "warning", "id": id, "level": now, "text": text})
		_say(out, text)

func _warning_text(s: Dictionary, c: Dictionary, id: String, level: int) -> String:
	var early := level == 1
	match id:
		"air": return "Air for about eight more minutes. Water can be split for more, if you can spare it." if early else "The air is nearly gone. I would see to that before anything else."
		"water": return "The water tank is sounding hollow. Ice melts, if you bring me some." if early else "A few mouthfuls of water left."
		"food": return "The pantry is down to labels. The yeast will eat carbon and ammonia." if early else "Supper tonight is the last of it."
		"charge": return "The battery is getting low. There is a hand crank. It is good for the arms." if early else "I am going to dim, and then I am going to stop. The crank, please."
		"cold":
			if c["radiator"]:
				return "I find the radiator standing open. That is how we lose heat, and we have none to lose. Close it, please." if early else "It is freezing in here and the radiator is STILL open."
			return "We are leaking warmth. Something that burns would help, or something that glows." if early else "Frost on the inside of the glass. We need warmth now."
		"hot":
			if not c["radiator"]:
				return "It is getting close in here. I believe the radiator would now be a good idea." if early else "It is far too hot. Open the radiator, or boil some water away."
			return "Warm, even with the radiator open. Boiling off a little water would help." if early else "We are cooking. Boil some water away, please."
		"dose": return "The film badge is going grey. A full water tank makes a good wall." if early else "The badge is nearly black. Put water between us and that, or leave."
	return ""

# ---- the leg ----
func _travel(s: Dictionary, c: Dictionary, l: Dictionary, dt: float, out: Array) -> void:
	var before := leg_part(s)
	l["t"] = float(l["t"]) + dt
	var p := leg_part(s)
	c["days"] = float(c["days"]) + (p - before) * float(l["days"])
	for e in l["events"]:
		if int(e["choice"]) < 0 and p >= float(e["at"]):
			l["pending"] = e["id"]
			l["asleep"] = false
			out.append({"type": "passage_event", "id": e["id"]})
			return
	if p >= 1.0:
		l["asleep"] = false
		out.append({"type": "passage_end", "to": l["to"]})
		_say(out, "%s ahead. Tell me when to light the engine, or I shall do it myself." % region(s, str(l["to"]))["short"])

func _arrive(s: Dictionary, _c: Dictionary) -> void:
	s["go"] = str(s["leg"]["to"])   # voyage.gd moves everyone once this tick or action is over
	s["leg"] = {}

func region_changed(s: Dictionary, id: String, out: Array) -> void:
	var c: Dictionary = s["sys"]["core"]
	c["base"] = s["obs"].size() + s["known"].size()
	c["warn"] = {}
	c["out"] = {}
	c["loose"] = {}
	c["seen"] = {}
	c["journal"].append({"region": id, "day": float(c["days"]), "learned": 0})
	if float(s["time"]) <= 0.0:
		return
	var here := region(s, id)
	out.append({"type": "arrived", "region": id, "first": true})
	_say(out, str(here.get("advice", "")))
	if id == "earth":
		c["ended"] = true
		c["ending"] = _sum_up(s, c)
		out.append({"type": "ending"})

# ---- what the crew asks for ----
func act(s: Dictionary, action: String, args: Dictionary, who: String, out: Array) -> Dictionary:
	var c: Dictionary = s["sys"]["core"]
	match action:
		"wake":
			c["awake"] = true
			return _ok()
		"radiator":
			c["radiator"] = bool(args.get("open", not c["radiator"]))
			out.append({"type": "radiator", "open": c["radiator"]})
			_say(out, "Radiator open. Out goes the heat." if c["radiator"] else "Radiator shut. What we have, we keep.")
			return _ok()
		"valve": return _valve(s, c, args, out)
		"crank":
			if float(s["time"]) - float(c["cranked"].get(who, -10.0)) < 1.0:
				return _no("Steady. One turn at a time.")
			c["cranked"][who] = float(s["time"])
			Voyage.add_res(s, "charge", 0.6)
			Voyage.add_res(s, "heat", 0.1)
			Voyage.add_res(s, "food", -0.01)
			out.append({"type": "crank", "who": who})
			return _ok()
		"aboard":
			if bool(args.get("aboard", true)):
				c["out"].erase(who)
				if c["out"].is_empty():
					c["loose"] = {}
					c["seen"] = {}
			elif s["leg"].is_empty():
				c["out"][who] = true
			return _ok()
		"hurt":
			if not s["crew"].has(who) or c["down"].has(who) or c["ended"]:
				return _no("")
			var m: Dictionary = s["crew"][who]
			m["cause"] = str(args.get("cause", ""))
			m["health"] = clampf(float(m["health"]) - maxf(0.0, float(args.get("amount", 0.0))), 0.0, 100.0)
			if float(m["health"]) <= 0.0:
				_fall(s, c, who, out)
			return _ok()
		"join":
			var id := str(args.get("id", who))
			if not s["crew"].has(id):
				s["crew"][id] = {"health": 100.0, "name": str(args.get("name", "")), "alive": true}
			_share(s, c, id)
			return _ok()
		"set_mod":
			var src := str(args.get("source", ""))
			var v := float(args.get("value", 1.0))
			if src == "" or str(args.get("name", "")) == "" or v <= 0.0:
				return _no("That does not fit anything.")
			if not c["mods"].has(src):
				c["mods"][src] = {}
			c["mods"][src][str(args["name"])] = v
			return _ok()
		"remember":
			c["memories"].append({"kind": str(args.get("kind", "met")), "text": str(args.get("text", "")), "region": str(s["region"])})
			return _ok()
		"pack": return _pack(s, c, args)
		"depart": return _depart(s, c, out)
		"choose": return _choose(s, c, args, out)
		"sleep":
			if s["leg"].is_empty():
				return _no("Not here. There is too much to do.")
			s["leg"]["asleep"] = bool(args.get("on", true)) and str(s["leg"]["pending"]) == ""
			return _ok()
		"arrive":
			if s["leg"].is_empty():
				return _no("We are already here.")
			if leg_part(s) < 1.0 or str(s["leg"]["pending"]) != "":
				return _no("Not yet. There is a good deal of nothing still to cross.")
			_arrive(s, c)
			return _ok()
	return _no("I do not know how to do that.")

func _valve(s: Dictionary, c: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var v: Dictionary = supplies()["valves"].get(str(args.get("id", "")), {})
	if v.is_empty():
		return _no("There is no such valve.")
	var done := 0
	for i in clampi(int(args.get("times", 1)), 1, 50):
		var full: bool = not v["out"].is_empty()
		for id in v["out"]:
			full = full and amount(s, id) >= cap(s, id)
		if full:
			return _ok("") if done > 0 else _no("The tank is full.")
		if not Voyage.spend(s, v["in"]):
			break
		for id in v["out"]:
			s["res"][id] = maxf(amount(s, id), minf(amount(s, id) + float(v["out"][id]), cap(s, id)))
		done += 1
	if done == 0:
		var short: Array = []
		for id in v["in"]:
			if amount(s, id) < float(v["in"][id]):
				short.append(id)
		return _no("Not enough %s." % " or ".join(short))
	c["valves"] = int(c["valves"]) + done
	out.append({"type": "valve", "id": str(args["id"]), "times": done})
	return {"ok": true, "msg": str(v["note"]), "times": done}

## Leave goods at this stop, or take them back while still here.
func _pack(s: Dictionary, c: Dictionary, args: Dictionary) -> Dictionary:
	if not s["leg"].is_empty():
		return _no("There is nowhere to put it down.")
	var here := str(s["region"])
	if not c["caches"].has(here):
		c["caches"][here] = {}
	var box: Dictionary = c["caches"][here]
	for id in args.get("leave", {}):
		var n := clampf(float(args["leave"][id]), 0.0, amount(s, id))
		if id in ["heat", "charge"]:
			continue   # not a thing you can put down
		Voyage.add_res(s, id, -n)
		box[id] = float(box.get(id, 0.0)) + n
	for id in args.get("take", {}):
		var n := clampf(float(args["take"][id]), 0.0, float(box.get(id, 0.0)))
		n = minf(n, maxf(0.0, cap(s, id) - amount(s, id)))
		Voyage.add_res(s, id, n)
		if c["seen"].has(id):
			c["seen"][id] = amount(s, id)
		box[id] = float(box.get(id, 0.0)) - n
	return {"ok": true, "msg": "", "mass": cargo_mass(s), "propellant": burn_needed(s)}

func _depart(s: Dictionary, c: Dictionary, out: Array) -> Dictionary:
	if not s["leg"].is_empty():
		return _no("We have already left.")
	var here := region(s)
	var to := str(here.get("next", ""))
	if to == "" or c["ended"]:
		return _no("There is nowhere further to go. We are home.")
	for k in checks(s):
		if k["must"] and not k["ok"]:
			return {"ok": false, "msg": _refusal(str(k["id"])), "check": k["id"]}
	var sun := (float(here["sun"]) + float(region(s, to)["sun"])) * 0.5
	Voyage.add_res(s, "propellant", -burn_needed(s))
	var j: Dictionary = c["journal"].back()
	j["learned"] = learned_here(s)
	s["leg"] = {"from": str(s["region"]), "to": to, "days": here["days"], "secs": here["secs"], "t": 0.0, "wait": 0.0, "asleep": false, "pending": "",
		"events": Passage.pick(s, c["met"], sun)}
	c["warn"] = {}
	out.append({"type": "departed", "from": s["region"], "to": to})
	_say(out, "Goodbye, %s. %d days to %s. I have put the kettle on." % [here["short"], int(here["days"]), region(s, to)["short"]])
	return _ok()

func _refusal(id: String) -> String:
	match id:
		"propellant": return "Not enough propellant for this load. Make more, or leave something behind."
		"learn": return "We do not understand this place yet. I would rather not leave until we do. Go and look at things."
		"mass": return "We are too heavy to move at all. Something must stay here."
		"air": return "We would run out of air on the way. I have done the sum twice."
		"water": return "Not enough water for the passage."
		"food": return "Not enough food for the passage. You are unpleasant when hungry."
		"aboard": return "Everyone aboard first, please. I have counted, and I am one short."
	return "Not yet."

func _choose(s: Dictionary, c: Dictionary, args: Dictionary, out: Array) -> Dictionary:
	var l: Dictionary = s["leg"]
	if l.is_empty() or str(l["pending"]) == "":
		return _no("Nobody asked.")
	var id := str(l["pending"])
	var list: Array = Passage.EVENTS[id]["choices"]
	var k := int(args.get("choice", -1))
	if k < 0 or k >= list.size():
		return _no("That was not one of the choices.")
	var ch: Dictionary = list[k]
	if not Voyage.spend(s, ch.get("cost", {})):
		return _no("We cannot afford that.")
	var text := str(ch.get("text", ""))
	_effects(s, c, ch)
	if ch.has("maybe"):
		var m: Dictionary = ch["maybe"]
		var side: Dictionary = m["good"] if Voyage.roll(s, id) < float(m["odds"]) else m["bad"]
		_effects(s, c, side)
		text = str(side["text"])
	for e in l["events"]:
		if e["id"] == id:
			e["choice"] = k
			e["text"] = text
	l["pending"] = ""
	c["memories"].append({"kind": "passage", "text": "%s: %s." % [Passage.EVENTS[id]["title"], str(ch["label"]).to_lower()], "region": str(l["to"])})
	out.append({"type": "passage_answer", "id": id, "choice": k, "text": text})
	_say(out, text)
	return {"ok": true, "msg": text}

func _effects(s: Dictionary, c: Dictionary, e: Dictionary) -> void:
	for id in e.get("gain", {}):
		s["res"][id] = maxf(amount(s, id), minf(amount(s, id) + float(e["gain"][id]), cap(s, id)))
	for id in e.get("lose", {}):
		Voyage.add_res(s, id, -float(e["lose"][id]))
	c["dose"] = clampf(float(c["dose"]) + float(e.get("dose", 0.0)), 0.0, 100.0)
	for id in s["crew"]:
		s["crew"][id]["health"] = minf(100.0, float(s["crew"][id]["health"]) + float(e.get("health", 0.0)))
	if e.has("obs"):
		Voyage.observe(s, str(e["obs"]))

# ---- the end ----
## Pages for the ending, from what really happened. Other parts add lines with core.remember{kind: "built"|"met"|"learned", text}.
func _sum_up(s: Dictionary, c: Dictionary) -> Dictionary:
	var by := {"built": [], "met": [], "learned": [], "passage": []}
	for m in c["memories"]:
		if by.has(m["kind"]) and str(m["text"]) != "":
			by[m["kind"]].append(str(m["text"]))
	for id in s["known"]:
		by["learned"].append(name_of("inventions", str(id)))
	var left := 0.0
	for r in c["caches"]:
		for id in c["caches"][r]:
			left += float(c["caches"][r][id]) * float(supplies()["mass"].get(id, 1.0))
	return {"days": roundi(float(c["days"])), "stops": c["journal"].size() - 1, "rescues": int(c["rescues"]), "seen": s["obs"].size(),
		"invented": s["known"].size(), "built": by["built"], "met": by["met"], "learned": by["learned"], "passage": by["passage"], "left": roundi(left), "crew": heads(s)}

## A readable name for an id in another part's data file, whatever its layout.
static func name_of(file: String, id: String) -> String:
	var t: Dictionary = Voyage.table(file)
	var v: Variant = t.get(id, null)
	for k in t:
		if v == null and t[k] is Dictionary and t[k].has(id):
			v = t[k][id]
	if v is Dictionary:
		return str(v.get("name", id.replace("_", " ")))
	return v if v is String else id.replace("_", " ")

func _say(out: Array, text: String) -> void:
	if text != "":
		out.append({"type": "log", "who": "COMPUTER", "text": text})

func _ok(msg := "") -> Dictionary:
	return {"ok": true, "msg": msg}

func _no(msg: String) -> Dictionary:
	return {"ok": false, "msg": msg}
