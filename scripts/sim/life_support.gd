extends RefCounted
## Power budget, atmosphere, thermal and crew vitals.
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")

const O2_PER_CREW := 0.05
const CO2_PER_CREW := 0.04
const FOOD_PER_CREW := 0.004
const WATER_PER_CREW := 0.006
const BASE_POWER_DRAW := 1.0
const CO2_WARN := 50.0
const CO2_TOXIC := 80.0

static func power_tick(s: Dictionary, dt: float) -> void:
	var mods: Dictionary = SD.modules()
	var phase: float = fmod(float(s["time"]), SS.ORBIT_PERIOD) / SS.ORBIT_PERIOD
	s["sun"] = 0.0 if phase > (1.0 - SS.ECLIPSE_FRAC) else 1.0
	var gen_mult: float = float(s["fx"].get("power_gen_mult", 1.0))
	var gen := 0.0
	var demand: float = BASE_POWER_DRAW
	for id in s["modules"]:
		var m: Dictionary = s["modules"][id]
		var def: Dictionary = mods.get(id, {})
		if not m.get("on", true):
			continue
		var lv: int = int(m["level"])
		if def.has("power_gen"):
			var g: float = float(def["power_gen"]) * lv * float(m["cond"])
			if id == "solar_array":
				g *= float(s["sun"]) * gen_mult
			elif def.has("fuel"):
				var ok := true
				for fk in def["fuel"]:
					if SS.get_res(s, fk) <= 0.0:
						ok = false
				if ok:
					for fk in def["fuel"]:
						s["res"][fk] = maxf(0.0, SS.get_res(s, fk) - float(def["fuel"][fk]) * lv * dt)
				else:
					g = 0.0
			gen += g
		if def.has("power_draw"):
			var when: String = str(def.get("draw_when", "always"))
			if when == "always" or m.get("busy", false):
				demand += float(def["power_draw"]) * lv
	s["power_gen"] = gen
	s["power_use"] = demand
	var bat: float = SS.get_res(s, "power")
	if bat > 0.0 or gen >= demand:
		s["power_sat"] = 1.0
	else:
		s["power_sat"] = clampf(gen / demand, 0.0, 1.0)
	s["res"]["power"] = clampf(bat + (gen - demand) * dt, 0.0, SS.cap(s, "power"))

static func atmosphere_tick(s: Dictionary, dt: float) -> void:
	var n: int = SS.alive_crew(s)
	var res: Dictionary = s["res"]
	var mods: Dictionary = SD.modules()
	# crew metabolism
	SS.add_res(s, "o2", -O2_PER_CREW * n * dt)
	SS.add_res(s, "co2", CO2_PER_CREW * n * dt)
	SS.add_res(s, "food", -FOOD_PER_CREW * n * dt)
	SS.add_res(s, "water", -WATER_PER_CREW * n * dt)
	# leaks
	var leak: float = float(s["fx"].get("o2_leak", 0.0))
	if float(s["hull"]) < 25.0:
		leak += 0.05
	if leak > 0.0:
		SS.add_res(s, "o2", -leak * dt)
	# scrubber
	if SS.is_built(s, "co2_scrubber"):
		var e: float = SS.mod_eff(s, "co2_scrubber")
		var rate: float = float(mods["co2_scrubber"]["scrub"]) * SS.mod_level(s, "co2_scrubber")
		SS.add_res(s, "co2", -rate * e * dt)
	# electrolysis: runs only when O2 is under 90% of capacity and water is available
	if SS.is_built(s, "electrolysis"):
		var m: Dictionary = s["modules"]["electrolysis"]
		var need: bool = SS.get_res(s, "o2") < SS.cap(s, "o2") * 0.9 and SS.get_res(s, "water") > 0.0
		m["busy"] = need and m.get("on", true)
		if m["busy"]:
			var e2: float = SS.mod_eff(s, "electrolysis")
			var def: Dictionary = mods["electrolysis"]
			var lv: int = int(m["level"])
			var made: float = float(def["o2_out"]) * lv * e2 * dt
			var water_need: float = made * float(def["water_in"])
			var got: float = -SS.add_res(s, "water", -water_need)
			if water_need > 0.0:
				made *= got / water_need
			SS.add_res(s, "o2", made)
	# thermal
	var ps: float = float(s["power_sat"])
	var heat: float = (0.30 + 0.02 * float(s["power_use"])) * ps
	s["temp"] = float(s["temp"]) + (heat - (float(s["temp"]) + 40.0) * 0.01) * 0.1 * dt

static func vitals_tick(s: Dictionary, dt: float, out: Array) -> void:
	var res: Dictionary = s["res"]
	var fx: Dictionary = s["fx"]
	var any_alive := false
	var last_cause := ""
	for id in s["crew"]:
		var c: Dictionary = s["crew"][id]
		if not c["alive"]:
			continue
		var dmg := 0.0
		var cause := ""
		var healthy := true
		var hurts: Array = []
		if float(res["o2"]) <= 0.0:
			hurts.append([2.0, "suffocation"])
		if float(res["co2"]) >= CO2_TOXIC:
			hurts.append([1.5, "CO2 poisoning"])
		elif float(res["co2"]) >= CO2_WARN:
			hurts.append([0.3, "CO2 poisoning"])
		if float(res["food"]) <= 0.0:
			hurts.append([0.03, "starvation"])
		if float(res["water"]) <= 0.0:
			hurts.append([0.08, "dehydration"])
		if float(s["temp"]) < 0.0 or float(s["temp"]) > 45.0:
			hurts.append([0.1, "exposure"])
		var rad: float = float(fx.get("crew_dmg", 0.0))
		if rad > 0.0:
			if float(c["shelter_until"]) > float(s["time"]):
				rad *= 0.1
			if bool(s["shield"]["on"]) and float(s["shield"]["charge"]) > 0.0:
				rad *= 0.5
			hurts.append([rad, "radiation"])
		var worst := 0.0
		for h in hurts:
			dmg += float(h[0])
			healthy = false
			if float(h[0]) > worst:
				worst = float(h[0])
				cause = str(h[1])
		if dmg > 0.0:
			c["health"] = float(c["health"]) - dmg * dt * float(s["difficulty"])
			last_cause = cause
		elif healthy and float(c["health"]) < 100.0:
			c["health"] = minf(100.0, float(c["health"]) + 0.05 * dt)
		if float(c["health"]) <= 0.0:
			c["health"] = 0.0
			c["alive"] = false
			out.append({"type": "crew_died", "id": id, "cause": last_cause})
		else:
			any_alive = true
	if not any_alive and s["crew"].size() > 0:
		SS.fail(s, last_cause if last_cause != "" else "unknown", out)
