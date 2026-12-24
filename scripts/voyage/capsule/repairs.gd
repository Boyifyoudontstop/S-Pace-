extends RefCounted
## The four things that are broken, each mended with one hand. You lean in; the mouse is the hand, the left button is the grip.
## Every fault stands on the wall with +Z into the cabin; `at` is the hand in that plane, metres.
const HT = preload("res://scripts/habitat/hab_theme.gd")
const HB = preload("res://scripts/habitat/hab_build.gd")
const DIAL = preload("res://scripts/voyage/capsule/dial.gdshader")

class Fault extends Node3D:
	signal progress(work: float)
	signal clunk(kind: String)        ## a sound to make: tick, knock, squeak, spark, chime
	var id := ""
	var ship: Node3D                  ## the capsule it belongs to
	var work := 0.0
	var broken := true
	var at := Vector2.ZERO
	var grip := false
	var reach := 0.24                 ## how far the hand can wander
	var interact_range := 1.6
	var hand_z := 0.055               ## how far off the wall the hand works

	func hint() -> String:
		return ""
	func prompt(_player: Node) -> String:
		return hint() if broken and not ship.leaning() else ""
	func interact(player: Node) -> void:
		if broken:
			ship.lean(self, player)
	func how() -> String:             ## said when leaning in
		return ""
	func build() -> void:
		pass
	func set_state(is_broken: bool, w: float) -> void:
		if is_broken and not broken:
			reset()
		broken = is_broken
		if w > work + 0.001 or not is_broken:
			work = w if is_broken else 1.0
			restore()
	func reset() -> void:
		work = 0.0
	func restore() -> void:           ## show the present `work`
		pass
	func hand(move: Vector2, holding: bool, dt: float) -> void:
		var was := at
		at = (at + move).limit_length(reach)
		var fresh := holding and not grip
		grip = holding
		if broken:
			touch(was, fresh, dt)
	func touch(_was: Vector2, _fresh: bool, _dt: float) -> void:
		pass
	func idle(_dt: float, _live: bool) -> void:
		pass
	func add_work(w: float) -> void:
		if not broken or w <= work:
			return
		work = minf(1.0, w)
		if work >= 0.999:
			broken = false
			work = 1.0
			clunk.emit("chime")
			restore()
		progress.emit(work)
	static func turned(a: Vector2, b: Vector2) -> float:
		return wrapf(b.angle() - a.angle(), -PI, PI)

## A bolt has fallen into the blades. Rock them back and forth until it jumps out.
class Fan extends Fault:
	var blades: Node3D
	var bolt: Node3D
	var angle := 0.35
	var side := 0.0
	var speed := 0.0
	var _loose := Vector3.ZERO
	func hint() -> String:
		return "Free the jammed fan"
	func how() -> String:
		return "Hold a blade. Rock it left and right."
	func build() -> void:
		HB.torus(self, Vector3(0, 0, 0.0), 0.165, 0.205, HT.m("chrome"), Vector3(PI / 2, 0, 0))
		HB.cyl(self, Vector3(0, 0, -0.05), 0.17, 0.02, HT.m("black"), Vector3(PI / 2, 0, 0))
		blades = Node3D.new()
		add_child(blades)
		for k in 4:
			var h := Node3D.new()
			h.rotation.z = TAU * k / 4.0
			blades.add_child(h)
			var b := HB.box(h, Vector3(0.09, 0, 0), Vector3(0.12, 0.062, 0.006), HT.m("teal_s"))
			b.rotation.x = 0.45
		HB.sph(blades, Vector3(0, 0, 0.012), 0.032, HT.m("cherry"), 1.0)
		for k in 3:
			HB.torus(self, Vector3(0, 0, 0.045), 0.05 * (k + 1) - 0.003, 0.05 * (k + 1) + 0.003, HT.m("chrome"), Vector3(PI / 2, 0, 0))
		bolt = Node3D.new()
		add_child(bolt)
		HB.cyl(bolt, Vector3.ZERO, 0.011, 0.07, HT.m("steel"), Vector3(0, 0, PI / 2), -1.0, 8)
		HB.cyl(bolt, Vector3(0.036, 0, 0), 0.02, 0.014, HT.m("steel"), Vector3(0, 0, PI / 2), -1.0, 6)
		reset()
	func reset() -> void:
		super()
		speed = 0.0
		_loose = Vector3.ZERO
		bolt.visible = true
		bolt.position = Vector3(0.10, 0.075, 0.02)
		bolt.rotation = Vector3(0.3, 0.2, 0.9)
	func restore() -> void:
		if not broken and _loose == Vector3.ZERO:
			bolt.visible = false
	func touch(was: Vector2, _fresh: bool, _dt: float) -> void:
		if not grip or at.length() < 0.03 or at.length() > 0.23 or was.length() < 0.02:
			return
		var room := 0.10 + 0.22 * work     # it gives a little more each time
		var a := angle - 0.35 + turned(was, at)
		angle = 0.35 + clampf(a, -room, room)
		if absf(a) >= room and signf(a) != side:
			side = signf(a)
			clunk.emit("knock")
			bolt.rotation.z += side * 0.12
			bolt.position.z += 0.004
			if work + 1.0 / 8.0 >= 0.99:
				_loose = Vector3(0.05, 0.03, 0.22)
			add_work(work + 1.0 / 8.0)
	func idle(dt: float, live: bool) -> void:
		if not broken:
			speed = move_toward(speed, 15.0 if live else 0.0, dt * 5.0)
			angle += speed * dt
		if _loose != Vector3.ZERO and bolt.visible:
			bolt.position += _loose * dt
			bolt.rotation += Vector3(2.0, 3.1, 1.3) * dt
			if bolt.position.length() > 1.1:   # it goes on drifting until it finds a corner
				bolt.visible = false
		blades.rotation.z = angle

## Iced over. Rub the ice off, then turn the wheel to the left.
class Valve extends Fault:
	var wheel: Node3D
	var ice: MeshInstance3D
	var ice_mat: ShaderMaterial
	var chips: Array[MeshInstance3D] = []
	var warmth := 0.0     ## of the hand's rubbing, 0..1
	var turns := 0.0
	const RUB := 3.4      ## metres of rubbing
	const OPEN := 8.0     ## radians of turning
	func hint() -> String:
		return "Thaw the iced valve"
	func how() -> String:
		return "Hold and rub the ice away. Then turn the wheel to the left."
	func build() -> void:
		HB.cyl(self, Vector3(0, 0, -0.06), 0.045, 0.7, HT.m("brass"))
		HB.cyl(self, Vector3(0, 0, -0.06), 0.075, 0.12, HT.m("brass"))
		HB.cyl(self, Vector3(0, 0, 0.0), 0.022, 0.1, HT.m("steel"), Vector3(PI / 2, 0, 0))
		wheel = Node3D.new()
		wheel.position.z = 0.05
		add_child(wheel)
		HB.torus(wheel, Vector3.ZERO, 0.105, 0.135, HT.m("cherry"), Vector3(PI / 2, 0, 0))
		for k in 3:
			HB.cyl(wheel, Vector3.ZERO, 0.010, 0.23, HT.m("chrome"), Vector3(0, 0, PI * k / 3.0), -1.0, 8)
		HB.sph(wheel, Vector3(0, 0, 0.005), 0.026, HT.m("chrome"))
		HB.sph(wheel, Vector3(0.12, 0, 0.02), 0.02, HT.m("cream_s"))
		ice = MeshInstance3D.new()
		var im := ship.ice_mesh() as Mesh
		ice.mesh = im
		ice_mat = ship.ice_material()
		ice.material_override = ice_mat
		ice.position.z = 0.03
		add_child(ice)
		for k in 7:
			var c := HB.sph(self, Vector3.ZERO, 0.008 + 0.004 * (k % 3), HT.m("white"))
			c.visible = false
			c.set_meta("v", Vector3(cos(k * 2.4), sin(k * 2.4), 1.2) * 0.12)
			chips.append(c)
		reset()
	func reset() -> void:
		super()
		warmth = 0.0
		turns = 0.0
		ice.visible = true
		restore()
	func restore() -> void:
		warmth = clampf(work / 0.6, 0.0, 1.0)
		turns = clampf((work - 0.6) / 0.4, 0.0, 1.0) * OPEN
		_show()
	func _show() -> void:
		ice.visible = warmth < 0.99
		ice.scale = Vector3.ONE * (1.0 - 0.35 * warmth)
		ice_mat.set_shader_parameter("melt", warmth)
		hand_z = lerpf(0.17, 0.075, warmth)
		wheel.rotation.z = turns
	func touch(was: Vector2, _fresh: bool, _dt: float) -> void:
		if not grip or at.length() > 0.22:
			return
		if warmth < 0.99:
			var before := int(warmth * 7.0)
			warmth = minf(1.0, warmth + was.distance_to(at) / RUB)
			if int(warmth * 7.0) != before:
				clunk.emit("tick")
				var c := chips[mini(before, 6)]
				c.position = Vector3(at.x, at.y, 0.1)
				c.visible = true
			_show()
			if warmth * 0.6 > work + 0.06 or warmth >= 0.99:
				add_work(minf(warmth, 1.0) * 0.6)
		elif was.length() > 0.04 and at.length() > 0.04:
			var d := turned(was, at)
			var old := int(turns / 0.7)
			turns = maxf(0.0, turns + (d if d > 0.0 else d * 0.3))
			if int(turns / 0.7) > old:
				clunk.emit("squeak")
			_show()
			if turns / OPEN * 0.4 + 0.6 > work + 0.04 or turns >= OPEN:
				add_work(0.6 + 0.4 * minf(1.0, turns / OPEN))
	func idle(dt: float, _live: bool) -> void:
		for c in chips:
			if c.visible:
				c.position += (c.get_meta("v") as Vector3) * dt
				c.visible = c.position.z < 1.4

## The main plug hangs loose. Three sockets; the worn star on the plug says which.
class Cable extends Fault:
	const SOCKETS := [Vector2(-0.14, 0.09), Vector2(0.0, 0.12), Vector2(0.14, 0.09)]
	var right := 1
	var plug: Node3D
	var plug_at := Vector2(0.03, -0.13)
	var held := false
	var spark_light: OmniLight3D
	var cord: MeshInstance3D
	var _t := 0.0
	var _next := 2.0
	func hint() -> String:
		return "Plug the loose cable back in"
	func how() -> String:
		return "Hold the plug. Find the socket with the same mark."
	func build() -> void:
		HB.box(self, Vector3(0, 0.02, -0.03), Vector3(0.46, 0.44, 0.03), HT.m("bake"))
		var points := [0, 5, 3]    # ring, star, triangle
		for k in 3:
			var p := Vector3(SOCKETS[k].x, SOCKETS[k].y, 0.0)
			HB.torus(self, p, 0.026, 0.040, HT.m("brass"), Vector3(PI / 2, 0, 0))
			HB.cyl(self, p + Vector3(0, 0, -0.008), 0.028, 0.012, HT.m("black"), Vector3(PI / 2, 0, 0), -1.0, 16)
			_mark(self, p + Vector3(0, 0.062, -0.012), points[_mark_of(k)], 0.017)
		plug = Node3D.new()
		add_child(plug)
		HB.cyl(plug, Vector3(0, 0, 0.045), 0.030, 0.07, HT.m("cream_s"), Vector3(PI / 2, 0, 0), 0.024)
		HB.cyl(plug, Vector3(0, 0, 0.0), 0.012, 0.05, HT.m("brass"), Vector3(PI / 2, 0, 0), -1.0, 10)
		_mark(plug, Vector3(0, 0, 0.0815), 5, 0.017)
		cord = MeshInstance3D.new()
		cord.mesh = ImmediateMesh.new()
		cord.material_override = HT.m("rubber")
		add_child(cord)
		spark_light = HB.omni(self, Vector3(0, 0, 0.08), Color(0.55, 0.75, 1.0), 0.0, 1.6)
		reset()
	func _mark_of(k: int) -> int:     # 0 ring, 1 star, 2 triangle; the star sits over the right socket
		return 1 if k == right else (0 if k == (1 if right == 0 else 0) else 2)
	func _mark(parent: Node, p: Vector3, points: int, r: float) -> void:
		if points == 0:
			HB.torus(parent, p, r * 0.6, r * 0.9, HT.m("cream_s"), Vector3(PI / 2, 0, 0))
			return
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := points * 2 if points == 5 else points
		for i in n:
			for q in [Vector2.ZERO, _tip(i + 1, n, points, r), _tip(i, n, points, r)]:
				st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3(q.x, q.y, 0))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = HT.m("cherry") if parent == plug else HT.m("cream_s")
		mi.position = p
		parent.add_child(mi)
	func _tip(i: int, n: int, points: int, r: float) -> Vector2:
		var rr := r if points != 5 or i % 2 == 0 else r * 0.42
		return Vector2.from_angle(PI / 2 + TAU * i / n) * rr
	func reset() -> void:
		super()
		held = false
		plug_at = Vector2(0.03, -0.13)
		_place(0.05)
	func restore() -> void:
		if not broken:
			plug_at = SOCKETS[right]
			_place(0.0)
	func _place(z: float) -> void:
		plug.position = Vector3(plug_at.x, plug_at.y, z)
		plug.rotation.z = 0.0 if not broken else sin(_t * 0.7) * 0.4
		var im := cord.mesh as ImmediateMesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var a := Vector3(-0.16, -0.24, -0.02)
		var b := plug.position + Vector3(0, 0, 0.08)
		var out := Vector3(0, 0, 0.16)
		for i in 15:
			var t := i / 14.0
			var c := a.bezier_interpolate(a + Vector3(0.02, 0.10, 0.10), b + out * 0.5, b, t)
			im.surface_set_normal(Vector3.BACK)
			im.surface_add_vertex(c + Vector3(-0.007, 0.007, 0))
			im.surface_set_normal(Vector3.BACK)
			im.surface_add_vertex(c + Vector3(0.007, -0.007, 0))
		im.surface_end()
	func touch(_was: Vector2, fresh: bool, _dt: float) -> void:
		if fresh and at.distance_to(plug_at) < 0.07:
			held = true
		if not grip:
			held = false
		if not held:
			return
		plug_at = at
		for k in 3:
			if at.distance_to(SOCKETS[k]) < 0.024:
				held = false
				if k == right:
					plug_at = SOCKETS[k]
					add_work(1.0)
				else:
					plug_at = Vector2(SOCKETS[k].x * 1.1, -0.10)
					spark()
					ship.ask("spark")
				return
	func spark() -> void:
		spark_light.position = Vector3(plug_at.x, plug_at.y, 0.08)
		spark_light.light_energy = 3.0
		clunk.emit("spark")
	func idle(dt: float, live: bool) -> void:
		_t += dt
		spark_light.light_energy = move_toward(spark_light.light_energy, 0.0, dt * 22.0)
		if broken:
			if not held:
				plug_at += (Vector2(0.03 + sin(_t * 0.6) * 0.02, -0.13 + cos(_t * 0.43) * 0.015) - plug_at) * minf(1.0, dt * 2.0)
				_next -= dt
				if _next < 0.0 and live:
					_next = 2.5 + fposmod(_t * 7.3, 5.0)
					spark()
			_place(0.05)

## The propellant glass is cracked. Pick the splinters out, then flick the stuck needle free.
class Glass extends Fault:
	var shards: Array[MeshInstance3D] = []
	var home: Array[Vector2] = []
	var where: Array[Vector2] = []
	var free: Array[bool] = []
	var held := -1
	var dial: MeshInstance3D          ## the real propellant dial, shared with the panel
	const R := 0.105
	func hint() -> String:
		return "Clear the cracked propellant glass"
	func how() -> String:
		return "Pull each splinter off the dial. Then flick the needle."
	func build() -> void:
		reach = 0.26
		for k in 4:
			var a0 := TAU * k / 4.0 + 0.3
			var a1 := a0 + TAU / 4.0 - 0.12 * (k % 2)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var c := Vector2.from_angle((a0 + a1) * 0.5) * R * 0.55
			var tip := Vector2(0.015, 0.02)
			for i in 6:
				var t0 := Vector2.from_angle(lerpf(a0, a1, i / 6.0)) * R * 0.98
				var t1 := Vector2.from_angle(lerpf(a0, a1, (i + 1) / 6.0)) * R * 0.98
				for q in [tip - c, t1 - c, t0 - c]:
					st.set_normal(Vector3.BACK)
					st.add_vertex(Vector3(q.x, q.y, 0))
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = _glass()
			add_child(mi)
			shards.append(mi)
			home.append(c)
			where.append(c)
			free.append(false)
		reset()
	func _glass() -> StandardMaterial3D:
		if not ship.has_meta("shard"):
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.30, 0.62, 0.66, 0.42)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.05
			m.rim_enabled = true
			m.rim = 1.0
			ship.set_meta("shard", m)
		return ship.get_meta("shard")
	func reset() -> void:
		super()
		held = -1
		for k in shards.size():
			where[k] = home[k]
			free[k] = false
			shards[k].visible = true
			shards[k].position = Vector3(home[k].x, home[k].y, 0.03 + 0.004 * k)
			shards[k].rotation = Vector3(0.05 * (k - 1.5), 0.06 * (k % 3 - 1), 0)
		_crack()
	func restore() -> void:
		var gone := 4 if not broken else int(round(work / 0.22))
		for k in gone:
			if not free[k]:
				free[k] = true
				shards[k].visible = false
		_crack()
	func _crack() -> void:
		if dial != null:
			dial.material_override.set_shader_parameter("cracked", 1.0 if broken else 0.0)
	func left() -> int:
		return free.count(false)
	func touch(was: Vector2, fresh: bool, _dt: float) -> void:
		if not grip:
			if held >= 0:
				where[held] = home[held]
			held = -1
			return
		if left() == 0:
			if at.length() < R and was.distance_to(at) > 0.004:   # a flick across the needle
				clunk.emit("tick")
				add_work(1.0)
			return
		if fresh:
			var best := 0.075
			for k in 4:
				if not free[k] and at.distance_to(where[k]) < best:
					best = at.distance_to(where[k])
					held = k
		if held >= 0:
			where[held] += at - was
			if where[held].length() > R * 1.75:
				free[held] = true
				held = -1
				clunk.emit("tick")
				add_work(0.22 * (4 - left()))
	func idle(dt: float, _live: bool) -> void:
		for k in shards.size():
			if free[k] and shards[k].visible:
				shards[k].position += Vector3(where[k].x, where[k].y, 0.12) * dt * 1.5
				shards[k].rotation += Vector3(0.9, 1.4, 0.5) * dt
				shards[k].visible = shards[k].position.length() < 1.0
			elif not free[k]:
				shards[k].position = Vector3(where[k].x, where[k].y, 0.03 + 0.004 * k)
