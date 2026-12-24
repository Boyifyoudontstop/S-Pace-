extends CharacterBody3D
## One capsule in the world: flies, bumps, docks, and shows what the state says about it. The crew member called `crew` owns it;
## on their machine (`mine`) it is flown here, everywhere else it follows the state. It never writes Voyage.s.
const FT = preload("res://scripts/voyage/capsule/fits.gd")
const FL = preload("res://scripts/voyage/capsule/flight.gd")
const SH = preload("res://scripts/voyage/capsule/shape.gd")
const BD = preload("res://scripts/voyage/capsule/build.gd")
const SP = preload("res://scripts/voyage/capsule/spots.gd")
const SY = preload("res://scripts/voyage/capsule/system.gd")
const SND = preload("res://scripts/voyage/capsule/sound.gd")
const CATCH := 3.0             ## m: how near two ports must be before they reach for each other
const CATCH_PULL := 2600.0     ## N
const LINE := 60.0             ## m of grapple line
const LINE_PULL := 3200.0      ## N
const SPEED_FULL := 50.0       ## m/s at the end of the speed dial
const CHARGE_FULL := 60.0
const FACE := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)   ## half a turn: port to port

var world: Node3D
var crew := "1"
var mine := true
var number := 1
var flight := FL.new()
var pilot: Node = null
var hull_body: AnimatableBody3D
var eye: Camera3D
var parts := {}
var lamp_on := false
var engine_on := false
var radio_name := ""
var chosen_radio: Node = null
var line := {}                  ## the grapple: {node, local, length}
var catching := {}              ## the port we are drifting on to: {port, target}
var cmd := {}                   ## what the pilot asks this frame
var power := 1.0                ## electricity, 0..1
var grab_mouse := true          ## off in tests and pictures: input then counts without the mouse being caught

var interior_basis: Basis:
	get: return global_transform.basis

var _aim := Quaternion.IDENTITY
var _mouse := Vector2.ZERO
var _look := Vector2.ZERO
var _lean: Node3D = null
var _lean_who: Node = null
var _lean_left := 0.0
var _lean_from := Vector3.ZERO
var _prev_cam: Camera3D = null
var _since := 0.0
var _keys := {}
var _sync := 0.0
var _posed := Transform3D.IDENTITY
var _release := 0.0
var _hit_wait := 0.0
var _noise_wait := 0.0
var _targets: Array = []
var _target_wait := 0.0
var _fit_shown: Variant = null
var _open := [0.0, 0.0]
var _hole_shapes := {}
var _shell: CollisionShape3D
var _door_shapes: Array[CollisionShape3D] = []
var _sounds := {}
var _t := 0.0
var _beacon: Node3D
var _rope: MeshInstance3D
var _needles := {}

func _init() -> void:
	collision_layer = 0
	collision_mask = 1 | 2 | 8
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

func setup(world_: Node3D, crew_: String, number_: int, mine_: bool) -> void:
	world = world_
	crew = crew_
	number = number_
	mine = mine_
	radio_name = "Capsule %d" % number
	if not mine:
		add_to_group("radio")
	var ball := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = FL.RADIUS
	ball.shape = s
	add_child(ball)
	parts = BD.build(self, number)
	_bodies()
	_spots()
	_merge()
	eye = Camera3D.new()
	eye.fov = 80.0
	eye.near = 0.03
	eye.far = 20000.0
	eye.position = BD.EYE
	add_child(eye)
	_beacon = Node3D.new()
	_beacon.position = Vector3(0, 1.17, -1.6)
	add_child(_beacon)
	_rope = MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.018
	rm.bottom_radius = 0.018
	rm.height = 1.0
	rm.radial_segments = 6
	_rope.mesh = rm
	_rope.material_override = BD.HT.m("cream_s")
	_rope.visible = false
	add_child(_rope)
	for k in ["jet", "fan", "reel"]:
		_loop(k)
	for f in parts["faults"].values():
		f.add_to_group("interact")
		f.progress.connect(_on_progress.bind(f))
		f.clunk.connect(func(kind: String) -> void: play(kind, f.position, -8.0))

func _bodies() -> void:
	hull_body = AnimatableBody3D.new()
	hull_body.sync_to_physics = false
	hull_body.collision_layer = 8
	hull_body.collision_mask = 0
	hull_body.set_meta("capsule", self)
	add_child(hull_body)
	add_collision_exception_with(hull_body)
	_shell = CollisionShape3D.new()
	_shell.shape = SH.shell([SH.HATCH])
	hull_body.add_child(_shell)
	for h in [SH.HATCH, SH.SIDE_PORT]:
		var c := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.74
		cy.height = 0.10
		c.shape = cy
		var z := SH.dir(h[0])
		c.basis = Basis(Quaternion(Vector3.UP, z))
		c.position = z * 1.48 + Vector3(0, h[1], 0)
		hull_body.add_child(c)
		_door_shapes.append(c)
	for b in [[Vector3(0, -0.45, -0.25), Vector3(0.5, 0.12, 0.5)], [Vector3(0, 0.05, 0.06), Vector3(0.46, 0.95, 0.12)], [Vector3(0, -0.42, -1.28), Vector3(1.4, 0.35, 0.36)]]:
		var c := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = b[1]
		c.shape = bx
		c.position = b[0]
		hull_body.add_child(c)

func _spot(s: Node3D, at: Vector3, far: float) -> void:
	s.set("ship", self)
	s.set("interact_range", far)
	s.position = at
	add_child(s)

func _spots() -> void:
	_spot(SP.Seat.new(), Vector3(0, 0.1, -0.1), 1.7)
	for i in 2:
		var h: Array = [SH.HATCH, SH.SIDE_PORT][i]
		var d := SP.Door.new()
		d.port = str(i)
		_spot(d, SH.dir(h[0]) * 1.5 + Vector3(0, h[1], 0), 2.4)
		var l := SP.Latch.new()
		l.port = str(i)
		_spot(l, SH.dir(float(h[0]) - 32.0) * 1.5 + Vector3(0, 0.45, 0), 1.6)
	_spot(SP.Patch.new(), SH.on_hull(140.0, 0.15, 0.05), 2.5)
	for id in FT.ALL:
		var m := SP.Mount.new()
		m.id = id
		_spot(m, SH.on_hull(FT.ALL[id]["spot"][0], FT.ALL[id]["spot"][1], 0.12), 2.6)

func _merge() -> void:
	var stops: Array = [hull_body, parts["hand"], parts["mug"], parts["stick"], parts["blank"], parts["ports"][1]["holder"]]
	stops.append_array(parts["faults"].values())
	stops.append_array(parts["plates"])
	stops.append_array(parts["fit"].values())
	for i in 2:
		stops.append(parts["ports"][i]["pivot"])
	BD.merge(self, stops)
	BD.merge(parts["ports"][1]["holder"], stops)
	for i in 2:
		BD.merge(parts["ports"][i]["door"], [])
	for f in parts["fit"].values():
		BD.merge(f, [parts["hook"]])
	for n in parts["plates"] + [parts["blank"], parts["hand"], parts["stick"], parts["mug"]]:
		BD.merge(n, [])

# ---- the state, and asking for changes ----
func st() -> Dictionary:
	return Voyage.s.get("sys", {}).get("capsule", {}).get("ships", {}).get(crew, {})

func ask(action: String, args: Dictionary = {}) -> Dictionary:
	args["ship"] = crew
	return Voyage.request("capsule." + action, args, crew if mine else "1")

func tell(r: Dictionary) -> void:
	if str(r.get("msg", "")) != "" and world != null:
		world.say(r["msg"])

func mass() -> float:
	return FT.mass(Voyage.s.get("res", {}), st().get("fit", []))

func res(id: String) -> float:
	return float(Voyage.s.get("res", {}).get(id, 0.0))

## Put the capsule where the state says it is (after a load, or at a new stop).
func place() -> void:
	var d := st()
	if d.is_empty():
		return
	global_transform = state_pose(d)
	_posed = global_transform
	velocity = Vector3(d["vel"][0], d["vel"][1], d["vel"][2])
	flight.velocity = velocity
	flight.spin = Vector3.ZERO
	_aim = global_basis.get_rotation_quaternion()
	catching = {}
	line = {}
	reset_physics_interpolation()

static func state_pose(d: Dictionary) -> Transform3D:
	var r: Array = d["rot"]
	return Transform3D(Basis(Quaternion(r[0], r[1], r[2], r[3]).normalized()), Vector3(d["pos"][0], d["pos"][1], d["pos"][2]))

# ---- air ----
func pressurised(pos: Vector3) -> bool:
	var d := st()
	if d.is_empty() or float(d["air"]) < SY.BREATHABLE:
		return false
	var p := to_local(pos)
	if SH.inside(p):
		return true
	for i in 2:   # the short tunnel through an open, joined port
		if d["joined"].has(str(i)) and d["hatch"].get(str(i), false):
			var h: Array = [SH.HATCH, SH.SIDE_PORT][i]
			var q := p - Vector3(0, h[1], 0)
			var along := q.dot(SH.dir(h[0]))
			if along > 1.2 and along < SH.PORT_REACH + 0.25 and (q - SH.dir(h[0]) * along).length() < h[2]:
				return true
	return false

func holds(pos: Vector3) -> bool:
	return SH.inside(to_local(pos))

## Warmth of the cabin on the dial (50 is right, under 15 is dangerous, over 85 too), or -1000 outside.
func cabin_warmth(pos: Vector3) -> float:
	return float(st().get("temp", 0.0)) if holds(pos) else -1000.0

# ---- ports ----
## World transforms of this capsule's docking ports: origin on the lip, -Z outward, +Y up. "0" is the hatch, "1" the second port.
func ports() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in SY.ports_of(st()).size() if not st().is_empty() else 0:
		out.append(global_transform * port_local(i))
	return out

static func port_local(i: int) -> Transform3D:
	var h: Array = [SH.HATCH, SH.SIDE_PORT][i]
	var z := -SH.dir(h[0])
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), SH.dir(h[0]) * SH.PORT_REACH + Vector3(0, h[1], 0))

## Every other port in the region: {kind, id, port, xf, open, air}. Capsules, views with ports(), and group "docking_port".
func _find_targets() -> void:
	_targets.clear()
	if world == null:
		return
	for id in _siblings():
		var o: Node3D = _siblings()[id]
		if o == self:
			continue
		var list: Array = o.ports()
		for i in list.size():
			if not o.st()["joined"].has(str(i)):
				_targets.append({"kind": "ship", "id": id, "port": str(i), "xf": list[i]})
	var views: Dictionary = world.get("views") if world.get("views") is Dictionary else {}
	for n in views:
		if n == "capsule" or not views[n].has_method("ports"):
			continue
		var k := 0
		for e in views[n].ports():
			if e is Transform3D:
				_targets.append({"kind": "hab", "id": str(n), "port": str(k), "xf": e})
			elif e is Dictionary and e.has("xf"):
				_targets.append({"kind": "hab", "id": str(e.get("id", n)), "port": str(e.get("port", k)), "xf": e["xf"], "open": e.get("open", false), "air": e.get("air", 0.0)})
			k += 1
	for n in get_tree().get_nodes_in_group("docking_port"):
		_targets.append({"kind": "hab", "id": str(n.get("dock_id") if n.get("dock_id") != null else n.name), "port": str(n.get("dock_port") if n.get("dock_port") != null else 0),
			"xf": n.global_transform.orthonormalized(), "open": n.get("dock_open") == true, "air": float(n.get("dock_air") if n.get("dock_air") != null else 0.0)})

func _siblings() -> Dictionary:
	var v := get_parent()
	return v.ships if v != null and v.get("ships") is Dictionary else {crew: self}

## The best pairing of a free port of ours with somebody else's: {port, target, gap, facing}.
func nearest_port(reach: float) -> Dictionary:
	var best := {}
	var near := reach
	var d := st()
	var list := ports()
	for i in list.size():
		if d["joined"].has(str(i)):
			continue
		for t in _targets:
			var xf: Transform3D = t["xf"]
			var gap := list[i].origin.distance_to(xf.origin)
			if gap < near:
				near = gap
				best = {"port": i, "target": t, "gap": gap, "facing": list[i].basis.z.dot(xf.basis.z)}
	return best

## Where this capsule must be for its port `i` to sit on that port.
static func berth(xf: Transform3D, i: int) -> Transform3D:
	return Transform3D(xf.basis * FACE, xf.origin) * port_local(i).affine_inverse()

func docked() -> bool:
	return not st().get("joined", {}).is_empty()

# ---- sitting down, getting up ----
func board(player: Node) -> bool:
	if pilot != null or player == null or leaning():
		return false
	pilot = player
	_since = 0.0
	_look = Vector2.ZERO
	_mouse = Vector2.ZERO
	_aim = global_basis.get_rotation_quaternion()
	player.set("aboard", true)
	_take_view()
	play("knock", BD.EYE, -12.0)
	return true

func leave(player: Node) -> void:
	if pilot == null or (player != null and player != pilot):
		return
	if leaning():
		stop_leaning()
	var who := pilot
	pilot = null
	cmd = {}
	_give_view(who)

func _take_view() -> void:
	var now := get_viewport().get_camera_3d()
	if now != eye:
		_prev_cam = now
	eye.current = true
	if grab_mouse and DisplayServer.get_name() != "headless" and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _give_view(player: Node, at: Vector3 = Vector3(0, 0.25, 0.72)) -> void:
	if player != null and is_instance_valid(player):
		player.set("aboard", false)
		player.set("velocity", velocity)
		player.global_position = global_transform * at
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.current = true

func leaning() -> bool:
	return _lean != null

## Lean in to mend something. The mouse becomes the hand until it is done or F is pressed.
func lean(fault: Node3D, player: Node) -> void:
	if leaning() or player == null:
		return
	_lean = fault
	_lean_who = player
	_lean_left = 1.4
	_since = 0.0
	fault.at = Vector2(0.08, -0.12)
	fault.grip = false
	if player != pilot:
		_lean_from = to_local(player.global_position)
		player.set("aboard", true)
		_take_view()
		eye.global_transform = player.global_transform.orthonormalized()
	if world != null:
		world.say(fault.how())

func stop_leaning() -> void:
	var who := _lean_who
	_lean = null
	_lean_who = null
	parts["hand"].visible = false
	if who != pilot:
		_give_view(who, _lean_from)

func _on_progress(w: float, fault: Node3D) -> void:
	ask("fix", {"id": fault.id, "work": w})

func _unhandled_input(e: InputEvent) -> void:
	if (pilot == null and not leaning()) or not mine:
		return
	if e is InputEventMouseMotion and _hears():
		_mouse += e.relative
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not leaning() and _hears():
		_reach()

func _hears() -> bool:   ## false while a menu has the mouse
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not grab_mouse

## From the seat you can lean over to any broken thing you are looking at.
func _reach() -> void:
	var best: Node3D = null
	var most := 0.965
	for f in parts["faults"].values():
		var d := (-eye.global_basis.z).dot((f.global_position - eye.global_position).normalized())
		if f.broken and d > most:
			most = d
			best = f
	if best != null:
		lean(best, pilot)

func _pressed(key: Key) -> bool:   ## once per press
	var down := Input.is_physical_key_pressed(key)
	var was: bool = _keys.get(key, false)
	_keys[key] = down
	return down and not was

static func _axis(a: Key, b: Key) -> float:
	return float(Input.is_physical_key_pressed(a)) - float(Input.is_physical_key_pressed(b))

func _read_input(dt: float) -> void:
	_since += dt
	var free := _hears()
	if pilot != null and not is_instance_valid(pilot):
		pilot = null
	var f := _pressed(KEY_F)
	if leaning():
		if free:
			_lean.hand(Vector2(_mouse.x, -_mouse.y) * 0.0011, Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), dt)
		_mouse = Vector2.ZERO
		cmd = {}
		if not _lean.broken:
			_lean_left -= dt
		if (f and _since > 0.3) or _lean_left <= 0.0:
			stop_leaning()
		return
	if pilot == null:
		return
	if not free:   # a menu is open
		cmd = {}
		_mouse = Vector2.ZERO
		return
	if f and _since > 0.3:
		leave(pilot)
		return
	if _pressed(KEY_L):
		ask("lamp")
	if _pressed(KEY_X):
		ask("assist")
	if _pressed(KEY_R):
		next_radio()
	if _pressed(KEY_G):
		throw_line()
	var turn := Vector3.ZERO
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_look = (_look + _mouse * 0.0025).clamp(Vector2(-2.6, -1.3), Vector2(2.6, 1.2))
	else:
		_look = _look.lerp(Vector2.ZERO, minf(1.0, dt * 7.0))
		turn = Vector3(-_mouse.y, -_mouse.x, 0.0) * 0.0016
	_mouse = Vector2.ZERO
	cmd = {"move": Vector3(_axis(KEY_D, KEY_A), _axis(KEY_SPACE, KEY_CTRL), _axis(KEY_S, KEY_W)), "steer": turn,
		"roll": _axis(KEY_Q, KEY_E), "hard": Input.is_physical_key_pressed(KEY_SHIFT)}

# ---- radio ----
func next_radio() -> void:
	var list := get_tree().get_nodes_in_group("radio").filter(func(n: Node) -> bool: return n != self and n is Node3D and n.radio_strength(global_position) > 0.02)
	if list.is_empty():
		chosen_radio = null
		if world != null:
			world.say("Nothing on the radio. Only the hiss.")
		return
	chosen_radio = list[(list.find(chosen_radio) + 1) % list.size()]
	play("tick", BD.EYE, -10.0)
	if world != null:
		world.say("Radio: " + str(chosen_radio.radio_name))

func radio_strength(from: Vector3) -> float:   ## so the others can find this capsule
	return clampf(1.0 - from.distance_to(global_position) / 3000.0, 0.05, 1.0)

# ---- the line ----
func throw_line() -> void:
	if not st()["fit"].has("grapple_line"):
		return
	if not line.is_empty():
		line = {}
		play("knock", Vector3(0, -0.7, -2), -6.0)
		return
	var from := global_transform * Vector3(0, -0.72, -2.4)
	var q := PhysicsRayQueryParameters3D.create(from, from - global_basis.z * LINE, 1 | 2 | 8, [hull_body.get_rid(), get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	play("clunk", Vector3(0, -0.7, -2), -4.0)
	if hit.is_empty() or not hit["collider"] is Node3D:
		if world != null:
			world.say("The line comes back with nothing on it.")
		return
	var n: Node3D = hit["collider"]
	line = {"node": n, "local": n.to_local(hit["position"]), "far": from.distance_to(hit["position"])}

func _pull_line(dt: float, m: float) -> void:
	var n: Variant = line.get("node")
	if not is_instance_valid(n) or not st()["fit"].has("grapple_line"):
		line = {}
		return
	var end: Vector3 = n.to_global(line["local"])
	var from := global_transform * Vector3(0, -0.72, -2.36)
	var way := end - from
	var gap := way.length()
	if gap > LINE * 1.5:
		line = {}
		return
	way /= maxf(gap, 0.01)
	var their := Vector3.ZERO
	var light := n is RigidBody3D and not (n as RigidBody3D).freeze
	if light:
		their = (n as RigidBody3D).linear_velocity
	var closing := (flight.velocity - their).dot(way)
	var want := clampf((gap - 1.2) * 0.8, 0.0, 6.0)   # reel in, and slow down as it arrives
	var f := clampf((want - closing) * m, -LINE_PULL * 0.6, LINE_PULL)
	flight.velocity += way * f / m * dt
	var side := (flight.velocity - their) - way * (flight.velocity - their).dot(way)
	flight.velocity -= side * minf(1.0, 0.5 * dt)   # the line drags the swing out
	if light:
		(n as RigidBody3D).apply_force(-way * f, end - (n as Node3D).global_position)

# ---- moving ----
func _physics_process(dt: float) -> void:
	if Voyage.s.is_empty() or st().is_empty():
		return
	var before := global_transform
	if mine:
		_read_input(dt)
		fly(dt)
	else:
		_follow(dt)
	_hold_berth(dt)
	_carry(before)
	velocity = flight.velocity
	if mine:
		_report(dt)

## One step of flying. Tests call this directly, with `cmd` set.
func fly(dt: float) -> void:
	var d := st()
	_hit_wait -= dt
	_release -= dt
	_target_wait -= dt
	if _target_wait <= 0.0:
		_target_wait = 0.25
		_find_targets()
	if docked():
		flight.velocity = Vector3.ZERO
		flight.spin = Vector3.ZERO
		flight.jets = Vector3.ZERO
		_aim = global_basis.get_rotation_quaternion()
		catching = {}
		return
	var m := mass()
	var assist: bool = d["assist"]
	var strong := lerpf(0.35, 1.0, power) if res("charge") > 0.0 else 0.35
	var steer: Vector3 = cmd.get("steer", Vector3.ZERO)
	var c := {"move": cmd.get("move", Vector3.ZERO), "hard": cmd.get("hard", false), "assist": assist, "coast": not line.is_empty() or not catching.is_empty() or _release > 2.5}
	var err := Vector3.ZERO
	if assist:
		_aim = (_aim * Quaternion.from_euler(steer) * Quaternion(Vector3.BACK, float(cmd.get("roll", 0.0)) * 1.1 * dt)).normalized()
		if not catching.is_empty():
			_aim = _aim.slerp(catching["berth"].basis.get_rotation_quaternion(), minf(1.0, dt * 1.6))
		err = _between(global_basis.get_rotation_quaternion(), _aim)
		if err.length() > 0.9:   # don't let the hand run far ahead of a heavy ship
			_aim = (Quaternion(err.normalized(), 0.9) * global_basis.get_rotation_quaternion()).normalized()
			err = err.limit_length(0.9)
		c["turn"] = FL.rate_for(err, m, strong)
	else:
		_aim = global_basis.get_rotation_quaternion()
		c["turn"] = global_basis * ((steer * 28.0).limit_length(1.0) + Vector3(0, 0, float(cmd.get("roll", 0.0)) * 0.6))
		if not catching.is_empty():
			c["turn"] += FL.rate_for(_between(_aim, catching["berth"].basis.get_rotation_quaternion()), m, strong) - flight.spin
	flight.step(global_basis, c, m, res("propellant") - flight.used_prop, res("air") - flight.used_air, dt, strong)
	if not line.is_empty():
		_pull_line(dt, m)
	_catch(dt, m)
	if flight.velocity.length_squared() < 0.0001 and (c["move"] as Vector3) == Vector3.ZERO and assist:
		flight.velocity = Vector3.ZERO
	var w := flight.spin.length()
	if w > 0.0001:
		global_basis = (Basis(flight.spin / w, w * dt) * global_basis).orthonormalized()
	_travel(dt, m)

static func _between(from: Quaternion, to: Quaternion) -> Vector3:   ## rotation vector, world axes
	var q := (to * from.inverse()).normalized()
	if q.w < 0.0:
		q = -q
	return q.get_axis() * q.get_angle() if q.get_angle() > 0.0002 else Vector3.ZERO

func _travel(dt: float, m: float) -> void:
	var left := flight.velocity * dt
	for i in 3:
		if left.length_squared() < 1e-10:
			return
		var hit := move_and_collide(left)
		if hit == null:
			return
		var other := hit.get_collider()
		var their := hit.get_collider_velocity()
		var before := flight.velocity
		var speed := flight.strike(hit.get_normal(), hit.get_position() - global_position, m, their)
		if other is RigidBody3D:   # share the blow with loose things: a pebble is nothing, a boulder is not
			var om: float = (other as RigidBody3D).mass
			var given := (before - flight.velocity) * om / (om + m)
			flight.velocity = before.lerp(flight.velocity, om / (om + m))
			(other as RigidBody3D).apply_impulse(given * m, hit.get_position() - (other as Node3D).global_position)
			speed *= om / (om + m)
		left = hit.get_remainder().slide(hit.get_normal())
		_bump(speed, hit.get_position())

func _bump(speed: float, at: Vector3) -> void:
	if speed < 0.35 or _hit_wait > 0.0:
		return
	_hit_wait = 0.35
	if world != null:
		world.noise(at, clampf(speed / 4.0, 0.2, 3.0), "collision")
	play("bang", to_local(at), clampf(linear_to_db(speed / 6.0), -18.0, 3.0))
	if speed > SY.SAFE_SPEED:
		ask("hit", {"speed": speed})

## Two ports that come close reach for each other: a soft pull, a slow turn, and a clunk.
func _catch(dt: float, m: float) -> void:
	var was := not catching.is_empty()
	catching = {}
	if _release > 0.0 or not line.is_empty():
		return
	var n := nearest_port(CATCH)
	if n.is_empty() or float(n["facing"]) > -0.7:
		return
	var xf: Transform3D = n["target"]["xf"]
	var goal := berth(xf, n["port"])
	var way := xf.origin - ports()[n["port"]].origin
	var push: Vector3 = global_basis * (cmd.get("move", Vector3.ZERO) as Vector3)
	if push.dot(way.normalized()) < -0.3 or flight.velocity.length() > 2.5:
		return   # the pilot has other ideas
	catching = n
	catching["berth"] = goal
	if not was:
		play("tick", port_local(n["port"]).origin, -4.0)
	var gap := goal.origin - global_position
	var want := gap.normalized() * minf(0.7, gap.length() * 0.9 + 0.03)
	flight.velocity = flight.velocity.move_toward(want, CATCH_PULL / m * dt)
	if float(n["gap"]) < 0.10 and _between(global_basis.get_rotation_quaternion(), goal.basis.get_rotation_quaternion()).length() < 0.09:
		var t: Dictionary = n["target"]
		var r := ask("dock", {"port": str(n["port"]), "to": {"kind": t["kind"], "id": t["id"], "port": t["port"], "open": t.get("open", false), "air": t.get("air", 0.0)}})
		if r["ok"]:
			flight.velocity = Vector3.ZERO
			flight.spin = Vector3.ZERO
			play("clunk", port_local(n["port"]).origin, 2.0)
			if world != null:
				world.noise(xf.origin, 0.4, "docking")
		else:
			_release = 4.0
		catching = {}

## A joined capsule sits exactly on its port. Of two capsules the one with the lower id stays and the other settles on to it.
func _hold_berth(dt: float) -> void:
	var joined: Dictionary = st()["joined"]
	for p in joined:
		var j: Dictionary = joined[p]
		var xf := Transform3D.IDENTITY
		if j["kind"] == "ship":
			var o: Node3D = _siblings().get(j["id"])
			if o == null or crew < str(j["id"]) or int(j["port"]) >= o.ports().size():
				continue
			xf = o.ports()[int(j["port"])]
		else:
			var found := false
			if _targets.is_empty():
				_find_targets()
			for t in _targets:
				if t["kind"] == "hab" and t["id"] == j["id"] and t["port"] == j["port"]:
					xf = t["xf"]
					found = true
			if not found:
				continue
		global_transform = global_transform.interpolate_with(berth(xf, int(p)), 1.0 - exp(-dt * 8.0)).orthonormalized()
		return

func _follow(dt: float) -> void:
	if docked():
		return
	var d := st()
	var v := Vector3(d["vel"][0], d["vel"][1], d["vel"][2])
	flight.velocity = v
	var to := state_pose(d)
	if to.origin.distance_to(global_position) > 30.0:
		global_transform = to
		return
	global_position += v * dt
	global_transform = global_transform.interpolate_with(to, 1.0 - exp(-dt * 5.0)).orthonormalized()

## Whoever floats in the cabin goes where the cabin goes.
func _carry(before: Transform3D) -> void:
	var pl: Variant = world.get("player") if world != null else null
	if not is_instance_valid(pl) or not pl is Node3D:
		return
	if pl == pilot or pl == _lean_who:
		pl.global_position = global_transform * BD.EYE
		pl.set("velocity", velocity)
	elif global_transform != before and SH.inside(before.affine_inverse() * pl.global_position):
		pl.global_transform = global_transform * before.affine_inverse() * pl.global_transform

func _report(dt: float) -> void:
	_sync += dt
	if _sync < 0.25:
		return
	_sync = 0.0
	var used := flight.take()
	if used.x > 0.0 or used.y > 0.0:
		ask("burn", {"prop": used.x, "air": used.y})
	if not global_transform.is_equal_approx(_posed):
		_posed = global_transform
		var q := global_basis.get_rotation_quaternion()
		var v := flight.velocity
		ask("pose", {"pos": [global_position.x, global_position.y, global_position.z], "rot": [q.x, q.y, q.z, q.w], "vel": [v.x, v.y, v.z]})

func cast_off(port: int) -> void:   ## told by the view after an undock
	_release = 5.0
	flight.velocity = global_basis * port_local(port).basis.z * 0.45
	_target_wait = 0.0

# ---- showing it ----
func refresh(dt: float) -> void:
	var d := st()
	if d.is_empty():
		return
	_t += dt
	var broken: Dictionary = d["faults"]
	var wired := not broken.has("cable") and res("charge") > 0.0
	var flicker := 0.10 + 0.14 * maxf(0.0, sin(_t * 23.0) * sin(_t * 7.3) * sin(_t * 1.7))
	power = move_toward(power, 1.0 if wired else (flicker if res("charge") > 0.0 else 0.0), dt * 4.0)
	var frost := clampf(remap(float(d["temp"]), 45.0, -15.0, 0.0, 0.85), 0.0, 0.85)
	for f in parts["faults"].values():
		f.set_state(broken.has(f.id), float(broken.get(f.id, 1.0)))
		f.idle(dt, res("charge") > 0.0 and (f.id != "fan" or wired))
	_show_fit(d)
	_show_doors(d, dt)
	_show_light(d, frost)
	_show_dials(d, dt)
	_show_jets(dt)
	_show_hand_and_eye(dt)
	_show_line()
	var mug: Node3D = parts["mug"]
	mug.position = Vector3(0.72, 0.02, -0.72) + Vector3(sin(_t * 0.23), sin(_t * 0.31 + 1.0), sin(_t * 0.19 + 2.0)) * 0.07
	mug.rotation = Vector3(_t * 0.11, _t * 0.17, 0.4 + sin(_t * 0.2))

func _show_fit(d: Dictionary) -> void:
	if d["fit"] == _fit_shown:
		return
	_fit_shown = d["fit"].duplicate()
	for id in parts["fit"]:
		parts["fit"][id].visible = d["fit"].has(id)
	var two: bool = d["fit"].has("second_port")
	parts["ports"][1]["holder"].visible = two
	parts["blank"].visible = not two
	var holes: Array = [SH.WINDOW, SH.HATCH]
	if two:
		holes.append(SH.SIDE_PORT)
	for m in [parts["hull_mat"], parts["liner_mat"], parts["quilt_mat"]]:
		var v: Array[Vector4] = []
		for i in 3:
			var h := BD.hole(holes[i]) if i < holes.size() else Vector4(1, 0, 90, 0)
			if m == parts["quilt_mat"] and i < holes.size():
				h.w += 0.16
			v.append(h)
		m.set_shader_parameter("holes", v)
	_shell.shape = SH.shell([SH.HATCH, SH.SIDE_PORT] if two else [SH.HATCH])

func _show_doors(d: Dictionary, dt: float) -> void:
	for i in 2:
		var want := 1.0 if d["hatch"].get(str(i), false) else 0.0
		_open[i] = move_toward(_open[i], want, dt / 0.8)
		var e := smoothstep(0.0, 1.0, _open[i])
		var pt: Dictionary = parts["ports"][i]
		var turn: float = pt["turn"]
		pt["pivot"].rotation.y = -deg_to_rad(52.0) * e * turn
		pt["door"].rotation.z = 1.9 * e * turn
		pt["jewel"].emission_energy_multiplier = (0.4 + 1.4 * absf(sin(_t * 1.6))) * power if not d["joined"].has(str(i)) else 1.8 * power
		_door_shapes[i].set_deferred("disabled", _open[i] > 0.5 or (i == 1 and not d["fit"].has("second_port")))

func _show_light(d: Dictionary, frost: float) -> void:
	lamp_on = d["lamp"] and power > 0.05
	var arc: bool = d["fit"].has("arc_lamp")
	var on := power if d["lamp"] else 0.0
	parts["spot"].light_energy = 0.0 if arc else 5.0 * on
	parts["spot"].visible = on > 0.02 and not arc
	parts["cone"].visible = parts["spot"].visible
	parts["cone"].material_override.set_shader_parameter("power", 0.055 * on)
	parts["lamp_glow"].emission_energy_multiplier = 0.0 if arc else 5.0 * on
	parts["arc_spot"].visible = on > 0.02 and arc
	parts["arc_spot"].light_energy = 13.0 * on
	parts["arc_cone"].visible = arc and on > 0.02
	parts["arc_cone"].material_override.set_shader_parameter("power", 0.07 * on)
	parts["arc_glow"].emission_energy_multiplier = 3.0 * on
	if lamp_on != _beacon.is_in_group("beacon"):
		if lamp_on:
			_beacon.add_to_group("beacon")
		else:
			_beacon.remove_from_group("beacon")
	parts["cabin_light"].light_energy = 0.10 + 0.65 * power
	parts["dome"].emission_energy_multiplier = 0.05 + 1.6 * power
	for l in parts["porch"]:
		l.light_energy = 0.75 * power
	parts["porch_glow"].emission_energy_multiplier = 3.0 * power
	parts["dial_light"].light_energy = 0.28 * power
	parts["floor_light"].light_energy = 0.4 * power
	parts["scope_light"].light_energy = 0.12 * power
	var warm := 0.0 if d["faults"].has("valve") or res("heat") <= 0.0 or float(d["temp"]) > FT.COMFORT + 2.0 else 0.6 + 0.4 * sin(_t * 0.7)
	parts["heater"].emission_energy_multiplier = lerpf(parts["heater"].emission_energy_multiplier, warm * 1.8, 0.03)
	parts["glass"].set_shader_parameter("frost", frost)
	parts["liner_mat"].set_shader_parameter("frost", frost * 0.55)
	parts["hull_mat"].set_shader_parameter("frost", clampf(0.55 - sqrt(float(world.get("sun") if world != null and world.get("sun") != null else 0.02)) * 0.8, 0.0, 0.5))
	parts["hull_mat"].set_shader_parameter("wear", 1.0 - float(d["hull"]) / 100.0)
	for i in 3:
		parts["plates"][i].visible = float(d["hull"]) >= [70.0, 84.0, 96.0][i]
	var j: Dictionary = parts["jewels"]
	j["assist"].emission_energy_multiplier = 2.0 * power if d["assist"] else 0.0
	j["hatch"].emission_energy_multiplier = 2.5 * power if d["hatch"].values().has(true) else 0.0
	j["catch"].emission_energy_multiplier = power * (2.5 if docked() else (2.5 * absf(sin(_t * 6.0)) if not catching.is_empty() else 0.0))
	j["leak"].emission_energy_multiplier = power * 2.5 * absf(sin(_t * 3.0)) if float(d["hull"]) < SY.LEAK_BELOW else 0.0

func _needle(id: String, to: float, dt: float) -> void:
	var v: float = lerpf(_needles.get(id, 0.0), clampf(to, 0.0, 1.0), 1.0 - exp(-dt * 5.0))
	_needles[id] = v
	var m: ShaderMaterial = parts["dials"][id].material_override
	m.set_shader_parameter("value", v + sin(_t * 31.0) * 0.004 * minf(1.0, flight.jets.length()))
	m.set_shader_parameter("lit", power)

func _show_dials(d: Dictionary, dt: float) -> void:
	_needle("speed", flight.velocity.length() / SPEED_FULL, dt)
	# with its glass cracked the needle is stuck, and lies
	_needle("propellant", 0.52 if d["faults"].has("glass") else res("propellant") / FT.tank(d["fit"]), dt)
	_needle("warmth", float(d["temp"]) / 100.0, dt)
	_needle("charge", res("charge") / CHARGE_FULL, dt)
	_needle("air", float(d["air"]) / 100.0, dt)
	var r: Dictionary = parts["scopes"]["radio"]
	var rm: ShaderMaterial = r["mat"]
	rm.set_shader_parameter("lit", power)
	if chosen_radio != null and (not is_instance_valid(chosen_radio) or not chosen_radio.is_inside_tree()):
		chosen_radio = null
	if chosen_radio != null:
		var at: Vector3 = (chosen_radio as Node3D).global_position
		var l := (global_transform * BD.EYE).direction_to(at) * global_basis
		var flat := Vector2(l.x, l.y)
		var off := acos(clampf(-l.z, -1.0, 1.0)) / PI      # middle: ahead; rim: right behind
		rm.set_shader_parameter("spot", flat.normalized() * sqrt(off))
		rm.set_shader_parameter("behind", 1.0 if l.z > 0.0 else 0.0)
		rm.set_shader_parameter("strength", clampf(float(chosen_radio.radio_strength(global_position)), 0.05, 1.0))
		_text(r["text"], "%s\n%s" % [chosen_radio.radio_name, metres(global_position.distance_to(at))])
	else:
		rm.set_shader_parameter("strength", 0.0)
		_text(r["text"], "R: listen")
	var k: Dictionary = parts["scopes"]["dock"]
	var km: ShaderMaterial = k["mat"]
	km.set_shader_parameter("lit", power)
	var n := nearest_port(40.0) if mine and not docked() else {}
	if n.is_empty():
		km.set_shader_parameter("strength", 0.0)
		_text(k["text"], "Joined" if docked() else "No port near")
	else:
		# seen as the port sees it: right is right as you sit, up is up; put the ring on the cross and drift on
		var mineport: Transform3D = ports()[n["port"]]
		var t: Transform3D = n["target"]["xf"]
		var off: Vector3 = (t.origin - mineport.origin) * global_basis
		var side := off.x if n["port"] == 0 else -off.z
		km.set_shader_parameter("spot", Vector2(side, off.y).limit_length(12.0) / 12.0)
		km.set_shader_parameter("strength", 1.0)
		km.set_shader_parameter("near_", clampf(1.0 - float(n["gap"]) / 40.0, 0.0, 1.0))
		km.set_shader_parameter("roll", (mineport.basis.inverse() * t.basis.y).signed_angle_to(Vector3.UP, Vector3.BACK))
		_text(k["text"], "%.1f m%s" % [n["gap"], "" if float(n["facing"]) < -0.7 else "\nturn round"])

static func metres(d: float) -> String:
	return "%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0)

func _text(l: Label3D, t: String) -> void:
	if l.text != t:
		l.text = t
	l.visible = power > 0.3

func _show_jets(dt: float) -> void:
	var push := flight.jets   # local: the gas goes the other way
	engine_on = push.length() > 0.04
	for j in parts["jets"]:
		var a: float = maxf(0.0, -(j["way"] as Vector3).dot(push))
		j["node"].visible = a > 0.03
		if a > 0.03:
			j["mat"].set_shader_parameter("power", minf(a, 2.0) * (0.55 + 0.25 * sin(_t * 47.0 + a)))
			(j["node"] as Node3D).scale.y = 0.6 + 0.4 * minf(a, 2.0)
	var stick: Node3D = parts["stick"]
	var lean_ := Vector3(push.z * 0.25, 0, -push.x * 0.25)
	stick.rotation = stick.rotation.lerp(lean_, minf(1.0, dt * 8.0))
	_level("jet", clampf(push.length(), 0.0, 1.6) / 1.6, dt)
	_level("fan", parts["faults"]["fan"].speed / 15.0 * 0.5, dt)
	_level("reel", 0.5 if not line.is_empty() and flight.velocity.length() > 0.4 else 0.0, dt)
	_noise_wait -= dt
	if engine_on and _noise_wait <= 0.0 and mine and world != null:
		_noise_wait = 0.5
		world.noise(global_position, 0.25 + 0.5 * push.length(), "engine")

func _show_hand_and_eye(dt: float) -> void:
	if not mine or not eye.current:
		return
	var goal: Transform3D
	eye.fov = lerpf(eye.fov, 52.0 if leaning() else 80.0, 1.0 - exp(-dt * 7.0))
	if leaning():
		var h: Node3D = parts["hand"]
		h.visible = true
		var f := _lean
		h.global_transform = f.global_transform * Transform3D(Basis.IDENTITY, Vector3(f.at.x, f.at.y - 0.0, f.hand_z + (0.0 if f.grip else 0.04)))
		goal = global_transform.affine_inverse() * f.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.66))
		eye.transform = eye.transform.orthonormalized().interpolate_with(goal, 1.0 - exp(-dt * 7.0))
	else:
		goal = Transform3D(Basis.from_euler(Vector3(-0.19 - _look.y, -_look.x, 0)), BD.EYE)
		if engine_on:
			goal.origin += Vector3(sin(_t * 61.0), sin(_t * 53.0), 0) * 0.0009 * flight.jets.length()
		eye.transform = eye.transform.orthonormalized().interpolate_with(goal, 1.0 - exp(-dt * 18.0))

func _show_line() -> void:
	_rope.visible = not line.is_empty()
	parts["hook"].visible = line.is_empty()
	if line.is_empty() or not is_instance_valid(line["node"]):
		return
	var a := global_transform * Vector3(0, -0.72, -2.36)
	var b: Vector3 = line["node"].to_global(line["local"])
	var d := b - a
	if d.length() < 0.05:
		return
	_rope.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(1, d.length(), 1)), (a + b) * 0.5)

# ---- sound ----
func _loop(kind: String) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = SND.get_sound(kind)
	a.volume_db = -60.0
	a.max_distance = 60.0
	a.position = parts["faults"]["fan"].position if kind == "fan" else Vector3(0, -1.0, 0)
	add_child(a)
	_sounds[kind] = a

func _level(kind: String, v: float, dt: float) -> void:
	var a: AudioStreamPlayer3D = _sounds[kind]
	var now := lerpf(db_to_linear(a.volume_db), v * 0.6, minf(1.0, dt * 9.0))
	a.volume_db = linear_to_db(maxf(now, 0.0005))
	if now > 0.004 and not a.playing:
		a.play()
	elif now <= 0.002 and a.playing:
		a.stop()

func play(kind: String, at: Vector3 = Vector3.ZERO, db: float = 0.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = SND.get_sound(kind)
	a.volume_db = db
	a.max_distance = 60.0
	a.position = at
	a.finished.connect(a.queue_free)
	add_child(a)
	a.play()

func ice_mesh() -> Mesh:
	return BD.ice_mesh()

func ice_material() -> ShaderMaterial:
	return BD.ice_material()
