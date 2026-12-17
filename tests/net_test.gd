extends SceneTree
## Two-instance ENet test (run via harness/net_test.sh).
##   --role=host : hosts, waits for the client, checks the client's ship shows up at the right
##                 ABSOLUTE position after the client's floating origin has shifted.
##   --role=client : joins, teleports up and fast so the world re-centres, parks, reports its truth.
## godot --headless --path . -s res://tests/net_test.gd -- --role=host --port=7790

const TOL := 2.0
var role := "host"
var port := 7790
var game: Node
var t0 := 0.0
var phase := 0
var phase_t := 0.0
var truth := {}
var done := false

func _initialize() -> void:
	_setup.call_deferred()

func _setup() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.substr(7)
		if a.begins_with("--port="): port = int(a.substr(7))
	t0 = Time.get_ticks_msec() / 1000.0
	var net: Node = root.get_node("Net")
	if role == "host":
		if net.host(port) != OK:
			_fail("host could not open port")
			return
	else:
		if net.join("127.0.0.1", port) != OK:
			_fail("client could not connect")
			return
	net.note_received.connect(func(_id, n): truth = n)
	var G = load("res://scripts/game.gd")
	game = G.new()
	game.autostart = true
	root.add_child(game)

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0 - t0

func _fail(msg: String) -> void:
	print("FAIL ", msg)
	print("NET_RESULT FAIL")
	done = true
	quit(1)

func _next(p: int) -> void:
	phase = p
	phase_t = _now()

func _process(_d: float) -> bool:
	if done or game == null:
		return false
	var net: Node = root.get_node("Net")
	if _now() > 60.0:
		_fail("timeout in phase %d" % phase)
		return false
	var rs: Node = game.remote_ships
	if role == "host":
		match phase:
			0:
				if net.players.size() >= 2 and rs.remotes.size() == 1:
					print("PASS client joined, remote ship spawned")
					_next(1)
			1:
				if not truth.is_empty():
					_next(2)   # let the last poses land
			2:
				if _now() - phase_t > 1.5:
					var id: int = rs.remotes.keys()[0]
					var got: PackedFloat64Array = rs.remote_abs(id)
					var want: PackedFloat64Array = truth["abs"]
					var err := Vector3(got[0] - want[0], got[1] - want[1], got[2] - want[2]).length()
					print("client shifts=%d abs_dist=%.0f m  host origin_shifts=%d" % [int(truth["shifts"]), Vector3(want[0], want[1], want[2]).length(), game.origin_shifts])
					var ok := true
					if int(truth["shifts"]) < 1:
						print("FAIL client never crossed a floating-origin shift"); ok = false
					if game.origin_shifts != 0:
						print("FAIL host unexpectedly shifted"); ok = false
					print(("PASS" if err <= TOL else "FAIL") + " remote ship absolute position error %.3f m (tol %.1f)" % [err, TOL])
					ok = ok and err <= TOL
					print("NET_RESULT ", "PASS" if ok else "FAIL")
					done = true
					quit(0 if ok else 1)
	else:
		match phase:
			0:
				if net.players.size() >= 2:
					game.ship_input.scripted = true
					game.ship_input.throttle = 0.0
					_next(1)
			1:
				if _now() - phase_t > 1.0:
					game.start_flight()
					game.ship.teleport(Vector3(0, 11000.0, 0), game.ship.global_basis, Vector3(0, 0, -9000.0))
					_next(2)
			2:
				if game.origin_shifts >= 1 and _now() - phase_t > 1.0:
					game.ship.frozen = true
					game.ship.velocity = Vector3.ZERO
					_next(3)
			3:
				if _now() - phase_t > 2.5:
					net.send_note({"abs": game.abs_of(game.ship.global_position), "shifts": game.origin_shifts})
					print("client sent truth, shifts=", game.origin_shifts)
					_next(4)
			4:
				if _now() - phase_t > 4.0:
					done = true
					quit(0)
	return false
