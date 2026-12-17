extends Node
## Multiplayer ship sync. Sends the local ship's pose at ~20 Hz and drives one ship per remote pilot
## through Ship.apply_net_state, smoothed (dead reckoning + exponential follow).
##
## Positions travel in a shared ABSOLUTE frame: every client has its own floating origin that moves
## each time the world re-centres (game.origin_abs, float64 sum of every shift). A pose carries
## `o` (sender's origin_abs as PackedFloat64Array) and `p` (local float32 position); the receiver
## computes absolute = o + p and converts to its own local frame with the float64 difference, so
## ships stay in the right place no matter who has re-centred how often.

const SEND_HZ := 20.0
const PAD_SPACING := 16.0
const SNAP_DIST := 3000.0
const FOLLOW := 10.0

var game: Node
var remotes := {}        # peer id -> Dictionary(ship, abs, vel, q, thr, boost, at)
var _acc := 0.0
var _slot := -1
var _pads := {}

func _ready() -> void:
	Net.pose_received.connect(_on_pose)
	Net.lobby_changed.connect(_reconcile)
	Net.server_lost.connect(_reconcile)
	_reconcile.call_deferred()

static func slot_z(slot: int) -> float:
	# 0, +1, -1, +2, -2 ... pads along the deck, away from the gantry
	return float((slot + 1) / 2) * PAD_SPACING * (1.0 if slot % 2 == 1 else -1.0)

func my_slot() -> int:
	var ids: Array = Net.players.keys()
	ids.sort()
	var i := ids.find(Net.local_id())
	return maxi(i, 0)

func _reconcile() -> void:
	if game == null or game.ship == null:
		return
	var want := {}
	for id in Net.players:
		if int(id) != Net.local_id():
			want[int(id)] = true
	for id in remotes.keys():
		if not want.has(id):
			_remove(id)
	for id in want:
		if not remotes.has(id):
			_add(id)
	var s := my_slot()
	if s != _slot and not game.started:
		_slot = s
		game.place_on_pad(game.ship, s)
	# park everyone who has not reported yet on their own pad
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in remotes:
		var r: Dictionary = remotes[id]
		if not r.has_pose:
			game.place_on_pad(r.ship, ids.find(id))

func _add(id: int) -> void:
	var s: Node3D = game.spawn_ship(id, false)
	remotes[id] = {"ship": s, "abs": PackedFloat64Array([0, 0, 0]), "vel": Vector3.ZERO, "q": Quaternion.IDENTITY,
		"thr": 0.0, "boost": false, "at": 0.0, "has_pose": false}

func _remove(id: int) -> void:
	var r: Dictionary = remotes[id]
	if is_instance_valid(r.ship):
		r.ship.queue_free()
	remotes.erase(id)

func remote_name(id: int) -> String:
	return String(Net.players.get(id, "Pilot"))

func _on_pose(id: int, d: Dictionary) -> void:
	if not remotes.has(id):
		return
	var o: PackedFloat64Array = d["o"]
	var p: Vector3 = d["p"]
	var r: Dictionary = remotes[id]
	r.abs = PackedFloat64Array([o[0] + p.x, o[1] + p.y, o[2] + p.z])
	r.vel = d["v"]
	r.q = d["q"]
	r.thr = d["t"]
	r.boost = d["b"]
	r.at = Time.get_ticks_msec() / 1000.0
	if not r.has_pose:
		r.has_pose = true
		r.first = true

func _physics_process(delta: float) -> void:
	if game == null or game.ship == null or not Net.online:
		return
	_acc += delta
	if _acc >= 1.0 / SEND_HZ:
		_acc = fmod(_acc, 1.0 / SEND_HZ)
		var st: Dictionary = game.ship.get_net_state()
		st["o"] = game.origin_abs
		Net.send_pose(st)

func _process(delta: float) -> void:
	if game == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var k := 1.0 - exp(-delta * FOLLOW)
	for id in remotes:
		var r: Dictionary = remotes[id]
		if not r.has_pose or not is_instance_valid(r.ship):
			continue
		var age := clampf(now - float(r.at), 0.0, 0.3)
		var v: Vector3 = r.vel
		var a: PackedFloat64Array = r.abs
		var target: Vector3 = game.local_of(PackedFloat64Array([a[0] + v.x * age, a[1] + v.y * age, a[2] + v.z * age]))
		var ship: Node3D = r.ship
		var pos: Vector3 = target
		var q: Quaternion = r.q
		if not r.get("first", false) and ship.global_position.distance_to(target) < SNAP_DIST:
			pos = ship.global_position.lerp(target, k)
			q = ship.global_basis.get_rotation_quaternion().slerp(r.q, k)
		r.first = false
		ship.apply_net_state({"p": pos, "q": q, "v": v, "t": r.thr, "b": r.boost})

## Absolute position of a remote ship as currently shown (for tests).
func remote_abs(id: int) -> PackedFloat64Array:
	return game.abs_of(remotes[id].ship.global_position)

func ensure_pad(slot: int) -> void:
	if slot <= 0 or _pads.has(slot) or game.celestial == null:
		return
	var home: MeshInstance3D = game.celestial.home
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 7.0
	cyl.bottom_radius = 7.5
	cyl.height = 0.3
	mi.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.12, 0.16)
	m.roughness = 0.5
	mi.material_override = m
	var inner := MeshInstance3D.new()
	var ic := CylinderMesh.new()
	ic.top_radius = 5.6
	ic.bottom_radius = 5.6
	ic.height = 0.34
	inner.mesh = ic
	var m2 := StandardMaterial3D.new()
	m2.albedo_color = Color(0.93, 0.88, 0.76)
	m2.roughness = 0.7
	inner.material_override = m2
	mi.add_child(inner)
	mi.position = Vector3(0, home.mesh.get_aabb().size.y * 0.5 + 1.3, slot_z(slot))
	home.add_child(mi)
	_pads[slot] = mi
