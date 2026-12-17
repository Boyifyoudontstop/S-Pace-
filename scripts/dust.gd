extends MultiMeshInstance3D
## Space motes around the ship: sense of speed and scale. World-space points that wrap around the ship.

const N := 220
const BOX := 220.0
var pts := PackedVector3Array()
var mat: StandardMaterial3D

func _ready() -> void:
	var qm := SphereMesh.new()
	qm.radius = 0.05
	qm.height = 0.1
	qm.radial_segments = 6
	qm.rings = 3
	mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 0.95, 0.85, 0.0)
	qm.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = qm
	multimesh.instance_count = N
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in N:
		pts.append(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * BOX)
	extra_cull_margin = 1000.0

func shift(off: Vector3) -> void:
	for i in N:
		pts[i] -= off

func update(ship_pos: Vector3, vel: Vector3, space: float) -> void:
	mat.albedo_color.a = clampf(space, 0.0, 1.0) * 0.4
	visible = space > 0.02
	if not visible:
		return
	var sp := vel.length()
	var dir := vel / sp if sp > 1.0 else Vector3.FORWARD
	var len_s := clampf(sp * 0.012, 1.0, 60.0)
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	b = b.scaled_local(Vector3(1, 1, len_s))
	for i in N:
		var p := pts[i] - ship_pos
		p.x = fposmod(p.x + BOX, BOX * 2.0) - BOX
		p.y = fposmod(p.y + BOX, BOX * 2.0) - BOX
		p.z = fposmod(p.z + BOX, BOX * 2.0) - BOX
		pts[i] = ship_pos + p
		multimesh.set_instance_transform(i, Transform3D(b, pts[i]))
