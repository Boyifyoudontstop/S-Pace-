extends RefCounted
## Shield bubble and hull damage model. Impacts hit the shield first, then armour, then the hull.
const SS = preload("res://scripts/sim/station_state.gd")
const SD = preload("res://scripts/sim/sim_data.gd")
const BREAK_COOLDOWN := 10.0

static func set_on(s: Dictionary, on: bool) -> void:
	if SS.is_built(s, "shield_generator"):
		s["modules"]["shield_generator"]["on"] = on
		s["shield"]["on"] = on

static func tick(s: Dictionary, dt: float) -> void:
	var sh: Dictionary = s["shield"]
	if not SS.is_built(s, "shield_generator"):
		sh["max"] = 0.0
		sh["charge"] = 0.0
		sh["on"] = false
		return
	var m: Dictionary = s["modules"]["shield_generator"]
	var def: Dictionary = SD.modules()["shield_generator"]
	var lv: int = int(m["level"])
	var caps_bonus: float = minf(3.0, SS.get_res(s, "shield_capacitor")) * 20.0
	sh["max"] = (float(def["shield_max"]) * lv + caps_bonus) * clampf(float(m["cond"]), 0.3, 1.0)
	sh["on"] = bool(m.get("on", false))
	var ps: float = float(s["power_sat"])
	if sh["on"] and ps > 0.0:
		if float(sh["cooldown"]) > 0.0:
			sh["cooldown"] = maxf(0.0, float(sh["cooldown"]) - dt)
		else:
			sh["charge"] = minf(float(sh["max"]), float(sh["charge"]) + float(def["shield_regen"]) * lv * ps * dt)
	else:
		sh["charge"] = maxf(0.0, float(sh["charge"]) - 3.0 * dt)

## Applies raw impact damage. Returns the damage that reached the hull.
static func impact(s: Dictionary, dmg: float, out: Array) -> float:
	dmg *= float(s["difficulty"])
	var sh: Dictionary = s["shield"]
	if bool(sh["on"]) and float(sh["charge"]) > 0.0:
		var absorbed: float = minf(float(sh["charge"]), dmg)
		sh["charge"] = float(sh["charge"]) - absorbed
		dmg -= absorbed
		if float(sh["charge"]) <= 0.0:
			sh["cooldown"] = BREAK_COOLDOWN
			out.append({"type": "shield_down"})
	var hull_dmg: float = dmg * (1.0 - clampf(float(s["armor"]), 0.0, 0.8))
	if hull_dmg > 0.0:
		s["hull"] = maxf(0.0, float(s["hull"]) - hull_dmg)
		out.append({"type": "hull_hit", "damage": hull_dmg})
		if float(s["hull"]) <= 0.0:
			SS.fail(s, "hull failure", out)
	return hull_dmg
