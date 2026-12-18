extends Node3D
## The player ship. Simulation is driven only by simulate(delta, input_dict) so it can be fed by
## local input, a test script, or (later) network input. get_net_state()/apply_net_state() is the
## syncable snapshot for Steam multiplayer.

const Builder = preload("res://scripts/ship_builder.gd")

const THRUST := 30.0          # m/s^2 at full throttle, in atmosphere
const GRAVITY := 11.0
const DRAG_K := 0.00024       # terminal ~ 350 m/s at full throttle, sea level
const V_SPACE := 700.0        # space cruise at full throttle
const BOOST_MULT := 14.0      # => ~9800 m/s
const CLEARANCE := 8.4        # origin height above ground when landed

var peer_id := 1
var is_local := true
var velocity := Vector3.ZERO
var throttle := 0.0
var boosting := false
var frozen := false
var on_ground := true
var impact_speed := 0.0
var game: Node = null         # needs planet_center() and PLANET_R
var _ang := Vector3.ZERO
var _flame: Node3D
var _light: OmniLight3D
var _t := 0.0

func _ready() -> void:
	var vis := Builder.build()
	add_child(vis)
	_layer(vis)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.75, 0.9, 1.0)
	fill.light_energy = 2.2
	fill.light_cull_mask = 2
	fill.shadow_enabled = false
	fill.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(25.0), 0.0)
	add_child(fill)
	_flame = vis.find_child("Flame", true, false)
	_light = vis.find_child("EngineLight", true, false)
	_set_flame(0.0)

func teleport(pos: Vector3, basis_: Basis, vel := Vector3.ZERO) -> void:
	global_transform = Transform3D(basis_.orthonormalized(), pos)
	velocity = vel
	_ang = Vector3.ZERO

func simulate(delta: float, inp: Dictionary) -> void:
	_t += delta
	if frozen or game == null:
		_set_flame(0.0)
		return
	throttle = move_toward(throttle, float(inp.get("throttle", 0.0)), delta * 1.5)
	boosting = bool(inp.get("boost", false)) and throttle > 0.05
	var center: Vector3 = game.planet_center()
	var to := global_position - center
	var dist := to.length()
	var up := to / dist
	var alt: float = dist - float(game.PLANET_R) - CLEARANCE
	var dens := exp(-maxf(alt, 0.0) / 2500.0)
	var space := smoothstep(4000.0, 10000.0, alt)

	var q := global_basis.get_rotation_quaternion()
	var want := Vector3(float(inp.get("pitch", 0.0)) * 0.9, -float(inp.get("yaw", 0.0)) * 0.7, -float(inp.get("roll", 0.0)) * 1.6)
	_ang = _ang.lerp(want, 1.0 - exp(-delta * 5.0))
	q = q * Quaternion(Vector3.RIGHT, _ang.x * delta) * Quaternion(Vector3.UP, _ang.y * delta) * Quaternion(Vector3.BACK, _ang.z * delta)
	var fwd := -(Basis(q).z)

	var boost_f := BOOST_MULT if boosting else 1.0
	velocity += fwd * THRUST * throttle * (1.0 + (1.0 if boosting else 0.0)) * delta
	velocity -= up * GRAVITY * (1.0 - space) * delta
	var sp := velocity.length()
	if sp > 0.001:
		velocity -= velocity / sp * minf(sp, DRAG_K * dens * sp * sp * delta * (1.0 + 2.0 * float(boosting)))
	if space > 0.0:
		var rate := (0.9 if not boosting else 0.45) * space
		velocity = velocity.lerp(fwd * V_SPACE * throttle * boost_f, 1.0 - exp(-delta * rate))

	var pos := global_position + velocity * delta
	var nd := (pos - center).length()
	on_ground = false
	if nd < game.PLANET_R + CLEARANCE:
		var nu := (pos - center) / nd
		pos = center + nu * (game.PLANET_R + CLEARANCE)
		var vn := velocity.dot(nu)
		if vn < 0.0:
			impact_speed = -vn
			velocity -= nu * vn
		velocity *= 1.0 - minf(1.0, delta * 5.0)
		on_ground = true
		if throttle < 0.05:   # stand upright on the pad
			var x := Basis(q).x
			x = (x - nu * x.dot(nu)).normalized()
			var tgt := Basis(x, (-nu).cross(x).normalized(), -nu).orthonormalized()
			q = q.slerp(tgt.get_rotation_quaternion(), 1.0 - exp(-delta * 1.5))
	global_transform = Transform3D(Basis(q.normalized()), pos)
	_set_flame(throttle * (1.8 if boosting else 1.0))

func _set_flame(f: float) -> void:
	if _flame == null:
		return
	_flame.visible = f > 0.02
	var flick := 1.0 + 0.08 * sin(_t * 47.0) + 0.05 * sin(_t * 91.0)
	_flame.scale = Vector3(1.0, maxf(f, 0.01) * 14.0 * flick, 1.0)
	_light.light_energy = f * 8.0 * flick

func get_net_state() -> Dictionary:
	return {"p": global_position, "q": global_basis.get_rotation_quaternion(), "v": velocity, "t": throttle, "b": boosting, "e": has_meta("eva")}

func apply_net_state(d: Dictionary) -> void:
	global_transform = Transform3D(Basis(d["q"]), d["p"])
	velocity = d["v"]
	throttle = d["t"]
	boosting = d["b"]
	_set_flame(throttle * (1.8 if boosting else 1.0))

func _layer(n: Node) -> void:
	# ship meshes live on render layers 1+2 so a private fill light (mask 2) can lift the chrome in space
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = 3
	for c in n.get_children():
		_layer(c)
