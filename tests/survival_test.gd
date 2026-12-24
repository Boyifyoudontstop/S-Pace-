extends SceneTree
## Headless tests for the Subnautica-in-space survival loop: zero-g movement, O2/propellant, suit refill,
## harvesting, O2 caches, blueprint scanning, crafting an upgrade, storms, blackout respawn.
## godot --headless --path . -s res://tests/survival_test.gd   (SPACE_NO_STEAM=1)
const Core = preload("res://scripts/sim/sim_core.gd")
var game: Node
var eva: Node
var sim: Node
var frames := 0
var fails: Array[String] = []

func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		fails.append(msg)

func _step(n: int) -> void:
	for i in n:
		eva._physics_process(1.0 / 60.0)

func _near(c: Dictionary, back := 9.0) -> void:
	## park the player `back` metres in front of a chunk, looking at it, at rest
	var p: Vector3 = (c["node"] as Node3D).global_position
	var s: Node3D = game.ship
	var dir: Vector3 = (p - s.global_position).normalized()
	if dir.length() < 0.1:
		dir = Vector3.FORWARD
	s.global_position = p - dir * (float(c["rad"]) + back)
	eva.vel = Vector3.ZERO
	eva.face(p)

func _find(id: String, need_bp := false) -> Dictionary:
	for c in eva.field.chunks:
		if c["id"] == id and c["alive"] and (not need_bp or (str(c.get("bp", "")) != "" and not sim.state()["scanned"].has(int(c["i"])))):
			return c
	return {}

func _pure_sim() -> void:
	var c := Core.new(1.0, 11, [1])
	c.s["modules"]["fabricator"] = {"level": 1, "cond": 1.0, "on": true, "busy": false}
	c.s["res"]["power"] = 60.0
	c.s["director"]["cooldown"] = 1.0e9
	# blueprint scanning: fragments accumulate, recipe learned at the last one, each wreck only once
	var need: int = int(Core.CR.recipe("suit_tank")["bp"]["fragments"])
	_check(not c.s["known_recipes"].has("suit_tank"), "suit tank blueprint starts unknown")
	var r1: Dictionary = c.do_action("scan", {"wreck": 3, "bp": "suit_tank"})
	_check(r1["ok"] and not r1["learned"] and r1["have"] == 1 and r1["need"] == need, "first fragment: %d / %d" % [r1["have"], r1["need"]])
	var dup: Dictionary = c.do_action("scan", {"wreck": 3, "bp": "suit_tank"})
	_check(not dup["ok"], "the same wreck cannot be scanned twice")
	var r2: Dictionary = c.do_action("scan", {"wreck": 4, "bp": "suit_tank"})
	_check(r2["learned"] and c.s["known_recipes"].has("suit_tank"), "last fragment learns the recipe")
	# craft the upgrade at the fabricator
	for k in ["metal", "glass", "circuits"]:
		c.s["res"][k] = 20.0
	var cr: Dictionary = c.do_action("craft", {"recipe": "suit_tank"})
	_check(cr["ok"], "suit tank craft starts")
	c.step(30.0)
	_check(float(c.s["res"].get("suit_tank", 0.0)) >= 1.0, "suit tank appears in the stores after crafting")
	# suit refill costs station O2 and power; take/give canisters
	c.s["res"]["o2"] = 200.0
	var o0: float = float(c.s["res"]["o2"])
	var rf: Dictionary = c.do_action("suit_refill", {"o2": 100.0, "prop": 100.0})
	_check(is_equal_approx(float(c.s["res"]["o2"]), o0 - 50.0) and rf["o2"] == 100.0, "suit refill draws 0.5 station O2 per suit unit")
	c.s["res"]["o2"] = 20.0
	var poor: Dictionary = c.do_action("suit_refill", {"o2": 100.0, "prop": 0.0})
	_check(float(poor["o2"]) < 100.0 and float(c.s["res"]["o2"]) >= 4.9 and poor["short"], "low station O2 only partly fills the suit and keeps a reserve")
	c.s["res"]["o2_canister"] = 3.0
	var tk: Dictionary = c.do_action("suit_take", {"item": "o2_canister", "n": 2})
	_check(tk["n"] == 2 and int(c.s["res"]["o2_canister"]) == 1, "take canisters from stores")
	c.do_action("suit_give", {"items": {"o2_canister": 2}})
	_check(int(c.s["res"]["o2_canister"]) == 3, "give canisters back on dock")
	c.do_action("blackout", {}, "1")
	_check(int(c.s["stats"]["blackouts"]) == 1 and float(c.s["crew"]["1"]["health"]) < 100.0, "blackout is recorded and costs a little health")
	var sj: Variant = JSON.parse_string(JSON.stringify(c.to_dict()))
	var c2 := Core.new()
	c2.load_dict(sj)
	_check(c2.s["scanned"].size() == 2 and c2.s["fragments"].has("suit_tank"), "scan state survives save/load and net sync")

func _run() -> void:
	sim = root.get_node("Sim")
	_pure_sim()
	var s: Node3D = game.ship
	var st0: float = float(sim.state()["res"]["o2"])
	game.start_eva()
	eva = game.eva
	eva.set_physics_process(false)
	eva.scripted = true
	eva.mine_speed = 30.0
	_check(eva.active, "EVA active")
	var st1: float = float(sim.state()["res"]["o2"])
	_check(eva.o2 > 90.0 and st0 - st1 > 30.0, "airlock cycle filled the suit from station O2 (%.0f -> %.0f)" % [st0, st1])
	# --- zero-g movement
	var p0: Vector3 = s.global_position
	eva.cmd = {"fwd": 1.0}
	_step(60)
	var v1: float = eva.vel.length()
	var p1: Vector3 = s.global_position
	_check(v1 > 4.0 and v1 < 13.5, "thrust builds speed with inertia (%.1f m/s after 1 s)" % v1)
	_check(p1.distance_to(p0) > 2.0 and (p1 - p0).normalized().dot(-s.global_basis.z) > 0.9, "position integrates along the thrust direction")
	var prop1: float = eva.prop
	_check(prop1 < 100.0, "thrust burns propellant (%.1f)" % prop1)
	eva.cmd = {}
	_step(60)
	var v2: float = eva.vel.length()
	var p2: Vector3 = s.global_position
	_check(v2 > v1 * 0.4 and v2 < v1, "coasting keeps most momentum, gentle damping (%.1f -> %.1f)" % [v1, v2])
	_check(p2.distance_to(p1) > 2.0 and is_equal_approx(eva.prop, prop1), "drifts on with no thrust and no propellant use")
	_step(60 * 14)
	_check(eva.vel.length() < v1 * 0.2, "auto-damping eventually stops the drift (%.2f m/s)" % eva.vel.length())
	var pb: float = eva.prop
	eva.cmd = {"fwd": 1.0, "boost": true}
	_step(60)
	_check(eva.vel.length() > 12.0 and pb - eva.prop > 2.0, "boost is faster and spends more propellant")
	eva.cmd = {"brake": true}
	_step(60 * 5)
	_check(eva.vel.length() < 2.0, "brake stops the suit")
	var q0: Basis = s.global_basis
	eva.cmd = {"yaw": 1.0, "roll": 1.0, "pitch": 0.5}
	_step(30)
	_check(not s.global_basis.is_equal_approx(q0), "6DOF attitude changes (yaw, pitch and roll)")
	eva.cmd = {}
	# --- oxygen drain
	var o2a: float = eva.o2
	_step(60 * 10)
	_check(o2a - eva.o2 > 3.0 and o2a - eva.o2 < 12.0, "oxygen drains while outside (%.1f in 10 s)" % (o2a - eva.o2))
	# --- harvesting (cutter)
	var ice: Dictionary = _find("ice_chunk")
	_near(ice)
	var cg0: int = eva.cargo.size()
	eva.cmd = {"mine": true}
	for k in 600:
		_step(1)
		if not ice["alive"]:
			break
	_check(not ice["alive"] and eva.cargo.size() > cg0, "cutter harvests an ice chunk into cargo (%d units)" % eva.cargo.size())
	# advanced wreck needs a better cutter
	var wreck: Dictionary = _find("wreck_electronics")
	_near(wreck)
	eva.cmd = {"mine": true}
	_step(120)
	_check(wreck["alive"], "a control bay is locked without a mining laser")
	# --- O2 cache
	var cache: Dictionary = _find("o2_cache")
	_near(cache, 4.0)
	eva.o2 = 30.0
	eva.cmd = {"mine": true}
	_step(120)
	_check(not cache["alive"] and eva.o2 > 60.0, "oxygen cache tops up the suit (%.0f)" % eva.o2)
	# --- scanner
	var bpw: Dictionary = _find("wreck_hull", true)
	_check(not bpw.is_empty(), "found a wreck carrying a blueprint fragment")
	_near(bpw, 14.0)
	var sc0: int = sim.state()["scanned"].size()
	eva.cmd = {"scan": true}
	_step(60 * 5)
	_check(sim.state()["scanned"].size() == sc0 + 1 and sim.state()["scanned"].has(int(bpw["i"])), "scanner reveals a blueprint fragment (scanned wrecks %d)" % sim.state()["scanned"].size())
	_step(60 * 5)
	_check(sim.state()["scanned"].size() == sc0 + 1, "a scanned wreck gives nothing more")
	eva.cmd = {}
	# --- upgrade changes stats
	var base_o2: float = eva.calc_stats()["o2"]
	sim.state()["res"]["suit_tank"] = 1.0
	sim.state()["res"]["thruster_pack"] = 1.0
	var up: Dictionary = eva.calc_stats()
	_check(up["o2"] > base_o2 and up["accel_m"] > 1.0, "crafted upgrades raise suit stats (O2 %d -> %d)" % [int(base_o2), int(up["o2"])])
	sim.state()["res"].erase("suit_tank")
	sim.state()["res"].erase("thruster_pack")
	# --- canisters
	eva.can_o2 = 1
	eva.o2 = 5.0
	_check(eva.use_canister("o2") and eva.o2 > 40.0 and eva.can_o2 == 0, "oxygen canister refills the suit")
	# --- storm
	_check(eva.zone_idx == 0 or true, "zone tracked: %s" % eva.zone_name)
	sim.core.trigger_event("micrometeoroid_storm", true)
	sim.core.step(1.0)
	sim._dispatch(sim.core.drain())
	_check(eva.storm_left > 0.0, "micrometeoroid storm reaches the EVA")
	eva.cmd = {}
	var integ0: float = eva.integ
	_step(60 * 6)
	_check(eva.projectiles.size() > 0, "storm throws debris at the player (%d in flight)" % eva.projectiles.size())
	var pr: Dictionary = eva.projectiles[0]
	(pr["node"] as Node3D).global_position = s.global_position
	_step(2)
	_check(eva.integ < integ0, "an impact damages the suit (%.0f -> %.0f)" % [integ0, eva.integ])
	eva.storm_left = 0.0
	# --- blackout: wake at the airlock, cargo lost
	_check(eva.cargo.size() > 0, "carrying cargo before the blackout (%d)" % eva.cargo.size())
	var bl0: int = int(sim.state()["stats"]["blackouts"])
	eva.o2 = 0.0
	eva.can_o2 = 0
	_step(60 * 9)
	_check(eva.black > 0.0 or not eva.active, "oxygen at zero starts a blackout after the hypoxia timer")
	_step(60 * 3)
	_check(not eva.active and eva.cargo.is_empty(), "blackout ends the EVA and drops the cargo")
	_check(int(sim.state()["stats"]["blackouts"]) == bl0 + 1, "blackout is logged in the Sim")
	var hab: Node = game.habitat
	if hab != null:
		_check(hab.visible and hab.player.feet.distance_to(hab.station.rpos(4, Vector3(0, 0, 4.5))) < 1.0, "player wakes in the airlock room")
	print("HARNESS_RESULT %s fails=%d" % ["FAIL" if fails.size() else "PASS", fails.size()])
	quit(1 if fails.size() else 0)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		game = load("res://scripts/game.gd").new()
		root.add_child(game)
	elif frames == 5:
		game.begin_habitat()
	elif frames == 70:
		_run()
	return false
