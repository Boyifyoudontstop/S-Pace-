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
var notes := {}
var warned := 0
var req_result := {}
var host_ok := true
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
	net.note_received.connect(func(_id, n): notes.merge(n, true); if n.has("abs"): truth = n)
	root.get_node("Sim").event_warned.connect(func(_i): warned += 1)
	root.get_node("Sim").request_done.connect(func(_r, _a, _g, res): req_result = res)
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
	if _now() > 90.0:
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
					host_ok = ok
					_next(3)
			3:
				if notes.has("mined"):
					var res: Dictionary = root.get_node("Sim").state()["res"]
					var c := float(res.get("ice", 0.0)) > 0.0
					print(("PASS" if c else "FAIL") + " client mine request changed host resources (ice=%.1f)" % float(res.get("ice", 0.0)))
					host_ok = host_ok and c
					root.get_node("Sim").request("mine", {"debris": "iron_rock"}, "1")
					root.get_node("Sim").running = true   # the game scene normally starts the sim
					root.get_node("Sim").core.trigger_event("micrometeoroid_storm")
					net.send_note({"host_mined": true})
					_next(4)
			4:
				if notes.has("client_saw"):
					var ok2: bool = bool(notes["client_saw"])
					print(("PASS" if ok2 else "FAIL") + " host resource change + event warning reached the client")
					host_ok = host_ok and ok2
					print("NET_RESULT ", "PASS" if host_ok else "FAIL")
					done = true
					quit(0 if host_ok else 1)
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
				if _now() - phase_t > 1.5:
					var r: Dictionary = root.get_node("Sim").request("mine", {"debris": "ice_chunk"}, str(net.local_id()))
					print("client request returned: ", r)
					_next(5)
			5:
				if not req_result.is_empty():
					print(("PASS" if req_result.get("ok", false) else "FAIL") + " host answered the client's mine request: ", req_result.get("yields", {}))
					net.send_note({"mined": true})
					_next(6)
			6:
				if notes.has("host_mined"):
					_next(7)
			7:
				if _now() - phase_t > 1.0:
					var res: Dictionary = root.get_node("Sim").state()["res"]
					var ok := float(res.get("iron_ore", 0.0)) > 0.0 and float(res.get("ice", 0.0)) > 0.0 and warned >= 1
					print((("PASS" if ok else "FAIL")) + " client sees host state (iron_ore=%.1f ice=%.1f warnings=%d)" % [float(res.get("iron_ore", 0.0)), float(res.get("ice", 0.0)), warned])
					net.send_note({"client_saw": ok})
					_next(8)
			8:
				if _now() - phase_t > 1.5:
					done = true
					quit(0)
	return false
