extends RefCounted
## How the capsule moves: a sum of forces on a real mass. No nodes here, so the numbers can be tested.
## Local axes: -Z ahead, +X right, +Y up.
const MAIN := 4800.0           ## N, straight ahead
const SIDE := 3300.0           ## N, every other way
const TORQUE := 5600.0         ## N m from the flywheels
const BURN := 0.35 / 4800.0    ## propellant per N s
const HARD := 2.0              ## hard burn: thrust times this...
const HARD_COST := 1.6         ## ...and each push costs this much more
const COLD := 0.12             ## tanks dry: cabin air through the jets, this much thrust
const AIR_BURN := 0.25 / 4800.0 ## air per N s when doing so
const CRUISE := 22.0           ## m/s the assist will let you reach
const CRUISE_HARD := 45.0
const BRAKE := 0.6             ## the assist brakes with this much of the thrust
const TURN := 1.3              ## rad/s, the fastest assisted turn
const RADIUS := 1.95

var velocity := Vector3.ZERO
var spin := Vector3.ZERO       ## rad/s, world axes
var used_prop := 0.0           ## since the caller last took it
var used_air := 0.0
var jets := Vector3.ZERO       ## what the jets are doing, local, about -1..1 (hard burn: 2)

static func inertia(mass: float) -> float:
	return 0.4 * mass * RADIUS * RADIUS

## The turn rate that swings through `err` (a rotation vector) and stops there without overshooting.
static func rate_for(err: Vector3, mass: float, power: float = 1.0) -> Vector3:
	var a := err.length()
	if a < 0.0005:
		return Vector3.ZERO
	var most := TORQUE * power / inertia(mass)
	return err / a * minf(minf(TURN, sqrt(1.1 * most * a)), a * 6.0)

## One step. cmd: move (local, -1..1 each), turn (assist: wanted rad/s, world; off: torque -1..1, world), hard, assist.
## coast: let the line pull, do not brake. prop and air are what is left to burn. `power` 0..1 is how strong the flywheels are.
func step(basis: Basis, cmd: Dictionary, mass: float, prop: float, air: float, dt: float, power: float = 1.0) -> void:
	var move: Vector3 = (cmd.get("move", Vector3.ZERO) as Vector3).clamp(-Vector3.ONE, Vector3.ONE)
	var assist: bool = cmd.get("assist", true)
	var hard: bool = cmd.get("hard", false) and prop > 0.0
	var local := basis.inverse() * velocity
	var force := Vector3.ZERO
	var boost := HARD if hard else 1.0
	var cap := CRUISE_HARD if hard else CRUISE
	for i in 3:
		var most := SIDE * boost
		if i == 2 and move.z < 0.0:
			most = MAIN * boost
		if absf(move[i]) > 0.01:
			force[i] = move[i] * most
			if assist and local[i] * signf(move[i]) > cap:
				force[i] = 0.0
		elif assist and not cmd.get("coast", false):   # nobody is asking: bring this direction to rest, gently
			force[i] = clampf(-local[i] * mass / maxf(dt, 0.25), -SIDE * BRAKE, SIDE * BRAKE)
	if assist and local.length() > cap + 0.5 and force.dot(local) >= 0.0:
		force = -local.normalized() * SIDE * BRAKE
	var thrust := absf(force.x) + absf(force.y) + absf(force.z)
	if thrust > 0.0:
		if prop > 0.0:
			var need := thrust * BURN * dt * (HARD_COST if hard else 1.0)
			var part := minf(1.0, prop / need)
			force *= part
			used_prop += need * part
		elif air > 0.0:
			force *= COLD
			used_air += thrust * COLD * AIR_BURN * dt
		else:
			force = Vector3.ZERO
	jets = Vector3(force.x / SIDE, force.y / SIDE, force.z / (MAIN if force.z < 0.0 else SIDE))
	velocity += basis * force / mass * dt
	var turn: Vector3 = cmd.get("turn", Vector3.ZERO)
	var alpha := TORQUE * power / inertia(mass)
	if assist:
		spin = spin.move_toward(turn, alpha * dt)
	else:
		spin += turn.limit_length(1.0) * alpha * dt
	spin = spin.limit_length(4.0)

## Take what was burned since last time.
func take() -> Vector2:
	var v := Vector2(used_prop, used_air)
	used_prop = 0.0
	used_air = 0.0
	return v

## Bounce off something solid. Returns how fast we struck it (m/s, along the surface normal).
func strike(normal: Vector3, arm: Vector3, mass: float, other: Vector3 = Vector3.ZERO) -> float:
	var into := -(velocity - other).dot(normal)
	if into <= 0.0:
		return 0.0
	var j := into * 1.35
	velocity += normal * j
	var slide := (velocity - other).slide(normal)
	velocity -= slide * 0.12
	spin += arm.cross(normal * j * mass - slide * 0.12 * mass) / inertia(mass) * 0.35
	return into
