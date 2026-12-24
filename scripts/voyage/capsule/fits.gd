extends RefCounted
## What can be bolted to the capsule, and what each thing does to it. `known` is the invention id that unlocks it.
## `spot` is the mount on the hull: [angle in degrees round the bell (-90 is the front), height in metres].
const ALL := {
	"insulation_quilt": {"name": "quilt", "known": "insulation_quilt", "costs": {"cloth": 2, "carbon": 3}, "mass": 50.0, "spot": [150.0, 0.35],
		"on": "Quilt laced on. We are now a tea cosy.", "off": "Quilt off. The hull can breathe."},
	"radiator_fins": {"name": "radiator fins", "known": "radiator_fins", "costs": {"iron": 4, "copper": 3}, "mass": 70.0, "spot": [205.0, -0.55],
		"on": "Fins fitted. They throw heat away, whether we have it to spare or not.", "off": "Fins off. We keep what warmth we have."},
	"solar_petals": {"name": "solar petals", "known": "solar_petals", "costs": {"silicate": 4, "copper": 3}, "mass": 60.0, "spot": [45.0, 1.15],
		"on": "Petals open. Now we need a sun.", "off": "Petals folded and gone."},
	"big_tanks": {"name": "big tanks", "known": "big_tanks", "costs": {"iron": 6, "scrap": 2}, "mass": 160.0, "spot": [55.0, -1.0],
		"on": "Big tanks on. Room for a long burn, and a wide turn.", "off": "Big tanks off. How light I feel."},
	"grapple_line": {"name": "grapple line", "known": "grapple_line", "costs": {"iron": 2, "carbon": 3, "scrap": 1}, "mass": 40.0, "spot": [-90.0, -0.72],
		"on": "Line reel fitted. Please aim before you fire.", "off": "Line reel off."},
	"arc_lamp": {"name": "arc lamp", "known": "arc_lamp", "costs": {"tube": 1, "copper": 2, "silicate": 1}, "mass": 15.0, "spot": [-62.0, 1.12],
		"on": "Arc lamp fitted. We can see a long way. So can everything else.", "off": "Arc lamp off. Back to the little one."},
	"second_port": {"name": "second port", "known": "second_port", "costs": {"iron": 5, "scrap": 3, "tube": 1}, "mass": 120.0, "spot": [0.0, -0.15],
		"on": "A second door! We could have guests.", "off": "Second port sealed over."},
}
const DRY_MASS := 1400.0
const TANK := 80.0             ## propellant a bare capsule can hold
const TANK_BIG := 100.0        ## and what the big tanks add
## Kilograms per unit in the hold.
const UNIT_MASS := {"air": 1.5, "water": 10.0, "food": 4.0, "heat": 0.0, "charge": 0.0, "propellant": 5.0, "ice": 8.0, "iron": 15.0,
	"carbon": 6.0, "silicate": 9.0, "copper": 16.0, "sulphur": 8.0, "ammonia": 6.0, "tholin": 7.0, "crystal": 8.0, "scrap": 10.0,
	"cloth": 2.0, "tube": 1.0, "isotope": 12.0}
const COMFORT := 50.0          ## the middle of the warmth dial

## What the whole capsule weighs with this hold and these fittings.
static func mass(res: Dictionary, fit: Array) -> float:
	var m := DRY_MASS
	for id in res:
		m += float(UNIT_MASS.get(id, 6.0)) * float(res[id])
	for f in fit:
		if ALL.has(f):
			m += float(ALL[f]["mass"])
	return m

static func tank(fit: Array) -> float:
	return TANK + (TANK_BIG if fit.has("big_tanks") else 0.0)

## Where the cabin would settle on the warmth dial if nobody did anything: far below zero at Neptune, an oven at Earth.
static func outside(sun: float) -> float:
	return lerpf(-70.0, 150.0, sqrt(clampf(sun, 0.0, 1.0)))

## Degrees per second the hull gains (+) or loses (-). The quilt is dark cloth: it holds warmth in the cold and drinks
## sunlight in the bright. The fins pour warmth into space wherever they are.
static func heat_flow(temp: float, sun: float, fit: Array) -> float:
	var gap := outside(sun) - temp
	var k := 0.002
	if fit.has("insulation_quilt"):
		k *= 0.45 if gap < 0.0 else 1.25
	var f := k * gap + 0.02
	if fit.has("radiator_fins"):
		f -= 0.0016 * maxf(0.0, temp + 70.0)
	return f

static func solar(sun: float, fit: Array) -> float:   ## charge per second
	return 0.25 * sun if fit.has("solar_petals") else 0.0
