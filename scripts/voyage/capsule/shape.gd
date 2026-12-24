extends RefCounted
## The bell: its outline, and the meshes and collision cut from it. The outline is spun round Y; angle -90 degrees is ahead (-Z).
const WINDOW := [-90.0, 0.42, 0.60]    ## angle, height, radius of each hole
const HATCH := [90.0, -0.15, 0.68]
const SIDE_PORT := [0.0, -0.15, 0.68]
const PORT_REACH := 2.28               ## how far from the axis a port's lip stands
const FLOOR := -1.18
const WALL := 0.13
const OUTLINE := [[-1.75, 0.0], [-1.72, 0.7], [-1.58, 1.45], [-1.42, 1.86], [-1.30, 1.97], [-1.18, 1.98], [-1.02, 1.92], [-0.6, 1.865],
	[-0.1, 1.84], [0.4, 1.80], [0.8, 1.69], [1.15, 1.46], [1.45, 1.14], [1.68, 0.82], [1.84, 0.60]]
static var _cache := {}

static func dir(deg: float) -> Vector3:
	return Vector3(cos(deg_to_rad(deg)), 0.0, sin(deg_to_rad(deg)))

## Radius of the outside at height y (0 above and below the bell).
static func radius_at(y: float) -> float:
	for i in OUTLINE.size() - 1:
		var a: Array = OUTLINE[i]
		var b: Array = OUTLINE[i + 1]
		if y >= float(a[0]) and y <= float(b[0]):
			return lerpf(a[1], b[1], (y - float(a[0])) / (float(b[0]) - float(a[0])))
	return 0.0

static func on_hull(deg: float, y: float, out: float = 0.0) -> Vector3:
	return dir(deg) * (radius_at(y) + out) + Vector3(0, y, 0)

## A frame standing on the hull there: +Z points away from the hull, +Y up.
static func frame(deg: float, y: float, out: float = 0.0) -> Transform3D:
	var slope := (radius_at(y + 0.05) - radius_at(y - 0.05)) / 0.1
	var z := (dir(deg) + Vector3.UP * -slope).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), on_hull(deg, y, out))

static func inside(p: Vector3) -> bool:
	if p.y < FLOOR - 0.05 or p.y > 1.62:
		return false
	return Vector2(p.x, p.z).length() < radius_at(p.y) - WALL * 0.6

## Smooth outline points [r, y] between two heights, pushed out by `off`.
static func _line(y0: float, y1: float, off: float, steps: int) -> Array:
	var out: Array = []
	for i in steps + 1:
		var y := lerpf(y0, y1, float(i) / steps)
		# soften the corners of the outline
		var r := (radius_at(y) * 2.0 + radius_at(minf(y + 0.05, 1.84)) + radius_at(maxf(y - 0.05, -1.75))) * 0.25
		out.append(Vector2(maxf(0.0, r + off), y))
	return out

static func _dent(p: Vector3) -> float:
	var d := 0.0
	for k in [[-35.0, -0.75, 0.42, 0.085], [140.0, 0.15, 0.5, 0.07], [215.0, 0.75, 0.38, 0.075], [60.0, -0.45, 0.34, 0.06], [-140.0, -0.2, 0.3, 0.05]]:
		var q := on_hull(k[0], k[1]).distance_to(p) / float(k[2])
		if q < 1.0:
			d += float(k[3]) * pow(cos(q * PI * 0.5), 2.0)
	return d

## A spun shell. `face` 1 looks outward, -1 inward. UV: metres.
static func lathe(key: String, line: Array, face: float, dents: bool = false, seg: int = 72) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	for j in line.size():
		var here: Vector2 = line[j]
		if j > 0:
			along += here.distance_to(line[j - 1])
		for i in seg + 1:
			var a := TAU * i / seg
			var p := Vector3(cos(a) * here.x, here.y, sin(a) * here.x)
			if dents:
				var d := _dent(p)
				p -= Vector3(cos(a), 0, sin(a)) * d
			st.set_uv(Vector2(float(i) / seg * 11.0, along))
			st.add_vertex(p)
	for j in line.size() - 1:
		for i in seg:
			var a := j * (seg + 1) + i
			var b := a + seg + 1
			for v in ([a, b, a + 1, a + 1, b, b + 1] if face < 0.0 else [a, a + 1, b, a + 1, b + 1, b]):
				st.add_index(v)
	st.generate_normals()
	st.generate_tangents()
	var m := st.commit()
	_cache[key] = m
	return m

static func hull() -> ArrayMesh:
	return lathe("hull", _line(-1.75, 1.84, 0.0, 64), 1.0, true, 96)

static func quilt() -> ArrayMesh:
	return lathe("quilt", _line(-0.92, 1.38, 0.075, 40), 1.0)

static func liner() -> ArrayMesh:
	var l := _line(FLOOR, 1.6, -WALL, 34)
	l.append(Vector2(0.0, 1.66))
	return lathe("liner", l, -1.0)

static func nose() -> ArrayMesh:
	var l: Array = []
	for i in 13:
		var t := i / 12.0
		l.append(Vector2(0.60 * pow(maxf(0.0, 1.0 - t * t), 0.6), 1.84 + 0.62 * t))
	return lathe("nose", l, 1.0, false, 40)

## The wall of a round opening, from outside to inside.
static func collar(r: float, z0: float, z1: float) -> ArrayMesh:
	var key := "collar%.2f/%.2f/%.2f" % [r, z0, z1]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 41:
		var a := TAU * i / 40.0
		for z in [z0, z1]:
			st.set_normal(Vector3(-cos(a), -sin(a), 0))
			st.set_uv(Vector2(a * r, z))
			st.add_vertex(Vector3(cos(a) * r, sin(a) * r, z))
	for i in 40:
		for v in [i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 2, i * 2 + 1, i * 2 + 3]:
			st.add_index(v)
	var m := st.commit()
	_cache[key] = m
	return m

## Collision for hands, boots and rocks: both skins of the wall with the given holes left out, and the floor.
static func shell(holes: Array) -> ConcavePolygonShape3D:
	var key := "shell%d" % holes.size()
	if _cache.has(key):
		return _cache[key]
	var faces := PackedVector3Array()
	for off in [0.0, -WALL]:
		var l := _line(-1.75 if off == 0.0 else FLOOR, 1.84 if off == 0.0 else 1.6, off, 28)
		for j in l.size() - 1:
			for i in 60:
				var a := TAU * i / 60.0
				var b := TAU * (i + 1) / 60.0
				var p := [Vector3(cos(a) * l[j].x, l[j].y, sin(a) * l[j].x), Vector3(cos(b) * l[j].x, l[j].y, sin(b) * l[j].x),
					Vector3(cos(b) * l[j + 1].x, l[j + 1].y, sin(b) * l[j + 1].x), Vector3(cos(a) * l[j + 1].x, l[j + 1].y, sin(a) * l[j + 1].x)]
				if _in_hole((p[0] + p[1] + p[2] + p[3]) * 0.25, holes):
					continue
				faces.append_array(PackedVector3Array([p[0], p[1], p[2], p[0], p[2], p[3]]))
	for i in 24:
		for cap in [[FLOOR, 1.85], [1.6, 0.85], [1.84, 0.6]]:
			var a := TAU * i / 24.0
			var b := TAU * (i + 1) / 24.0
			faces.append_array(PackedVector3Array([Vector3(0, cap[0], 0), Vector3(cos(a) * cap[1], cap[0], sin(a) * cap[1]), Vector3(cos(b) * cap[1], cap[0], sin(b) * cap[1])]))
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	_cache[key] = s
	return s

static func _in_hole(p: Vector3, holes: Array) -> bool:
	for h in holes:
		var d := dir(h[0])
		var q := p - Vector3(0, h[1], 0)
		if q.dot(d) > 0.0 and (q - d * q.dot(d)).length() < float(h[2]) + 0.03:
			return true
	return false

static func disc(r: float) -> ArrayMesh:   ## a round floor, face up, UVs in metres
	var key := "disc%.2f" % r
	if not _cache.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 48:
			for p in [Vector3.ZERO, Vector3(cos(TAU * i / 48.0), 0, sin(TAU * i / 48.0)) * r, Vector3(cos(TAU * (i + 1) / 48.0), 0, sin(TAU * (i + 1) / 48.0)) * r]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(p.x, p.z) * 1.4)
				st.add_vertex(p)
		st.index()
		st.generate_tangents()
		_cache[key] = st.commit()
	return _cache[key]
