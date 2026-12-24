extends SceneTree
## The capsule: how it flies, what mass does to it, mending, fitting, air, docking, several ships, and saving.
const FL = preload("res://scripts/voyage/capsule/flight.gd")
const FT = preload("res://scripts/voyage/capsule/fits.gd")
const DT := 1.0 / 60.0
var fails := 0
var v: Node
var w: Node3D
var c: Node3D
var lines: Array[String] = []

class Hab extends Node3D:    ## a stand-in for something fixed with a port
	var dock_id := "hab_a"
	var dock_port := "0"
	var dock_open := false
	var dock_air := 100.0
class Man extends Node3D:    ## a stand-in for the player
	var aboard := false
	var velocity := Vector3.ZERO
	var pushed := Vector3.ZERO
	func push(i: Vector3) -> void:
		pushed += i

func ck(name: String, ok: bool, more: String = "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else "  " + more))
	fails += 0 if ok else 1

func near(a: float, b: float, e: float) -> bool:
	return absf(a - b) <= e

func ship(id: String = "1") -> Dictionary:
	return v.s["sys"]["capsule"]["ships"][id]

func res(id: String) -> float:
	return float(v.s["res"].get(id, 0.0))

func ask(a: String, args: Dictionary = {}) -> Dictionary:
	return v.request("capsule." + a, args)

func fresh(crew: Array = ["1"]) -> void:
	v.new_game(11, crew)
	v.running = false
	v.s["res"] = {}
	for k in v.table("supplies")["start"]:
		v.s["res"][k] = float(v.table("supplies")["start"][k])

func ticks(secs: float) -> void:
	for i in int(secs * 4.0):
		v.step(0.25)

func _initialize() -> void:
	_run()

func burn(m: float, secs: float, cmd: Dictionary, prop: float = 1000.0, air: float = 0.0) -> RefCounted:
	var f := FL.new()
	for i in int(round(secs / DT)):
		f.step(Basis.IDENTITY, cmd, m, prop - f.used_prop, air - f.used_air, DT)
	return f

func _flight() -> void:
	var go := {"move": Vector3(0, 0, -1), "assist": false}
	var a := burn(2000.0, 4.0, go)
	ck("4 s ahead at 2000 kg gives 9.6 m/s", near(-a.velocity.z, 9.6, 0.05), str(a.velocity))
	var b := burn(4000.0, 4.0, go)
	ck("twice the mass, half the speed", near(b.velocity.z * 2.0, a.velocity.z, 0.05))
	ck("the same push burns the same propellant", near(a.used_prop, 1.4, 0.01) and near(b.used_prop, a.used_prop, 0.001), str(a.used_prop))
	var h := burn(2000.0, 4.0, {"move": Vector3(0, 0, -1), "assist": false, "hard": true})
	ck("a hard burn pushes twice as hard and costs 3.2 times as much", near(h.velocity.z, a.velocity.z * 2.0, 0.1) and near(h.used_prop / a.used_prop, 3.2, 0.02))
	for i in 300:
		a.step(Basis.IDENTITY, {"move": Vector3.ZERO, "assist": false}, 2000.0, 100.0, 0.0, DT)
	ck("without the assist it drifts for ever, for free", near(-a.velocity.z, 9.6, 0.05) and near(a.used_prop, 1.4, 0.01))
	for i in 900:
		a.step(Basis.IDENTITY, {"move": Vector3.ZERO, "assist": true}, 2000.0, 100.0, 0.0, DT)
	ck("the assist brings it to rest, and that costs propellant", a.velocity.length() < 0.02 and a.used_prop > 2.5, "%s %s" % [a.velocity, a.used_prop])
	var top := burn(2000.0, 40.0, {"move": Vector3(0, 0, -1), "assist": true})
	ck("the assist holds cruising speed", near(-top.velocity.z, FL.CRUISE, 0.6), str(top.velocity))
	var dry := burn(2000.0, 4.0, go, 0.5)
	ck("a burn stops when the tanks are dry", near(dry.used_prop, 0.5, 0.0001) and -dry.velocity.z < 3.6, str(dry.velocity))
	var cough := burn(2000.0, 4.0, go, 0.0, 10.0)
	ck("dry tanks leave a small push from the cabin air", near(-cough.velocity.z, 9.6 * FL.COLD, 0.05) and cough.used_air > 0.0, str(cough.velocity))
	ck("no propellant and no air: no push", burn(2000.0, 4.0, go, 0.0, 0.0).velocity == Vector3.ZERO)
	# turning: swing 90 degrees and stop there
	for m in [1800.0, 5000.0]:
		var f := FL.new()
		var angle := 0.0
		var most := 0.0
		var t := 0.0
		for i in 1800:
			f.step(Basis.IDENTITY, {"turn": FL.rate_for(Vector3(0, PI / 2 - angle, 0), m), "assist": true}, m, 0.0, 0.0, DT)
			angle += f.spin.y * DT
			most = maxf(most, angle)
			if absf(angle - PI / 2) > 0.02:
				t = i * DT
		ck("a %d kg capsule turns a quarter and settles (%.1f s)" % [m, t], near(angle, PI / 2, 0.01) and most < PI / 2 + 0.03 and t < 6.0, "%f %f" % [angle, most])
	var spun := burn(2000.0, 1.0, {"turn": Vector3(0, 1, 0), "assist": false})
	var before: float = spun.spin.y
	for i in 120:
		spun.step(Basis.IDENTITY, {"assist": false}, 2000.0, 1.0, 0.0, DT)
	ck("without the assist a spin keeps spinning", before > 0.5 and near(spun.spin.y, before, 0.001))
	var hit := FL.new()
	hit.velocity = Vector3(0, 0, -5)
	var sp := hit.strike(Vector3.BACK, Vector3(0, 0, -2), 2000.0)
	ck("a bump reports its speed and bounces back softly", near(sp, 5.0, 0.01) and near(hit.velocity.z, 1.75, 0.01))

func _mass() -> void:
	fresh()
	var light := FT.mass(v.s["res"], [])
	v.s["res"]["iron"] = 60.0
	ck("60 iron weighs 900 kg", near(FT.mass(v.s["res"], []) - light, 900.0, 0.1))
	ck("fittings weigh something", near(FT.mass({}, ["big_tanks"]) - FT.mass({}, []), 160.0, 0.1))
	c.place()
	c.cmd = {"move": Vector3(0, 0, -1)}
	ask("assist", {"on": false})
	for i in 60:
		c.fly(DT)
	var heavy: float = c.flight.velocity.length()
	v.s["res"]["iron"] = 0.0
	c.place()
	for i in 60:
		c.fly(DT)
	ck("a full hold makes the real capsule sluggish", c.flight.velocity.length() > heavy * 1.35, "%f %f" % [heavy, c.flight.velocity.length()])
	var had := res("propellant")
	c.flight.take()
	for i in 60:
		c.fly(DT)
	c._report(1.0)
	ck("burning goes through a request and is taken from the hold", near(had - res("propellant"), 0.35, 0.01), str(had - res("propellant")))
	ck("the state knows where it flew", Vector3(ship()["pos"][0], ship()["pos"][1], ship()["pos"][2]).distance_to(c.global_position) < 0.001 and c.global_position.z < -1.0)
	ck("burning more than there is empties the tank and says so", not ask("burn", {"prop": 500.0})["ok"] and res("propellant") == 0.0)
	c.cmd = {}
	fresh()
	c.place()

func _crash() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(20, 20, 2)
	cs.shape = b
	wall.add_child(cs)
	wall.position = Vector3(0, 0, -12)
	w.add_child(wall)
	var heard := [0]
	w.noise_made.connect(func(_p: Vector3, _l: float, k: String) -> void: heard[0] += 1 if k == "collision" else 0)
	await physics_frame
	ask("fix", {"id": "cable", "work": 1.0})
	c.place()
	ask("assist", {"on": false})
	c.flight.velocity = Vector3(0, 0, -8)
	var hull := float(ship()["hull"])
	for i in 120:
		await physics_frame
	ck("it stops at a wall and bounces", c.global_position.z > -9.2 and c.flight.velocity.z > 0.5, str(c.global_position))
	ck("a hard knock hurts the hull, makes a noise and shakes something loose", float(ship()["hull"]) < hull - 5.0 and heard[0] >= 1 and ship()["faults"].has("cable"), "%s %s" % [ship()["hull"], ship()["faults"]])
	hull = float(ship()["hull"])
	ask("hit", {"speed": 1.5})
	ck("a gentle bump does nothing", float(ship()["hull"]) == hull)
	var scrap := res("scrap")
	ask("patch")
	ck("a patch uses scrap and mends the hull", near(res("scrap"), scrap - 1.0, 0.001) and near(float(ship()["hull"]), hull + 20.0, 0.01))
	wall.queue_free()
	await process_frame
	fresh()
	c.place()

func rub(f: Node3D, secs: float) -> void:
	for i in int(secs / DT):
		if not f.broken:
			return
		f.hand(Vector2(cos(i * 0.25), 0) * 0.02, true, DT)

func circle(f: Node3D, dir: float, secs: float) -> void:
	for i in int(secs / DT):
		if not f.broken:
			return
		var to := Vector2.from_angle(i * 0.08 * dir) * 0.12
		f.hand(to - f.at, i > 0, DT)

func _repairs() -> void:
	fresh()
	c.refresh(DT)
	var F: Dictionary = c.parts["faults"]
	ck("four things are broken at the start", ship()["faults"].size() == 4)
	# the fan: waiting does nothing, rocking frees it
	var fan: Node3D = F["fan"]
	fan.at = Vector2(0.1, 0)
	for i in 120:
		fan.hand(Vector2.ZERO, true, DT)
	ck("holding the fan still does not mend it", fan.work == 0.0)
	fan.hand(Vector2.ZERO, false, DT)
	for i in 600:
		fan.hand(Vector2(0, 0.012) * (1.0 if int(i / 25.0) % 2 == 0 else -1.0), true, DT)
	ck("rocking the blades mends the fan", not ship()["faults"].has("fan"), str(fan.work))
	# the valve: must be thawed first, then turned left
	var valve: Node3D = F["valve"]
	circle(valve, 1.0, 0.6)
	ck("an iced wheel does not turn", valve.turns == 0.0)
	valve.at = Vector2.ZERO
	valve.hand(Vector2.ZERO, false, DT)
	rub(valve, 0.5)
	var part: float = valve.work
	for i in 600:
		if valve.warmth >= 0.99:
			break
		valve.hand(Vector2(cos(i * 0.25), 0) * 0.02, true, DT)
	ck("rubbing melts the ice bit by bit", part < 0.5 and valve.warmth >= 0.99 and ship()["faults"].has("valve"), "%f %f" % [part, valve.warmth])
	ck("half-done work is kept", near(float(ship()["faults"]["valve"]), 0.6, 0.01), str(ship()["faults"]))
	valve.hand(Vector2.ZERO, false, DT)
	circle(valve, -1.0, 2.0)
	ck("the wrong way does nothing", ship()["faults"].has("valve") and valve.turns < 0.5)
	valve.hand(Vector2.ZERO, false, DT)
	circle(valve, 1.0, 4.0)
	ck("to the left opens it", not ship()["faults"].has("valve"), str(valve.turns))
	# the cable: the wrong socket sparks
	var cable: Node3D = F["cable"]
	var charge := res("charge")
	cable.at = cable.plug_at
	cable.hand(Vector2.ZERO, true, DT)
	cable.hand(cable.SOCKETS[0] - cable.at, true, DT)
	ck("the wrong socket sparks and wastes charge", ship()["faults"].has("cable") and res("charge") < charge)
	cable.hand(Vector2.ZERO, false, DT)
	cable.hand(cable.plug_at - cable.at, false, DT)
	cable.hand(Vector2.ZERO, true, DT)
	cable.hand(cable.SOCKETS[cable.right] - cable.at, true, DT)
	ck("the right socket brings the power back", not ship()["faults"].has("cable"))
	for i in 60:
		c.refresh(DT)
	ck("with power the lamp is on and can be seen", c.lamp_on and c.power > 0.99 and w.lights().size() == 1)
	# the glass
	var glass: Node3D = F["glass"]
	for k in 2:
		c.refresh(0.5)
	var lie: float = c._needles["propellant"]
	v.s["res"]["propellant"] = 20.0
	for i in 60:
		c.refresh(DT)
	ck("a cracked dial lies", near(c._needles["propellant"], 0.52, 0.02), str(lie))
	for k in 4:
		glass.hand(Vector2.ZERO, false, DT)
		glass.hand(glass.home[k] - glass.at, false, DT)
		glass.hand(Vector2.ZERO, true, DT)
		for i in 30:
			glass.hand(glass.home[k].normalized() * 0.01, true, DT)
	ck("four splinters come out, and the needle is still stuck", glass.left() == 0 and ship()["faults"].has("glass"), str(glass.free))
	glass.hand(-glass.at, true, DT)
	glass.hand(Vector2(0.02, 0), true, DT)
	for i in 90:
		c.refresh(DT)
	ck("a flick frees it and it tells the truth", not ship()["faults"].has("glass") and near(c._needles["propellant"], 0.25, 0.02), str(c._needles))
	ck("the computer said something each time", lines.size() >= 4)

func _worth() -> void:
	# what each repair gives, by comparing two runs
	var drop := {}
	for f in ["none", "fan", "valve", "cable"]:
		fresh()
		if f != "none":
			ask("fix", {"id": f, "work": 1.0})
		ship()["air"] = 0.0
		ticks(12.0)
		drop[f] = {"cabin": float(ship()["air"]), "temp": float(ship()["temp"]), "charge": res("charge")}
	ck("a working fan fills the cabin four times faster", near(drop["fan"]["cabin"] / drop["none"]["cabin"], 3.7, 0.4), str(drop))
	ck("an open valve warms the cabin", drop["valve"]["temp"] > drop["none"]["temp"] + 4.0)
	ck("a mended cable feeds the lamp, which uses charge", drop["cable"]["charge"] < drop["none"]["charge"])
	fresh()
	ship()["temp"] = -5.0
	ask("fix", {"id": "valve", "work": 1.0})
	v.s["res"]["heat"] = 0.0
	ticks(170.0)
	ck("a cold pipe freezes again", ship()["faults"].has("valve"))

func _fits() -> void:
	fresh()
	ck("nobody can fit what nobody invented", not ask("fit", {"id": "radiator_fins"})["ok"])
	v.s["known"].append("radiator_fins")
	ck("nor without the materials", not ask("fit", {"id": "radiator_fins"})["ok"])
	v.s["res"]["iron"] = 4.0
	v.s["res"]["copper"] = 3.0
	ck("with both it fits and uses them", ask("fit", {"id": "radiator_fins"})["ok"] and res("iron") == 0.0 and ship()["fit"] == ["radiator_fins"])
	c.refresh(DT)
	ck("it shows on the hull", c.parts["fit"]["radiator_fins"].visible and not c.parts["fit"]["solar_petals"].visible)
	ask("unfit", {"id": "radiator_fins"})
	c.refresh(DT)
	ck("it comes off again and gives most of it back", res("iron") == 3.0 and res("copper") == 2.0 and ship()["fit"].is_empty() and not c.parts["fit"]["radiator_fins"].visible)
	for h in [0.02, 1.0]:
		var bare := FT.heat_flow(50.0, h, [])
		var fins := FT.heat_flow(50.0, h, ["radiator_fins"])
		var quilt := FT.heat_flow(50.0, h, ["insulation_quilt"])
		if h < 0.5:
			ck("in the dark the quilt helps and the fins hurt", quilt > bare * 0.5 and bare < 0.0 and fins < bare * 1.8, "%f %f %f" % [bare, fins, quilt])
		else:
			ck("in the bright the fins help and the quilt hurts", fins < 0.05 and bare > 0.15 and quilt > bare, "%f %f %f" % [bare, fins, quilt])
	ck("petals are useless at Neptune and plenty at Earth", FT.solar(0.02, ["solar_petals"]) < 0.01 and FT.solar(1.0, ["solar_petals"]) > 0.2)
	for id in FT.ALL:
		v.s["known"].append(id)
	for m in ["iron", "copper", "cloth", "carbon", "silicate", "scrap", "tube"]:
		v.s["res"][m] = 50.0
	v.s["res"]["propellant"] = 150.0
	ticks(0.25)
	ck("a bare capsule holds 80 propellant", near(res("propellant"), 80.0, 0.01))
	ask("fit", {"id": "big_tanks"})
	v.s["res"]["propellant"] = 150.0
	ticks(0.25)
	ck("big tanks hold more, and won't come off full", near(res("propellant"), 150.0, 0.01) and not ask("unfit", {"id": "big_tanks"})["ok"])
	ck("one port, then two", c.ports().size() == 1 and ask("fit", {"id": "second_port"})["ok"] and c.ports().size() == 2)
	ask("hatch", {"port": "1", "open": true})
	ck("the second port won't come off with its hatch open", not ask("unfit", {"id": "second_port"})["ok"])
	# the line pulls us in without propellant
	fresh()
	v.s["sys"]["capsule"]["ships"]["1"]["fit"] = ["grapple_line"]
	var rock := StaticBody3D.new()
	rock.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = SphereShape3D.new()
	cs.shape.radius = 3.0
	rock.add_child(cs)
	rock.position = Vector3(0, -0.72, -30)
	w.add_child(rock)
	c.place()
	await physics_frame
	await physics_frame
	c.throw_line()
	ck("the line catches a rock", not c.line.is_empty())
	var prop := res("propellant")
	for i in 720:
		await physics_frame
	ck("and reels us to it for nothing", c.global_position.z < -20.0 and c.flight.velocity.length() < 0.6 and near(res("propellant"), prop, 0.02), "%s %s %f" % [c.global_position, c.flight.velocity, prop - res("propellant")])
	c.throw_line()
	rock.queue_free()
	await process_frame

func _air() -> void:
	fresh()
	c.place()
	c.refresh(DT)
	ask("fix", {"id": "fan", "work": 1.0})
	ck("the cabin holds air at the start", w.pressurised(Vector3(0, 0, 0.5)) and not w.pressurised(Vector3(0, 0, 5)))
	ticks(12.0)
	ck("it fills up", near(float(ship()["air"]), 100.0, 0.01), str(ship()["air"]))
	var man := Man.new()
	w.add_child(man)
	w.player = man
	man.global_position = c.to_global(Vector3(0, 0, 0.8))
	var before := res("air")
	ask("hatch", {"open": true})
	ck("the rush of air pushes whoever is inside", man.pushed.z > 0.5, str(man.pushed))
	ticks(3.0)
	ck("an open hatch empties the cabin", float(ship()["air"]) == 0.0 and not w.pressurised(Vector3(0, 0, 0.5)))
	ck("and spends nothing while open", near(res("air"), before, 0.01))
	ask("hatch", {"open": false})
	ticks(13.0)
	ck("shutting it spends 4 air to fill it again", near(before - res("air"), 4.0, 0.05) and w.pressurised(Vector3(0, 0, 0.5)), str(before - res("air")))
	# the seat
	ck("sitting down", c.board(man) and man.aboard and not c.board(man))
	c.global_position += Vector3(0, 0, 0)
	c.leave(man)
	ck("getting up leaves you inside", not man.aboard and c.holds(man.global_position))
	# somebody floating inside is carried along
	c.flight.velocity = Vector3(3, 0, 0)
	ask("assist", {"on": false})
	var gap: Vector3 = man.global_position - c.global_position
	for i in 60:
		await physics_frame
	ck("the cabin carries whoever floats in it", c.global_position.x > 2.0 and (man.global_position - c.global_position).distance_to(gap) < 0.02)
	# the way in is open when the hatch is, and shut when it is not
	c.place()
	c.flight.velocity = Vector3.ZERO
	c.set_physics_process(false)
	var space := w.get_world_3d().direct_space_state
	var out := {}
	for open in [false, true]:
		ask("hatch", {"open": open})
		for i in 90:
			c.refresh(DT)
		await physics_frame
		await physics_frame
		var q := PhysicsRayQueryParameters3D.create(c.to_global(Vector3(0.3, -0.15, 5)), c.to_global(Vector3(0.3, -0.15, 0.6)), 8)
		out[open] = space.intersect_ray(q).is_empty()
	ck("a shut hatch stops you, an open one does not", not out[false] and out[true], str(out))
	c.set_physics_process(true)
	w.player = null
	man.queue_free()

func _docking() -> void:
	fresh()
	c.place()
	var hab := Hab.new()
	hab.add_to_group("docking_port")
	w.add_child(hab)
	# its port faces us, a little off line and turned; we drift backwards on to it
	hab.global_transform = Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.5, 0.2, 4.6))
	c.flight.velocity = Vector3(0, 0, 0.3)
	for i in 900:
		await physics_frame
		if c.docked():
			break
	ck("two ports near each other catch by themselves", c.docked(), str(c.nearest_port(9.0)))
	for i in 90:
		await physics_frame
	var p: Transform3D = c.ports()[0]
	ck("and sit exactly mouth to mouth", p.origin.distance_to(hab.global_position) < 0.02 and p.basis.z.dot(hab.global_basis.z) < -0.999, str(p.origin - hab.global_position))
	ask("hatch", {"open": true})
	var air := float(ship()["air"])
	ticks(2.0)
	ck("a joined port with the other side shut loses nothing", float(ship()["air"]) >= air)
	ask("neighbour", {"open": true, "air": 40.0})
	ticks(8.0)
	ck("both open: the rooms share one air", near(float(ship()["air"]), 40.0, 3.0), str(ship()["air"]))
	ck("the tunnel between is a room too", w.pressurised(c.to_global(Vector3(0, -0.15, 2.2))))
	ck("no casting off with the hatch open", not ask("undock")["ok"])
	ask("hatch", {"open": false})
	ck("then we may go", ask("undock")["ok"])
	var from: Vector3 = c.global_position
	for i in 120:
		await physics_frame
	ck("and drift clear", not c.docked() and c.global_position.distance_to(from) > 0.3)
	hab.queue_free()
	await process_frame

func _several() -> void:
	fresh(["1", "2", "3"])
	await process_frame
	var ships: Dictionary = w.views["capsule"].ships
	ck("three crew, three capsules", ships.size() == 3 and ship("2")["faults"].size() == 4)
	ck("the others wake far off and can be found by radio", ships["2"].global_position.length() > 300.0 and ships["2"].is_in_group("radio") and not c.is_in_group("radio"))
	c.next_radio()
	ck("the finder picks one up", c.chosen_radio != null)
	v.request("capsule.fix", {"id": "fan", "work": 1.0}, "2")
	ck("each has its own state", not ship("2")["faults"].has("fan") and ship("1")["faults"].has("fan"))
	c.place()
	v.request("capsule.pose", {"pos": [0.2, 0.0, 7.0], "rot": [0.0, 1.0, 0.0, 0.0], "vel": [0.0, 0.0, 0.0]}, "2")
	ships["2"].place()
	for i in 1200:
		await physics_frame
		if c.docked():
			break
	ck("two capsules join", c.docked() and ship("2")["joined"].has("0") and ship("2")["joined"]["0"]["id"] == "1")
	for i in 60:
		await physics_frame
	ck("and hold together", ships["2"].ports()[0].origin.distance_to(c.ports()[0].origin) < 0.02)
	ship("1")["air"] = 100.0
	ship("2")["air"] = 0.0
	v.s["res"]["air"] = 0.0
	v.request("capsule.hatch", {"open": true}, "1")
	v.request("capsule.hatch", {"open": true}, "2")
	ticks(8.0)
	ck("open hatches even out the air between them", near(float(ship("1")["air"]), 50.0, 1.0) and near(float(ship("2")["air"]), 50.0, 1.0), "%s %s" % [ship("1")["air"], ship("2")["air"]])
	var other: Dictionary = v.request("capsule.dock", {"port": "0", "to": {"kind": "ship", "id": "1", "port": "0"}}, "3")
	ck("a taken port refuses a third", not other["ok"])
	# a new stop: together still
	v.set_region("miranda")
	await physics_frame
	ck("joined capsules travel joined", ship("1")["joined"].has("0") and c.global_position.length() < 1.0)
	# a save
	var t: String = v.save_json()
	fresh()
	await process_frame
	ck("fewer crew, fewer capsules", w.views["capsule"].ships.size() == 1)
	ck("a save comes back the same", v.load_json(t) and JSON.parse_string(v.save_json()) == JSON.parse_string(t))
	v.running = false
	await process_frame
	ck("with every capsule", w.views["capsule"].ships.size() == 3)
	ticks(2.0)
	ck("and goes on working", v.request("capsule.hatch", {"open": false}, "1")["ok"] and v.request("capsule.hatch", {"open": false}, "2")["ok"] and v.request("capsule.undock", {}, "2")["ok"] and not ship("1")["joined"].has("0"))
	v.load_json(t)
	v.running = false
	for id in ["1", "2"]:
		ship(id)["joined"]["0"] = {"kind": "hab", "id": "h", "port": "0", "open": false, "air": 0.0}
	v.set_region("saturn")
	ck("habs stay behind", ship("1")["joined"].is_empty() and not ship("1")["hatch"]["0"])

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func mouse(x: float, y: float) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(x, y)
	Input.parse_input_event(e)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _controls() -> void:
	fresh()
	c.place()
	c.grab_mouse = false
	var man := Man.new()
	w.add_child(man)
	w.player = man
	man.global_position = c.to_global(Vector3(0, 0, 0.8))
	c.board(man)
	await frames(30)
	key(KEY_W, true)
	await frames(60)
	key(KEY_W, false)
	ck("W flies ahead from the seat", c.flight.velocity.z < -1.0, str(c.flight.velocity))
	key(KEY_D, true)
	await frames(30)
	key(KEY_D, false)
	ck("D slides right", c.flight.velocity.x > 0.3, str(c.flight.velocity))
	mouse(200, 0)
	await frames(90)
	ck("moving the mouse right turns right", (-c.global_basis.z).x > 0.2, str(-c.global_basis.z))
	mouse(0, -150)
	await frames(90)
	ck("moving it up looks up", (-c.global_basis.z).y > 0.12, str(-c.global_basis.z))
	key(KEY_X, true)
	await frames(3)
	key(KEY_X, false)
	ck("X switches the assist off", not ship()["assist"])
	key(KEY_L, true)
	await frames(3)
	key(KEY_L, false)
	ck("L switches the lamp", not ship()["lamp"])
	# lean over to the cracked dial from the seat
	c.lean(c.parts["faults"]["glass"], man)
	await frames(30)
	key(KEY_F, true)
	await frames(3)
	key(KEY_F, false)
	ck("F leans back into the seat", not c.leaning() and man.aboard)
	await frames(30)
	key(KEY_F, true)
	await frames(3)
	key(KEY_F, false)
	ck("and F again gets up", c.pilot == null and not man.aboard)
	var stood: Vector3 = c.to_local(man.global_position)
	c.lean(c.parts["faults"]["fan"], man)
	await frames(30)
	c.stop_leaning()
	ck("after mending something you are where you were", c.to_local(man.global_position).distance_to(stood) < 0.05 and not man.aboard)
	w.player = null
	man.queue_free()

func _run() -> void:
	await process_frame
	v = root.get_node("Voyage")
	v.event.connect(func(e: Dictionary) -> void:
		if e["type"] == "log":
			lines.append(e["text"]))
	fresh()
	w = load("res://scripts/voyage/voyage.tscn").instantiate()
	root.add_child(w)
	await process_frame
	c = w.capsule
	ck("the world has a capsule", c != null and c.global_position == Vector3.ZERO)
	_flight()
	_mass()
	await _crash()
	_repairs()
	_worth()
	await _fits()
	await _air()
	await _docking()
	await _controls()
	await _several()
	var t0 := Time.get_ticks_msec()
	w.views["capsule"]._add("9")
	print("SHOT building one more capsule: %d ms" % (Time.get_ticks_msec() - t0))
	var draws := c.find_children("*", "MeshInstance3D", true, false).size()
	ck("few enough parts to draw (%d)" % draws, draws < 220)
	w.queue_free()
	await process_frame
	print("HARNESS_RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
